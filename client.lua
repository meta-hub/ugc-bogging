local DRIVER = -1
local PROBE_FLAGS = 1        -- as the game's scripts pass when they compare materials
local SAMPLE_EVERY = 100     -- ms between looks at the ground
local SHOW_EVERY = 150       -- ms between readouts
local KEEP_GRIP = 500        -- ms: the grip goes back 3 s after the last call
local TYRES_EVERY = 3000     -- ms
local FORGET = 4             -- metres a car can be moved, undriven, and still be in its hole

local GAS, BRAKE = Hash.joaat("INPUT_VEH_ACCELERATE"), Hash.joaat("INPUT_VEH_BRAKE")

local WHEELS = { "wheel_lf", "wheel_rf", "wheel_lr", "wheel_rr" }

-- Tuning ----------------------------------------------------------------------

local tune, sets, limits = {}, {}, {} -- sets: a surface's values, or a tyre family's, by id
local ON = {}
local function defaults()
    for _, d in ipairs(SLIDERS) do
        tune[d.id], limits[d.id] = d.value, d
    end
    for _, of in ipairs({ { SURFACES, SURFACE_SLIDERS }, { TYRES, TYRE_SLIDERS } }) do
        for _, d in ipairs(of[1]) do
            local s = {}
            for _, l in ipairs(of[2]) do
                s[l.id], limits[d.id .. "." .. l.id] = d[l.id], l
            end
            sets[d.id], ON[d.id] = s, d.on
        end
    end
end
defaults()

local function set(id, value)
    local l = type(id) == "string" and limits[id]
    if not l or type(value) ~= "number" or not (value >= l.min and value <= l.max) then
        return false
    end
    local of, field = id:match("^(%w+)%.(%w+)$")
    if of then
        sets[of][field] = value
    else
        tune[id] = value
    end
    return true
end

local function values()
    local out = {}
    for id in pairs(limits) do
        local of, field = id:match("^(%w+)%.(%w+)$")
        if of then
            out[id] = sets[of][field]
        else
            out[id] = tune[id]
        end
    end
    return out
end

-- The game --------------------------------------------------------------------

-- A client without the N310 fix would write to a bad address: four arguments
-- never reach the game, and a fixed client says there are too many.
local function canRead()
    local ok, why = pcall(MISC.GetGroundZAndMaterialFor3dCoord, { x = 0, y = 0, z = 0 }, 1, 0, "check")
    return not ok and tostring(why):find("too many", 1, true) ~= nil
end

local function driven()
    local ped = PLAYER.PlayerPedId()
    if PED.IsPedInAnyVehicle(ped, false, false, false) then
        local car = PED.GetVehiclePedIsUsing(ped, false)
        if VEHICLE.GetPedInVehicleSeat(car, DRIVER) == ped then
            return car
        end
    end
end

-- Where its wheels are, from its middle: false for one it hasn't. Nil without
-- any: a boat or a bike, left alone.
local function wheelsOf(car)
    local out, any = {}, false
    for i, name in ipairs(WHEELS) do
        out[i] = false
        local hash = Hash.joaat(name)
        local bone = ENTITY.GetEntityBoneIndexByName(car, hash >= 0x80000000 and hash - 0x100000000 or hash)
        if type(bone) == "number" and bone >= 0 then
            local at = ENTITY.GetWorldPositionOfEntityBone(car, bone)
            local p = ENTITY.GetOffsetFromEntityGivenWorldCoords(car, { x = at.x, y = at.y, z = at.z })
            if math.abs(p.x) < 5 and math.abs(p.y) < 15 and math.abs(p.z) < 5 then
                out[i], any = { x = p.x, y = p.y }, true
            end
        end
    end
    return any and out or nil
end

-- The water's height over a place, or nil. The client's types say the game
-- writes a vector; it writes one number, which arrives as its x.
local PROBE_ALL = 95 -- as the game's scripts pass for every kind of water
local function number(v)
    if type(v) == "table" or type(v) == "userdata" then
        v = v.x
    end
    return type(v) == "number" and v or nil
