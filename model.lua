-- How a car digs in, climbs out and carries mud. No game calls here: the client
-- gives it what the car does, it gives back grip and drag. tests/model.py
-- drives it.
Model = {}

local function clamp(x, a, b) return x < a and a or x > b and b or x end

-- A car: four wheels, each with its own hole, mud, spin and grip, and beside them
-- the car's own: what they are on average, its rocking, and whether it is stuck.
local EACH = { "depth", "settled", "mud", "spin", "wheel", "over", "grip", "drag" }
function Model.new()
    local s = { stuck = false, rock = 0, since = 0, dir = 1, why = {}, each = {} }
    for i = 1, 4 do
        s.each[i] = {}
    end
    return Model.set(s, { depth = 0, settled = 0, mud = 0, spin = 0, wheel = 0, over = 0, grip = 1, drag = 0 })
end

-- Gives the car and every wheel these values.
function Model.set(s, values)
    for k, v in pairs(values) do
        s[k] = v
        for _, w in ipairs(s.each) do
            w[k] = v
        end
    end
    return s
end

-- Out of its hole.
function Model.free(s)
    s.stuck = false
    return Model.set(s, { depth = 0, settled = 0 })
end

-- One wheel's ground: a surface's values as these tyres find it, under `deep`
-- metres of water. `on` is mud, sand or hard; `liquid` the liquid mud's values.
-- Also how much of it is liquid, 0 to 1.
function Model.ground(surface, on, tyres, deep, liquid, t)
    local wet = surface.flood * clamp(deep / t.floodFull, 0, 1)
    local function mixed(k) return surface[k] + (liquid[k] - surface[k]) * wet end
    if wet > 0 then
        on = "mud"
    end
    local lost = on == "hard" and 1 or tyres[on]
    return {
        grip = clamp(on == "hard" and surface.grip * tyres.hard or 1 - (1 - mixed("grip")) * lost, 0.05, 1),
        drag = mixed("drag") * (0.7 + 0.3 * lost) + math.min(deep, 1.5) * t.waterDrag,
        sink = mixed("sink"), crawl = mixed("crawl"), mud = mixed("mud"),
    }, wet
end

-- A surface's values once rain has soaked it `part` of the way to `soaked`.
local KEYS = { "grip", "drag", "sink", "crawl", "mud" }
function Model.rained(surface, soaked, part)
    if part <= 0 then
        return surface
    end
    local out = { flood = surface.flood }
    for _, k in ipairs(KEYS) do
        out[k] = surface[k] + ((soaked[k] or surface[k]) - surface[k]) * part
    end
    return out
end

-- The ground as a type of vehicle with its own values (config.lua) finds it.
function Model.forType(ground, own)
    ground.grip = clamp(1 - (1 - ground.grip) * own.grip, 0.05, 1)
    ground.drag = ground.drag * own.drag
    ground.sink = math.min(ground.sink, own.most)
    return ground
end

