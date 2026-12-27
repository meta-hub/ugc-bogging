-- How a car digs in, climbs out and carries mud. No game calls here: the client
-- gives it what the car does, it gives back grip and drag. tests/model.py
-- drives it.
Model = {}

local function clamp(x, a, b) return x < a and a or x > b and b or x end

function Model.new()
    return { depth = 0, settled = 0, mud = 0, stuck = false, spin = 0, grip = 1, drag = 0, why = {} }
end

-- s: the car's state, changed here. t: the sliders' values.
-- i.dt seconds; i.speed m/s over the ground; i.along m/s towards where the
-- throttle drives it; i.throttle 0 to 1; i.air; i.water; i.ground: grip, drag,
-- sink, crawl and mud under its wheels, averaged (nil: none found).
-- s.why keeps what went into the result, for the panel.
function Model.step(s, i, t)
    if i.air or not i.ground then
        s.spin, s.drag, s.why = 0, 0, {}
        return s
    end
    local g, dt, why = i.ground, i.dt, {}
    s.why = why

    -- Wheelspin: how much faster the throttle turns the wheels than the car goes.
    local slip = math.max(0, i.throttle * t.spinSpeed - i.along)
    s.spin = i.throttle > 0 and clamp((slip - t.spinFrom) / math.max(0.1, t.spinSpeed - t.spinFrom), 0, 1) or 0

    why.settled = s.settled
    why.wheels, why.slip = i.throttle * t.spinSpeed, slip

    -- Digging in: by wheelspin, as deep as the ground lets it.
    local was = s.depth
    if s.depth < g.sink then
        s.depth = math.min(g.sink, s.depth + s.spin * g.sink * dt / t.digSeconds)
    end
    why.dig, was = (s.depth - was) / dt, s.depth
    -- By crawling: only where the ground is that boggy, very slowly. Rolling
    -- doesn't climb out of what it settled, until it rolls faster than that.
    local metres = i.speed * dt
    local most = math.min(g.sink, t.crawlMost)
    if i.speed >= t.crawlBelow then
        s.settled = math.max(0, s.settled - metres / t.climbMetres)
    elseif g.crawl > 0 and i.speed > 0.1 and s.settled < most then
        s.settled = math.min(most, s.settled + g.crawl * dt / t.crawlSeconds)
    end
    s.settled = math.min(s.settled, g.sink)
    s.depth = math.max(s.depth, s.settled)
    why.crawl, was = (s.depth - was) / dt, s.depth
    -- Climbing out: by rolling, less the more the wheels spin. Off soft ground
    -- the hole is behind the car at once.
    if s.depth > g.sink then
        s.depth = math.max(g.sink, s.depth - metres / 2)
    end
    s.depth = clamp(s.depth - metres * (1 - s.spin) / t.climbMetres, s.settled, 1)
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
        s.mud = math.min(g.mud, s.mud + tread / t.pickMetres)
    else
        s.mud = math.max(g.mud, s.mud - tread * (i.water and t.waterClean or 1) / t.cleanMetres)
    end

    why.mudRate = (s.mud - was) / dt

    -- Mud matters where the ground isn't mud itself.
    why.timesDepth = 1 - s.depth * t.depthGrip
    why.timesMud = 1 - s.mud * (1 - g.mud) * t.muddyGrip
    why.depthDrag = s.depth * t.depthDrag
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
    local a = s.drag * math.min(1, speed / t.dragFull)
    if s.stuck then
        a = math.max(a, t.stuckDrag)
    end
    return math.min(a, 0.5 * speed / dt)
end