end
local function waterOver(at)
    local found, height = WATER.GetWaterHeight(at)
    height = found and number(height)
    if height then
        return height, "height"
    end
    local hit, probed = WATER.TestVerticalProbeAgainstAllWater({ x = at.x, y = at.y, z = at.z + 3 }, PROBE_ALL)
    height = hit == 1 and number(probed)
    if height then
        return height, "probe"
    end
end

local logged = {}
local function under(car, wheels, tyres)
    local sum, n, names, main = { grip = 0, drag = 0, sink = 0, crawl = 0, mud = 0 }, 0, {}, {}
    local water = { deep = 0, liquid = 0 }
    for i, p in ipairs(wheels) do
        local at = p and ENTITY.GetOffsetFromEntityInWorldCoords(car, { x = p.x, y = p.y, z = 0.3 })
        local found, z, material, flags = false, nil, nil, nil
        if at then
            found, z, material, flags = MISC.GetGroundZAndMaterialFor3dCoord(at, PROBE_FLAGS, 0)
        end
        names[i] = "-"
        if found and at.z - z < 3 then
            local surface, name, unknown = materialOf(material, flags)
            local height, by = waterOver(at)
            -- Far above the wheels it is another water, over a tunnel or a bridge's.
            local deep = height and height > z and height < at.z + 3 and height - z or 0
            local values, liquid = Model.ground(sets[surface], ON[surface], tyres, deep, sets.liquidmud, tune)
            names[i] = deep > 0 and ("%s, %.2f m of water"):format(name, deep) or name
            local as = liquid > 0.5 and "liquidmud" or surface
            main[as] = (main[as] or 0) + 1
            n = n + 1
            for k, v in pairs(values) do
                sum[k] = sum[k] + v
            end
            water.deep, water.liquid = water.deep + deep, water.liquid + liquid
            water.height, water.ground, water.by = height or water.height, z, by or water.by
            if deep > 0 and not logged.water then
                logged.water = true
                Log.info(("water: %.2f m over %s at %.1f, %.1f, %.1f (by %s)"):format(deep, name, at.x, at.y, z, by))
            end
            if not logged[material] then
                logged[material] = true
                Log.info(("ground %s: %s%s, flags=%d at %.1f, %.1f, %.1f"):format(name, surface,
                    unknown and " (unknown)" or "", flags, at.x, at.y, at.z))
            end
        end
    end
    if n == 0 then
        return nil, names
    end
    for k, v in pairs(sum) do
        sum[k] = v / n
    end
    water.deep, water.liquid = water.deep / n, water.liquid / n
    local most, best = 0, nil
    for _, d in ipairs(SURFACES) do
        if (main[d.id] or 0) > most then
            most, best = main[d.id], d.id
        end
    end
    return sum, names, best, water
end

-- The client raises an error for a handle whose entity has gone, even here.
local function exists(car)
    local ok, yes = pcall(ENTITY.DoesEntityExist, car)
    return ok and yes
end

-- Each car keeps its hole and its muddy tyres while the player is out of it.
local cars = {}
local function stateOf(car, at)
    local s = cars[car]
    if not s then
        for c in pairs(cars) do
            if not exists(c) then
                cars[c] = nil
            end
        end
        s = Model.new()
        s.wheels = wheelsOf(car)
        cars[car] = s
        Log.info(s.wheels and "car with wheels" or "vehicle without a car's wheels: left alone")
    elseif s.at and (at.x - s.at.x) ^ 2 + (at.y - s.at.y) ^ 2 > FORGET ^ 2 then
        s.depth, s.settled, s.stuck = 0, 0, false
    end
    return s
end

-- The tyres may be changed in a mod shop: looked at again now and then.
local function lookAtTyres(s, car, now)
    if s.tyresAt and now - s.tyresAt < TYRES_EVERY then
        return
    end
    s.tyresAt = now
    local ok, parts = pcall(Vehicles.parts, car)
    local family, name = "road", nil
    if ok then
        family, name = tyresAmong(parts)
    end
    if family ~= s.tyres or name ~= s.tyreName then
        s.tyres, s.tyreName = family, name
        Log.info(("tyres: %s (%s)"):format(name or ok and "none known among its parts" or tostring(parts), family))
    end
