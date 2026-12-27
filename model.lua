-- How a car digs in, climbs out and carries mud. No game calls here: the client
-- gives it what the car does, it gives back grip and drag. tests/model.py
-- drives it.
Model = {}

local function clamp(x, a, b) return x < a and a or x > b and b or x end

function Model.new()
    return { depth = 0, settled = 0, mud = 0, stuck = false, spin = 0, wheel = 0, over = 0, rock = 0, since = 0, dir = 1, grip = 1, drag = 0, why = {} }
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

-- s: the car's state, changed here. t: the sliders' values.
-- i.dt seconds; i.speed m/s over the ground; i.along m/s towards where the
-- throttle drives it; i.throttle 0 to 1; i.dir 1 forwards, -1 back;
-- i.dig: the tyres' digging; i.own: the type of vehicle's values, if any; i.air; i.water; i.ground: grip, drag,
-- sink, crawl and mud under its wheels, averaged (nil: none found).
-- s.why keeps what went into the result, for the panel.
function Model.step(s, i, t)
    if i.air or not i.ground then
        s.spin, s.wheel, s.over, s.drag, s.why = 0, 0, 0, 0, {}
        return s
    end
    local g, dt, why = i.ground, i.dt, {}
    local own = i.own or { drag = 1, dig = 1, climb = 1, mud = 1 }
    s.why = why

    local metres = i.speed * dt

    -- Rocking: turning round, once the car has moved a little, leaves a moment in
    -- which its own rut holds it less.
    s.since = s.since + metres
    s.rock = math.max(0, s.rock - dt / t.rockSeconds)
    if i.throttle > 0 and i.dir ~= s.dir then
        s.dir, s.over = i.dir, 0
        if s.since > 0.25 then
            s.rock = 1
        end
        s.since = 0
    end

    -- The wheels turn as fast as the car rolls, and faster by what the ground
    -- can't hold: none on good grip, all the throttle asks for at half of
    -- spinGrip. It takes time, for a keyboard's throttle is all or nothing and
    -- tapping it must not spin them up. Squared: a light foot hardly does.
    local rolling = math.max(0, i.along)
    local loose = clamp((t.spinGrip - s.grip) / (t.spinGrip / 2), 0, 1)
    local wanted = math.max(0, i.throttle ^ 2 * t.spinSpeed - rolling) * loose
    if s.over < wanted then
        s.over = math.min(wanted, s.over + t.spinSpeed / t.spinUp * i.throttle * loose * dt)
    else
        s.over = math.max(wanted, s.over - t.spinSpeed / t.spinDown * dt)
    end
    s.wheel = rolling + s.over
    local slip = s.wheel - i.along
    s.spin = i.throttle > 0 and clamp((slip - t.spinFrom) / math.max(0.1, t.spinFull - t.spinFrom), 0, 1) or 0

    why.loose = loose
    why.settled = s.settled
    why.wheels, why.wanted, why.slip = s.wheel, rolling + wanted, slip

    -- Digging in: by wheelspin, as deep as the ground lets it.
    local was = s.depth
    if s.depth < g.sink then
        s.depth = math.min(g.sink, s.depth + s.spin * (i.dig or 1) * own.dig * g.sink * dt / t.digSeconds)
    end
    why.dig, was = (s.depth - was) / dt, s.depth
    -- By crawling: only where the ground is that boggy, very slowly. Rolling
    -- doesn't climb out of what it settled, until it rolls faster than that.
    local most = math.min(g.sink, t.crawlMost)
    if i.speed >= t.crawlBelow then
        s.settled = math.max(0, s.settled - metres / t.climbMetres)
    elseif g.crawl > 0 and i.speed > 0.1 and s.settled < most then
        s.settled = math.min(most, s.settled + g.crawl * dt / t.crawlSeconds)
    end
    s.settled = math.min(s.settled, g.sink)
    s.depth = math.max(s.depth, s.settled)
    why.crawl, was = (s.depth - was) / dt, s.depth
    -- Climbing out: by rolling, less the more the wheels spin: a car that
    -- keeps moving leaves its hole behind, spinning or not. Off soft ground
    -- the hole is behind the car at once.
    if s.depth > g.sink then
        s.depth = math.max(g.sink, s.depth - metres / 2)
    end
    s.depth = clamp(s.depth - metres * (1 - 0.8 * s.spin) * own.climb / t.climbMetres, s.settled, 1)
    why.climb = (s.depth - was) / dt

    if s.depth >= t.stuckAt then
        s.stuck = true
    elseif s.depth < t.stuckAt - 0.05 then
        s.stuck = false
    end

    -- Mud on the tyres, by the metres their tread turns: spinning cleans too.
    was = s.mud
    local tread = metres + s.spin * slip * dt
    if g.mud > s.mud then
        s.mud = math.min(g.mud, s.mud + tread * own.mud / t.pickMetres)
    else
        s.mud = math.max(g.mud, s.mud - tread * (i.water and t.waterClean or 1) / t.cleanMetres)
    end

    why.mudRate = (s.mud - was) / dt

    -- Mud matters where the ground isn't mud itself.
    why.timesDepth = 1 - s.depth * t.depthGrip
    why.timesMud = 1 - s.mud * (1 - g.mud) * t.muddyGrip
    why.timesRock = 1 - s.rock * t.rockHelp
    why.depthDrag = s.depth * t.depthDrag * own.drag * why.timesRock
    local grip = g.grip * why.timesDepth * why.timesMud
    local drag = math.min(MOST_DRAG, g.drag + why.depthDrag)
    why.gripWant, why.dragWant = clamp(grip, 0.05, 1), drag
    local k = math.min(1, dt / t.ease)
    s.grip = s.grip + (clamp(grip, 0.05, 1) - s.grip) * k
    s.drag = s.drag + (drag - s.drag) * k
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
