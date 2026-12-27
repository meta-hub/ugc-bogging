-- The settings on both sides: every one by its id, with its default and what it
-- may be. The server checks what an admin pushes with this, the client what a
-- player tunes. Ids: "digSeconds" (SLIDERS, RAIN_SLIDERS), "dirt.grip" (a
-- surface or a tyre family), "type.suv" (what a type of vehicle uses),
-- "t_suv.grip" (its own values), "name.custom1" (a type made in the panel,
-- "" for none), "addons" (models put in another type: "bandito=suv,bus=van"), "rule", "rain".
Settings = { defaults = {}, limits = {} }

-- Only an admin changes these: who decides, and the rain's clock, which the
-- server runs for everyone.
Settings.adminOnly = { rule = true, soakMin = true, dryMin = true, rainFrom = true }

-- Types of the Vehicles mod that never bog.
Settings.never = { boat = true, aircraft = true, trailer = true, bicycle = true, mobility_scooter = true }

local D, L = Settings.defaults, Settings.limits
for _, list in ipairs({ SLIDERS, RAIN_SLIDERS }) do
    for _, d in ipairs(list) do
        D[d.id], L[d.id] = d.value, d
    end
end
for _, of in ipairs({ { SURFACES, SURFACE_SLIDERS }, { TYRES, TYRE_SLIDERS } }) do
    for _, d in ipairs(of[1]) do
        for _, l in ipairs(of[2]) do
            D[d.id .. "." .. l.id], L[d.id .. "." .. l.id] = d[l.id], l
        end
    end
end
for _, d in ipairs(SURFACES) do
    if d.soaked then
        D[d.id .. ".rain"], L[d.id .. ".rain"] = d.rain, SOAK_SLIDER
    end
end
local named = {}
for _, d in ipairs(TYPES) do
    D["type." .. d.id] = d.uses
    if d.custom then
        D["name." .. d.id], named["name." .. d.id] = "", true
    end
    for _, l in ipairs(TYPE_SLIDERS) do
        D["t_" .. d.id .. "." .. l.id], L["t_" .. d.id .. "." .. l.id] = 1, l
    end
end
D.rule, D.rain, D.addons = "server", 1, ""

-- Models the Vehicles mod gives no type go in any type that can bog, the others
-- only in one made in the panel.
local movable, takes = {}, {}
for _, row in ipairs(NAMES) do
    if not Settings.never[row[4] or ""] and row[4] ~= "motorcycle" then
        movable[row[1]] = row[4] and "custom" or "any"
    end
end
for _, d in ipairs(TYPES) do
    if d.id ~= "unlabelled" and d.id ~= "motorcycle" then
        takes[d.id] = d.custom and "custom" or "any"
    end
end

-- { model = type }, or nil when the text isn't right.
function Settings.addons(text)
    if type(text) ~= "string" or #text > 8000 then
        return nil
    end
    local out = {}
    for part in text:gmatch("[^,]+") do
        local model, kind = part:match("^([%w_]+)=([%w_]+)$")
        if not model or not movable[model] or not takes[kind] or out[model]
            or movable[model] == "custom" and takes[kind] ~= "custom" then
            return nil
        end
        out[model] = kind
    end
    return out
end

local USES = { stock = true, shared = true, own = true }
function Settings.valid(id, value)
    if type(id) ~= "string" or D[id] == nil then
        return false
    end
    local l = L[id]
    if l then
        return type(value) == "number" and value >= l.min and value <= l.max
    elseif id == "rule" then
        return value == "server" or value == "own"
    elseif id == "rain" then
        return value == 0 or value == 1
    elseif named[id] then
        local n = type(value) == "string" and #value <= 96 and utf8.len(value)
        return n and n <= 24 and not value:find("%c") and (value == "" or value:find("%S") ~= nil) or false
    elseif id == "addons" then
        return Settings.addons(value) ~= nil
    end
    return USES[value] == true
end

function Settings.copy(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = v
    end
    return out
end

-- How wet the ground is after `minutes` more of this rain, both 0 to 1.
function Settings.wetter(wet, rain, minutes, t)
    if rain > t.rainFrom then
        return math.min(1, wet + rain * minutes / t.soakMin)
    end
    return math.max(0, wet - minutes / t.dryMin)
end