end

local gripState = "ready"
local gripAsked, gripWas, gripFound = -math.huge, nil, nil
local function giveGrip(now, grip)
    grip = math.max(0.05, math.floor(grip * 50 + 0.5) / 50)
    if grip == gripWas and now - gripAsked < KEEP_GRIP then
        return
    end
    gripAsked, gripWas = now, grip
    local ok, found = pcall(Vehicles.tyreGripProbe, grip, grip)
    local state = not ok and "none" or found > 0 and "ready" or found == 0 and "searching" or "missing"
    gripFound = ok and found or nil
    if state ~= gripState then
        gripState = state
        Log.info(("grip: %s %s"):format(state, tostring(found)))
    end
end

local function pedals()
    return PAD.GetControlNormal(0, GAS) or 0, PAD.GetControlNormal(0, BRAKE) or 0
end

-- The panel -------------------------------------------------------------------

local on, shown, focused = true, false, false

local function focus(yes)
    focused = yes
    UI.focus(yes)
    UI.send({ focused = yes, shown = shown })
end

local function open()
    if shown and focused then
        focus(false)
    else
        shown = true
        focus(true)
    end
end

Commands.register({ name = "bogging", key = "F4", help = "Open or leave the bogging readout and its sliders", run = open })

local readable = false
Commands.register({
    name = "bogmark",
    help = "Note the ground under you in the log, with what it looks like",
    params = { { name = "words", type = "rest" } },
    run = function(_, args)
        local at = ENTITY.GetEntityCoords(PLAYER.PlayerPedId(), true)
        if readable then
            local found, _, material, flags = MISC.GetGroundZAndMaterialFor3dCoord(at, PROBE_FLAGS, 0)
            if found then
                local surface, name = materialOf(material, flags)
                Log.info(("mark: %s (%s) flags=%d at %.1f, %.1f, %.1f: %s"):format(name, surface, flags, at.x, at.y,
                    at.z, args.words))
            end
        end
    end,
})

