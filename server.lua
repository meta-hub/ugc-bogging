-- The half that keeps what everyone drives with: the values admins push, and how
-- wet the ground is. Only who holds "command.bogging.admin" pushes or holds the
-- ground, checked here each time; the page's hidden buttons are only manners.
--
-- Records (Storage, one string each, at most 4096 bytes):
--   server          a random id: players keep their own values per server
--   state           JSON: { v, replaced, held, past = { { v, slot, parts, by, at, n, first }, ... } }
--   push_<slot>_<n> a push, whole, as what differs from config.lua: JSON cut in parts
--   wet             how wet the rain has made the ground
local KEEP = 8          -- pushes one can go back to
local PART = 4000
local STEP_MS = 2000
local RAIN_FOR = 15000  -- ms a player's reading counts

local live = Settings.copy(Settings.defaults)
local state = { v = 0, replaced = 0, past = {} }
local wet, rain, games = 0, 0, 0
local hour = {}         -- one { rain, wet } a minute, the last 60
local online = {}       -- player id -> { v, own }
local readings = {}     -- player id -> { rain, at }

local function may(player)
    return Permissions.has(player, "command.bogging.admin")
end

local function tell(player, text, bad)
    Net.toClient(player, "bogging:told", text, bad == true)
end

-- Storage ---------------------------------------------------------------------

local function read(key)
    local text = Storage.get(key)
    if text and text ~= "" then
        return Json.decode(text)
    end
end

local function differs(values)
    local out = {}
    for id, value in pairs(values) do
        if value ~= Settings.defaults[id] then
            out[id] = value
        end
    end
    return out
end

local function writeState()
    Storage.set("state", Json.encode(state))
end

