local DRIVER = -1
local PROBE_FLAGS = 1        -- as the game's scripts pass when they compare materials
local SAMPLE_EVERY = 100     -- ms between looks at the ground
local SHOW_EVERY = 150       -- ms between readouts
local TYRES_EVERY = 3000     -- ms
local FORGET = 4             -- metres a car can be moved, undriven, and still be in its hole

local GAS, BRAKE = Hash.joaat("INPUT_VEH_ACCELERATE"), Hash.joaat("INPUT_VEH_BRAKE")

local WHEELS = { "wheel_lf", "wheel_rf", "wheel_lr", "wheel_rr" }

-- Values ----------------------------------------------------------------------

-- `live` is what the server gave everyone, `edits` what this player changed of
-- it: an admin's draft until pushed, a player's own values where the server lets
-- them. Without a server's answer config.lua counts.
local live, edits = Settings.copy(Settings.defaults), {}
local server = { v = 0, replaced = 0 }
local admin, seen = false, nil -- seen: the push this player's own values were last held against
local ground0 = { wet = 0, byRain = 0, rain = 0, held = false, games = 0 }

local tune, sets, types, addons, made = {}, {}, {}, {}, {} -- made: whether each custom type is there; sets: a surface's, a tyre family's or a type's (t_) values, by id
local ON, SOAKED = {}, {}
for _, list in ipairs({ SURFACES, TYRES }) do
    for _, d in ipairs(list) do
        ON[d.id], SOAKED[d.id] = d.on, d.soaked
    end
end

local function mayChange(id)
    return admin or live.rule == "own" and not Settings.adminOnly[id]
end

local function apply()
    for id, value in pairs(live) do
        if edits[id] ~= nil and mayChange(id) then
            value = edits[id]
        end
        local of, field = id:match("^([%w_]+)%.(%w+)$")
        if of == "type" then
            types[field] = value
        elseif of == "name" then
            made[field] = value ~= ""
        elseif of then
            sets[of] = sets[of] or {}
            sets[of][field] = value
        elseif id == "addons" then
            addons = {}
            for model, kind in pairs(Settings.addons(value) or {}) do
                addons[Hash.modelKey(model)] = kind
            end
        else
            tune[id] = value
        end
    end
end
apply()

-- Drops what the server has now as well.
local function settle()
    for id, value in pairs(edits) do
        if value == live[id] then
            edits[id] = nil
        end
    end
    apply()
end

local function own()
    local n = 0
    for id in pairs(edits) do
        n = n + (mayChange(id) and 1 or 0)
    end
    return n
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

-- What each model is: { label, type }.
local ABOUT = {}
for _, row in ipairs(NAMES) do
    ABOUT[Hash.modelKey(row[1])] = { label = row[2] or row[1], type = row[4] or "unlabelled" }
end
local UNKNOWN = { label = "Unknown model", type = "unlabelled" }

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

-- The ground under each wheel (false: none found), then what the panel shows of it:
-- their average, what is under each in words, the commonest surface and the water.
local logged = {}
local function under(car, wheels, tyres, own)
    local sum, n, names, main = { grip = 0, drag = 0, sink = 0, crawl = 0, mud = 0 }, 0, {}, {}
    local water = { deep = 0, liquid = 0, soaked = 0 }
    local each = {}
    for i, p in ipairs(wheels) do
        each[i] = false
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
            local soaked = SOAKED[surface]
            local part = soaked and tune.rain == 1 and sets[surface].rain * ground0.wet or 0
            local base = Model.rained(sets[surface], soaked and (sets[soaked.to] or soaked), part)
            local values, liquid = Model.ground(base, ON[surface], tyres, deep, sets.liquidmud, tune)
            if own then
                Model.forType(values, own)
            end
            water.soaked = water.soaked + part
            names[i] = deep > 0 and ("%s, %.2f m of water"):format(name, deep) or name
            local as = liquid > 0.5 and "liquidmud" or surface
            main[as] = (main[as] or 0) + 1
            n = n + 1
            each[i] = values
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
        return nil, nil, names
    end
    for k, v in pairs(sum) do
        sum[k] = v / n
    end
    water.deep, water.liquid, water.soaked = water.deep / n, water.liquid / n, water.soaked / n
    local most, best = 0, nil
    for _, d in ipairs(SURFACES) do
        if (main[d.id] or 0) > most then
            most, best = main[d.id], d.id
        end
    end
    return each, sum, names, best, water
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
        s.model = ENTITY.GetEntityModel(car)
        s.about = ABOUT[s.model] or UNKNOWN
        cars[car] = s
        Log.info(s.wheels and "car with wheels" or "vehicle without a car's wheels: left alone")
    elseif s.at and (at.x - s.at.x) ^ 2 + (at.y - s.at.y) ^ 2 > FORGET ^ 2 then
        Model.free(s)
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