local current -- the state of the car being driven
local changed = {}
local function logChanged()
    local out = {}
    for id, v in pairs(changed) do
        out[#out + 1] = ("%s=%g"):format(id, v)
    end
    if #out > 0 then
        table.sort(out)
        Log.info("tuned: " .. table.concat(out, " "))
        changed = {}
    end
end

Events.on("ui:message", function(_, d)
    if type(d) ~= "table" then
        return
    end
    if d.act == "ready" then
        -- What this player tuned before, kept by the page.
        if type(d.saved) == "table" then
            for id, v in pairs(d.saved) do
                if set(id, v) then
                    changed[id] = v
                end
            end
            logChanged()
        end
        UI.send({ surfaces = SURFACES, surfaceSliders = SURFACE_SLIDERS, tyres = TYRES, tyreSliders = TYRE_SLIDERS, sliders = SLIDERS, values = values(),
            shown = shown, focused = focused, on = on })
    elseif d.act == "set" and set(d.id, d.value) then
        changed[d.id] = d.value
    elseif d.act == "reset" then
        defaults()
        changed = {}
        Log.info("tuned: back to config.lua")
        UI.send({ values = values() })
    elseif d.act == "free" and current then
        current.depth, current.settled, current.stuck = 0, 0, false
    elseif d.act == "on" and type(d.on) == "boolean" then
        on = d.on
    elseif d.act == "leave" then
        logChanged()
        focus(false)
    elseif d.act == "hide" then
        logChanged()
        shown = false
        focus(false)
    end
end)

Events.on("resource:stopping", function()
    UI.close()
end)

-- Every frame -----------------------------------------------------------------

local sampled, sent = -math.huge, -math.huge
local ground, names, main, pool
local wasStuck = false

-- One frame; how long to sleep after it, ms.
local function frame(now, dt)
    local car = on and driven() or nil
    if not car then
        current = nil
        if shown and now - sent >= SHOW_EVERY then
            sent = now
            UI.send({ state = { car = false } })
        end
        return 200
    else
        local at = ENTITY.GetEntityCoords(car, true)
        if not current or cars[car] ~= current then
            current, sampled = stateOf(car, at), -math.huge
        end
        local s = current
        s.at = at
        if not s.wheels then
            if shown and now - sent >= SHOW_EVERY then
                sent = now
                UI.send({ state = { car = false, other = true } })
            end
            return 200
        end
        lookAtTyres(s, car, now)
        local tyres = sets[s.tyres]
        if now - sampled >= SAMPLE_EVERY then
            sampled = now
            ground, names, main, pool = under(car, s.wheels, tyres)
        end
        local v = ENTITY.GetEntitySpeedVector(car, false)
        local nose = ENTITY.GetOffsetFromEntityInWorldCoords(car, { x = 0, y = 1, z = 0 })
        local ahead = v.x * (nose.x - at.x) + v.y * (nose.y - at.y)
        local speed = math.sqrt(v.x * v.x + v.y * v.y)
        -- The brake pedal drives it backwards once it has stopped.
        local gas, brake = pedals()
        local throttle, along, dir = gas, ahead, 1
        if brake > gas and ahead < 0.5 then
            throttle, along, dir = brake, -ahead, -1
        elseif brake > 0.1 then
            throttle = 0
        end
        local air = ENTITY.IsEntityInAir(car)
        local water = pool ~= nil and pool.deep > 0.05 or ENTITY.IsEntityInWater(car)
        Model.step(s, {
            dt = dt, speed = speed, along = along, throttle = throttle, ground = ground,
            air = air, water = water, dir = dir, dig = tyres.dig,
        }, tune)
        giveGrip(now, s.grip)
        local a = air and 0 or Model.slowing(s, speed, dt, tune)
        if a > 0 then
            ENTITY.ApplyForceToEntityCenterOfMass(car, 0, { x = -v.x / speed * a, y = -v.y / speed * a, z = 0 },
                false, false, true, false)
        end
        if s.stuck ~= wasStuck then
            wasStuck = s.stuck
            Log.info(("%s: depth %.2f on %s, throttle %.2f, %.1f m/s"):format(s.stuck and "stuck" or "out", s.depth,
                tostring(main), throttle, speed))
        end
        if shown and now - sent >= SHOW_EVERY then
            sent = now
            UI.send({ state = {
                car = true, names = names, surface = main, speed = speed * 3.6, throttle = throttle, spin = s.spin,
                depth = s.depth, mud = s.mud, stuck = s.stuck, grip = s.grip, drag = s.drag, tyres = gripState,
                gas = gas, brake = brake, along = along, air = air, water = water, pool = pool, ground = ground, why = s.why,
                fitted = s.tyres, tyreName = s.tyreName, rock = s.rock, slowing = a, gripSent = gripWas, records = gripFound, frame = dt * 1000,
            } })
        end
        return 0
    end
end

Thread.spawn(function()
    readable = canRead()
    if not readable then
        Log.warn("bogging: off, this client can't read the ground (needs N310)")
        return
    end
    UI.open("ui/bogging.html")
    local before, failed = Timer.now(), nil
    while true do
        local now = Timer.now()
        local dt = math.min(0.1, math.max(0.001, (now - before) / 1000))
        before = now
        local ok, rest = pcall(frame, now, dt)
        if ok then
            Thread.sleep(rest)
        else
            -- Shown in the panel too: a silent one looks like an empty readout.
            if tostring(rest) ~= failed then
                failed = tostring(rest)
                Log.error("bogging: " .. failed)
            end
            UI.send({ state = { car = false, error = failed } })
            Thread.sleep(1000)
        end
        if not ok or rest > 0 then
            before = Timer.now()
        end
    end
end)