-- One wheel, w, of the car, s, over its own ground, g. What went into the result.
local function turn(s, w, g, i, t, metres)
    local dt, why = i.dt, {}
    local own = i.own or { drag = 1, dig = 1, climb = 1, mud = 1 }

    -- The wheels turn as fast as the car rolls, and faster by what the ground
    -- can't hold: none on good grip, all the throttle asks for at half of
    -- spinGrip. It takes time, for a keyboard's throttle is all or nothing and
    -- tapping it must not spin them up. Squared: a light foot hardly does.
    local rolling = math.max(0, i.along)
    local loose = clamp((t.spinGrip - w.grip) / (t.spinGrip / 2), 0, 1)
    local wanted = math.max(0, i.throttle ^ 2 * t.spinSpeed - rolling) * loose
    if w.over < wanted then
        w.over = math.min(wanted, w.over + t.spinSpeed / t.spinUp * i.throttle * loose * dt)
    else
        w.over = math.max(wanted, w.over - t.spinSpeed / t.spinDown * dt)
    end
    w.wheel = rolling + w.over
    local slip = w.wheel - i.along
    w.spin = i.throttle > 0 and clamp((slip - t.spinFrom) / math.max(0.1, t.spinFull - t.spinFrom), 0, 1) or 0

    why.loose = loose
    why.settled = w.settled
    why.wheels, why.wanted, why.slip = w.wheel, rolling + wanted, slip

    -- Digging in: by wheelspin, as deep as the ground lets it.
    local was = w.depth
    if w.depth < g.sink then
        w.depth = math.min(g.sink, w.depth + w.spin * (i.dig or 1) * own.dig * g.sink * dt / t.digSeconds)
    end
    why.dig, was = (w.depth - was) / dt, w.depth
    -- By crawling: only where the ground is that boggy, very slowly. Rolling
    -- doesn't climb out of what it settled, until it rolls faster than that.
    local most = math.min(g.sink, t.crawlMost)
    if i.speed >= t.crawlBelow then
        w.settled = math.max(0, w.settled - metres / t.climbMetres)
    elseif g.crawl > 0 and i.speed > 0.1 and w.settled < most then
        w.settled = math.min(most, w.settled + g.crawl * dt / t.crawlSeconds)
    end
    w.settled = math.min(w.settled, g.sink)
    w.depth = math.max(w.depth, w.settled)
    why.crawl, was = (w.depth - was) / dt, w.depth
    -- Climbing out: by rolling, less the more the wheels spin: a car that
    -- keeps moving leaves its hole behind, spinning or not. Off soft ground
    -- the hole is behind the car at once.
    if w.depth > g.sink then
        w.depth = math.max(g.sink, w.depth - metres / 2)
    end
    w.depth = clamp(w.depth - metres * (1 - 0.8 * w.spin) * own.climb / t.climbMetres, w.settled, 1)
    why.climb = (w.depth - was) / dt

    -- Mud on the tyres, by the metres their tread turns: spinning cleans too.
    was = w.mud
    local tread = metres + w.spin * slip * dt
    if g.mud > w.mud then
        w.mud = math.min(g.mud, w.mud + tread * own.mud / t.pickMetres)
    else
        w.mud = math.max(g.mud, w.mud - tread * (i.water and t.waterClean or 1) / t.cleanMetres)
    end

    why.mudRate = (w.mud - was) / dt

    -- Mud matters where the ground isn't mud itself.
    why.timesDepth = 1 - w.depth * t.depthGrip
    why.timesMud = 1 - w.mud * (1 - g.mud) * t.muddyGrip
    why.timesRock = 1 - s.rock * t.rockHelp
    why.depthDrag = w.depth * t.depthDrag * own.drag * why.timesRock
    local grip = g.grip * why.timesDepth * why.timesMud
    local drag = math.min(MOST_DRAG, g.drag + why.depthDrag)
    why.gripWant, why.dragWant = clamp(grip, 0.05, 1), drag
    local k = math.min(1, dt / t.ease)
    w.grip = w.grip + (clamp(grip, 0.05, 1) - w.grip) * k
    w.drag = w.drag + (drag - w.drag) * k
    return why
end

-- s: the car's state, changed here. t: the sliders' values.
-- i.dt seconds; i.speed m/s over the ground; i.along m/s towards where the
-- throttle drives it; i.throttle 0 to 1; i.dir 1 forwards, -1 back;
-- i.dig: the tyres' digging; i.own: the type of vehicle's values, if any; i.air; i.water; i.ground: for each
-- wheel the grip, drag, sink, crawl and mud under it (false: none found).
-- s.why keeps what went into the result, averaged, for the panel.
function Model.step(s, i, t)
    local dt = i.dt
    local metres = i.speed * dt

    -- Rocking: turning round, once the car has moved a little, leaves a moment in
    -- which its own rut holds it less.
    s.since = s.since + metres
    s.rock = math.max(0, s.rock - dt / t.rockSeconds)
    if i.throttle > 0 and i.dir ~= s.dir then
        s.dir = i.dir
        if s.since > 0.25 then
            s.rock = 1
        end
        s.since = 0
        for _, w in ipairs(s.each) do
            w.over = 0
        end
    end

    -- A wheel without ground under it keeps its hole and its mud.
    local sum, why, n = {}, {}, 0
    for k, w in ipairs(s.each) do
        local g = not i.air and i.ground and i.ground[k]
        if g then
            n = n + 1
            for name, value in pairs(turn(s, w, g, i, t, metres)) do
                why[name] = (why[name] or 0) + value
            end
            for _, name in ipairs(EACH) do
                sum[name] = (sum[name] or 0) + w[name]
            end
        else
            w.spin, w.wheel, w.over, w.drag = 0, 0, 0, 0
        end
    end
    s.why = why
    if n == 0 then
        s.spin, s.wheel, s.over, s.drag = 0, 0, 0, 0
        return s
    end
    for name, value in pairs(why) do
        why[name] = value / n
    end
    for name, value in pairs(sum) do
        s[name] = value / n
    end

    -- The wheels hold the car together: it is stuck once they are deep on average.
    if s.depth >= t.stuckAt then
        s.stuck = true
    elseif s.depth < t.stuckAt - 0.05 then
        s.stuck = false
    end
    return s
end

-- The slowing to give this frame, m/s2. Never enough to turn the car round.
function Model.slowing(s, speed, dt, t)
    if speed <= 0 then
        return 0
    end
    local a = math.min(MOST_DRAG, s.drag * (1 + speed * t.dragSpeed)) * math.min(1, speed / t.dragFull)
    if s.stuck then
        a = math.max(a, t.stuckDrag)
    end
    return math.min(a, 0.5 * speed / dt)
end