-- The grip its tyres have: `on` once a car got it, `gone` when it had no wheels to
-- give it to, `none` when this client can't.
local GRIP_AGAIN = 1000 -- ms
local gripCar, gripKey, gripAt, gripGiven, gripState = nil, nil, 0, { 1, 1, 1, 1 }, "on"
local function dropGrip()
    if gripCar then
        pcall(Vehicles.setTyreGrip, gripCar, 1) -- an error: the car has gone
        gripCar, gripKey, gripGiven = nil, nil, { 1, 1, 1, 1 }
    end
end
local function giveGrip(car, each, now)
    if car ~= gripCar then
        dropGrip()
    end
    local g = {}
    for i, w in ipairs(each) do
        g[i] = math.max(0.05, math.floor(w.grip * 50 + 0.5) / 50)
    end
    -- Again now and then without a change: the client lets go of a car it can't reach.
    local key = table.concat(g, " ")
    if key == gripKey and now - gripAt < GRIP_AGAIN then
        return
    end
    gripCar, gripKey, gripAt, gripGiven = car, key, now, g
    -- A six wheeler's middle wheels are between the others.
    local ok, held = pcall(Vehicles.setTyreGrip, car,
        { lf = g[1], rf = g[2], lm = (g[1] + g[3]) / 2, rm = (g[2] + g[4]) / 2, lr = g[3], rr = g[4] })
    local state = not ok and "none" or held and "on" or "gone"
    if state ~= gripState then
        gripState = state
        Log.info("grip: " .. (ok and state or tostring(held)))
    end
end

local function pedals()
    return PAD.GetControlNormal(0, GAS) or 0, PAD.GetControlNormal(0, BRAKE) or 0
end

-- The panel -------------------------------------------------------------------

-- The window is up while it has the keyboard; the debug panel stays on screen
-- while driving if the player wants it to.
local focused, debug = false, false

local function show()
    UI.focus(focused)
    UI.send({ focused = focused, debug = debug })
end

local function sendValues()
    UI.send({ server = server.id, v = server.v, admin = admin, live = live, edits = edits })
end

local reported
local function report()
    local v, n = server.v, admin and 0 or own()
    if server.id and reported ~= v .. " " .. n then
        reported = v .. " " .. n
        Net.toServer("bogging:has", v, n)
    end
end