-- The parts first: until `state` names them, the push before still counts.
local function writePush(entry)
    local text = Json.encode(differs(live))
    entry.parts = math.max(1, math.ceil(#text / PART))
    for i = 1, entry.parts do
        Storage.set(("push_%d_%d"):format(entry.slot, i), text:sub((i - 1) * PART + 1, i * PART))
    end
end

local function readPush(entry)
    local parts = {}
    for i = 1, entry.parts do
        parts[i] = Storage.get(("push_%d_%d"):format(entry.slot, i)) or error("part " .. i .. " is missing")
    end
    local out = Settings.copy(Settings.defaults)
    for id, value in pairs(Json.decode(table.concat(parts))) do
        if Settings.valid(id, value) then -- config.lua may have changed since
            out[id] = value
        end
    end
    return out
end

local serverId = Storage.get("server")
if not serverId or serverId == "" then
    serverId = ("%08x%08x"):format(math.random(0, 0xffffffff), math.random(0, 0xffffffff))
    Storage.set("server", serverId)
end
local ok, why = pcall(function()
    local saved = read("state")
    if saved then
        state = { v = math.tointeger(saved.v), replaced = math.tointeger(saved.replaced), past = saved.past,
            held = type(saved.held) == "number" and saved.held or nil }
        for _, entry in ipairs(state.past) do
            for _, k in ipairs({ "v", "slot", "parts", "at", "n" }) do
                entry[k] = math.tointeger(entry[k])
            end
        end
        if state.past[1] then
            live = readPush(state.past[1])
        end
    end
    wet = math.max(0, math.min(1, tonumber(Storage.get("wet") or "") or 0))
end)
if not ok then
    Log.error("bogging: the saved values can't be read, so config.lua's count: " .. tostring(why))
end

-- Values ----------------------------------------------------------------------

local function sendValues(player, by)
    Net.toClient(player, "bogging:values", {
        server = serverId, v = state.v, replaced = state.replaced, admin = may(player), values = differs(live), by = by or 0,
    })
end

local function round(x)
    return math.floor(x * 1000 + 0.5) / 1000
end

local function ground()
    return { wet = round(state.held or wet), byRain = round(wet), held = state.held ~= nil, rain = round(rain), games = games }
end

local function count(t)
    local n = 0
    for _ in pairs(t) do
        n = n + 1
    end
    return n
end

Net.expose("bogging:hello", { args = {}, rate = "2/s" })
Events.on("bogging:hello", function(ctx)
    online[ctx.source] = online[ctx.source] or { v = 0, own = 0 }
    sendValues(ctx.source)
    Net.toClient(ctx.source, "bogging:wet", ground())
end)

-- What a player drives with, for the admins' list.
Net.expose("bogging:has", { args = { "integer", "integer" }, rate = "5/s" })
Events.on("bogging:has", function(ctx, v, own)
    online[ctx.source] = { v = v, own = math.max(0, math.min(999, own)) }
end)

Net.expose("bogging:push", { args = { "table", "boolean" }, rate = "2/s" })
Events.on("bogging:push", function(ctx, changes, replace)
    local player = ctx.source
    if not may(player) then
        Log.warn(("player %d tried to push without command.bogging.admin"):format(player))
        return tell(player, "Only admins can push.", true)
    end
    local ids = {}
    for id, value in pairs(changes) do
        if not Settings.valid(id, value) then
            return tell(player, "Not pushed: a value isn't allowed (" .. tostring(id):sub(1, 40) .. ").", true)
        end
        if live[id] ~= value then
            ids[#ids + 1] = id
        end
    end
    if #ids == 0 and not replace then
        return tell(player, "Nothing to push: everyone has these values.")
    end
    table.sort(ids)
    local before, beforeState = live, state
    live = Settings.copy(live)
    for _, id in ipairs(ids) do
        live[id] = changes[id]
    end
    local v = state.v + 1
    local name = (Players.name(player) or "Player " .. player):sub(1, 64)
    while not utf8.len(name) do -- cut inside a letter
        name = name:sub(1, -2)
    end
    local entry = { v = v, slot = v % (KEEP + 1), by = name, at = os.time(), n = #ids, first = ids[1] or "" }
    local past = { entry }
    for i = 1, math.min(KEEP - 1, #state.past) do
        past[i + 1] = state.past[i]
    end
    state = { v = v, replaced = replace and v or state.replaced, held = state.held, past = past }
    local saved, err = pcall(function()
        writePush(entry)
        writeState()
    end)
    if not saved then
        live, state = before, beforeState
        Log.error("bogging: push not saved: " .. tostring(err))
        return tell(player, "Not pushed: the server couldn't save it.", true)
    end
    Log.info(("push %d by %s (player %d): %d changed%s"):format(v, name, player, #ids, replace and ", replacing players' own" or ""))
    for p in pairs(online) do
        sendValues(p, player)
    end
    local n = count(online)
    tell(player, ("Push %d sent to %d player%s."):format(v, n, n == 1 and "" or "s"))
end)

-- A past push, for an admin to look at, change and push again.
Net.expose("bogging:load", { args = { "integer" }, rate = "2/s" })
Events.on("bogging:load", function(ctx, v)
    if not may(ctx.source) then
        return
    end
    for _, entry in ipairs(state.past) do
        if entry.v == v then
            local got, values = pcall(readPush, entry)
            if got then
                return Net.toClient(ctx.source, "bogging:loaded", v, differs(values))
            end
            Log.error("bogging: push " .. v .. ": " .. tostring(values))
        end
    end
    tell(ctx.source, ("Push %d can't be loaded."):format(v), true)
end)

-- What the open panel shows besides: the last hour, and for admins the players
-- and past pushes.
Net.expose("bogging:look", { args = {}, rate = "2/s" })
Events.on("bogging:look", function(ctx)
    local out = { hour = hour, players = count(online), admin = may(ctx.source) }
    if out.admin then
        out.past, out.list = state.past, {}
        for p, has in pairs(online) do
            out.list[#out.list + 1] = { id = p, name = Players.name(p) or "Player " .. p, v = has.v, own = has.own }
        end
        table.sort(out.list, function(a, b) return a.id < b.id end)
    end
    Net.toClient(ctx.source, "bogging:look", out)
end)

-- Rain ------------------------------------------------------------------------

Net.expose("bogging:rain", { args = { "number" }, rate = "1/s" })
Events.on("bogging:rain", function(ctx, level)
    if level == level then
        readings[ctx.source] = { rain = math.max(0, math.min(1, level)), at = Timer.now() }
    end
end)

-- -1: follow the rain again.
Net.expose("bogging:hold", { args = { "number" }, rate = "2/s" })
Events.on("bogging:hold", function(ctx, level)
    if not may(ctx.source) then
        return tell(ctx.source, "Only admins can set the ground.", true)
    end
    if level ~= -1 and not (level >= 0 and level <= 1) then
        return
    end
    state.held = level ~= -1 and level or nil
    writeState()
    Net.broadcast("bogging:wet", ground())
    Log.info(("ground by player %d: %s"):format(ctx.source, state.held and ("held at %.0f%%"):format(level * 100) or "follows the rain"))
    tell(ctx.source, state.held and "The ground stays like this for everyone until you pick Follow rain."
        or "The ground follows the rain again, for everyone.")
end)

-- The middle of what the players' games say, so one odd game changes nothing.
local function measure(now)
    local list = {}
    for p, r in pairs(readings) do
        if now - r.at > RAIN_FOR then
            readings[p] = nil
        else
            list[#list + 1] = r.rain
        end
    end
    table.sort(list)
    games = #list
    if games == 0 then
        return 0
    end
    return (list[(games + 1) // 2] + list[games // 2 + 1]) / 2
end

Events.on("player:dropped", function(_, player)
    online[player], readings[player] = nil, nil
end)

Thread.spawn(function()
    local before, minute, savedWet = Timer.now(), Timer.now(), wet
    local last
    while true do
        Thread.sleep(STEP_MS)
        local now = Timer.now()
        rain = measure(now)
        wet = Settings.wetter(wet, rain, (now - before) / 60000, live)
        before = now
        local text = Json.encode(ground())
        if text ~= last then
            last = text
            Net.broadcast("bogging:wet", ground())
        end
        if now - minute >= 60000 then
            minute = now
            hour[#hour + 1] = { round(rain), round(state.held or wet) }
            if #hour > 60 then
                table.remove(hour, 1)
            end
            if wet ~= savedWet then
                savedWet = wet
                Storage.set("wet", ("%.4f"):format(wet))
            end
        end
    end
end)