local logged0 = ""
local function logEdits()
    local out = {}
    for id, value in pairs(edits) do
        out[#out + 1] = ("%s=%s"):format(id, type(value) == "number" and ("%g"):format(value) or value)
    end
    table.sort(out)
    local text = table.concat(out, " ")
    if text ~= logged0 then
        logged0 = text
        Log.info("tuned: " .. (text == "" and "back to the server's values" or text))
    end
end

local function leave()
    focused = false
    logEdits()
    show()
end

Commands.register({ name = "bogging", key = "F4", help = "Open or leave the bogging panel", run = function()
    if focused then
        leave()
    else
        focused = true
        show()
    end
end })

local readable = false
local function mark(words)
    if not readable then
        return
    end
    local at = ENTITY.GetEntityCoords(PLAYER.PlayerPedId(), true)
    local found, _, material, flags = MISC.GetGroundZAndMaterialFor3dCoord(at, PROBE_FLAGS, 0)
    if found then
        local surface, name = materialOf(material, flags)
        Log.info(("mark: %s (%s) flags=%d at %.1f, %.1f, %.1f: %s"):format(name, surface, flags, at.x, at.y, at.z, words))
        return name
    end
end
Commands.register({
    name = "bogmark",
    help = "Note the ground under you in the log, with what it looks like",
    params = { { name = "words", type = "rest" } },
    run = function(_, args) mark(args.words) end,
})

local current -- the state of the car being driven

local asks = {}
function asks.ready()
    UI.send({ config = { surfaces = SURFACES, surfaceSliders = SURFACE_SLIDERS, tyres = TYRES, tyreSliders = TYRE_SLIDERS,
        sliders = SLIDERS, rainSliders = RAIN_SLIDERS, soakSlider = SOAK_SLIDER, types = TYPES, typeSliders = TYPE_SLIDERS,
        adminOnly = Settings.adminOnly, never = Settings.never } })
    UI.send({ names = NAMES })
    sendValues()
    UI.send({ ground = ground0 })
    show()
end
-- What this player changed before on this server, kept by the page.
function asks.kept(d)
    if type(d.edits) ~= "table" or d.server ~= server.id then
        return
    end
    edits = {}
    for id, value in pairs(d.edits) do
        if Settings.valid(id, value) then
            edits[id] = value
        end
    end
    seen = math.tointeger(d.seen)
    if not admin and seen and server.replaced > seen then
        edits = {}
    end
    seen = server.v
    settle()
    logEdits()
    sendValues()
    report()
end
function asks.set(d)
    if type(d.changes) == "table" then
        for id, value in pairs(d.changes) do
            if Settings.valid(id, value) and mayChange(id) then
                edits[id] = value
            end
        end
        settle()
        report()
    end
end
function asks.drop()
    edits = {}
    settle()
    sendValues()
    report()
end
function asks.push(d)
    if admin then
        logEdits()
        Net.toServer("bogging:push", edits, d.replace == true)
    end
end
function asks.load(d)
    if admin and math.tointeger(d.v) then
        Net.toServer("bogging:load", math.tointeger(d.v))
    end
end
function asks.hold(d)
    if admin and type(d.level) == "number" then
        Net.toServer("bogging:hold", d.level)
    end
end
function asks.free()
    if admin and current then
        Model.free(current)
        UI.send({ told = "Car freed." })
    end
end
function asks.mark()
    local name = mark("marked in the panel")
    UI.send({ told = name and "Noted in the log: " .. name .. "." or "No ground found under you.", bad = not name })
end
function asks.debug(d)
    debug = d.on == true
    show()
end
function asks.look()
    Net.toServer("bogging:look")
end
asks.leave = leave

Events.on("ui:message", function(_, d)
    if type(d) == "table" and type(d.act) == "string" and asks[d.act] then
        asks[d.act](d)
    end
end)

-- The server ------------------------------------------------------------------

Events.on("bogging:values", function(_, d)
    local first, replaced = server.id == nil, false
    server = { id = d.server, v = d.v, replaced = d.replaced }
    admin = d.admin == true
    live = Settings.copy(Settings.defaults)
    for id, value in pairs(d.values) do
        if Settings.valid(id, value) then
            live[id] = value
        end
    end
    if seen then
        if not admin and d.replaced > seen and next(edits) then
            edits, replaced = {}, true
        end
        seen = d.v
    end
    settle()
    sendValues()
    report()
    if not first and not admin then
        UI.send({ told = replaced and "An admin replaced your values with the server's."
            or "An admin updated the server's values." .. (own() > 0 and " Your own are unchanged." or "") })
    end
end)

Events.on("bogging:loaded", function(_, v, values)
    if not admin then
        return
    end
    edits = {}
    for id, default in pairs(Settings.defaults) do
        local value = default
        if values[id] ~= nil then
            value = values[id]
        end
        if id ~= "rule" and Settings.valid(id, value) then
            edits[id] = value
        end
    end
    settle()
    sendValues()
    UI.send({ told = ("Push %d is loaded. Push it for everyone to get it."):format(v) })
end)

Events.on("bogging:wet", function(_, d)
    ground0 = d
    UI.send({ ground = d })
end)
Events.on("bogging:look", function(_, d) UI.send({ look = d }) end)
Events.on("bogging:told", function(_, text, bad) UI.send({ told = text, bad = bad }) end)

-- Server events can come before the script does, so it asks.
Thread.spawn(function()
    while not server.id do
        Net.toServer("bogging:hello")
        Thread.sleep(3000)
    end
end)

-- How hard it rains in this game, 0 to 1. The level the game's own scripts read;
-- if it says none under a rainy sky, the sky counts.
local SKIES = { [Hash.joaat("RAIN") & 0xFFFFFFFF] = 0.6, [Hash.joaat("THUNDER") & 0xFFFFFFFF] = 1 }
local function rainNow()
    local ok, level = pcall(MISC.GetRainLevel)
    level = ok and type(level) == "number" and level == level and level or 0
    if level <= 0 then
        local a, was = pcall(MISC.GetPrevWeatherTypeHashName)
        local b, comes = pcall(MISC.GetNextWeatherTypeHashName)
        if a and b and type(was) == "number" and was == comes then
            return SKIES[was & 0xFFFFFFFF] or 0, "sky"
        end
    end
    return math.max(0, math.min(1, level)), "level"
end
Thread.spawn(function()
    local raining
    while true do
        local level, by = rainNow()
        if (level > 0) ~= raining then
            raining = level > 0
            Log.info(("rain: %.2f (by %s)"):format(level, by))
        end
        Net.toServer("bogging:rain", level)
        Thread.sleep(3000)
    end
end)

Events.on("resource:stopping", function()
    UI.close()
end)

-- Every frame -----------------------------------------------------------------

local sampled, sent = -math.huge, -math.huge
local each, ground, names, main, pool
local wasStuck = false

-- One frame; how long to sleep after it, ms.
local function frame(now, dt)
    local car = driven() or nil
    local shown = focused or debug
    if not car then
        current = nil
        dropGrip()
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
        local kind = addons[s.model]
        if not kind or made[kind] == false then
            kind = s.about.type
        end
        local uses = types[kind]
        if not s.wheels or not uses or uses == "stock" then
            dropGrip()
            if shown and now - sent >= SHOW_EVERY then
                sent = now
                UI.send({ state = { car = false, other = true, stock = s.wheels ~= nil and uses == "stock", vehicle = s.about.label, kind = kind } })
            end
            return 200
        end
        lookAtTyres(s, car, now)
        local tyres = sets[s.tyres]
        local own = uses == "own" and sets["t_" .. kind] or nil
        if now - sampled >= SAMPLE_EVERY then
            sampled = now
            each, ground, names, main, pool = under(car, s.wheels, tyres, own)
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
            dt = dt, speed = speed, along = along, throttle = throttle, ground = each,
            air = air, water = water, dir = dir, dig = tyres.dig, own = own,
        }, tune)
        giveGrip(car, s.each, now)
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
            local wheels = {}
            for i, w in ipairs(s.each) do
                wheels[i] = s.wheels[i] and { depth = w.depth, mud = w.mud, spin = w.spin, grip = gripGiven[i] } or false
            end
            UI.send({ state = {
                car = true, wheels = wheels, names = names, surface = main, speed = speed * 3.6, throttle = throttle, spin = s.spin,
                depth = s.depth, mud = s.mud, stuck = s.stuck, grip = s.grip, drag = s.drag, tyres = gripState,
                gas = gas, brake = brake, along = along, air = air, water = water, pool = pool, ground = ground, why = s.why,
                fitted = s.tyres, tyreName = s.tyreName, rock = s.rock, slowing = a, vehicle = s.about.label, kind = kind, uses = uses, frame = dt * 1000,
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
            dropGrip()
            UI.send({ state = { car = false, error = failed } })
            Thread.sleep(1000)
        end
        if not ok or rest > 0 then
            before = Timer.now()
        end
    end
end)
