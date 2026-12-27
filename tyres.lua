-- Which family of tyres a car has, from its parts: the game's catalogue names a
-- tyre tyre_preset_<use>_<maker>_<number> or tyre_<use>_<number>.
local PRESETS = {
    offroad_allterrain = "allterrain", car_rally = "allterrain",
    offroad_extreme = "extreme", car_mud = "extreme", car_monster = "extreme", tractor = "extreme",
    offroad_sand = "paddle", offroad_paddle = "paddle",
    car_std = "road", car_musc = "road", car_loride = "road", car_vintage = "road", truck_std = "road", industrial = "road",
    car_sport = "slick", car_race = "slick", car_drift = "slick", car_drag = "slick",
}
local MAKERS = { "atomic", "baldur", "bj", "chepalle", "fukaru", "hawk", "hawx", "klutz", "litebeam", "nvspeed",
    "reinhart", "rimbalzo", "slittari", "terada", "zenshin", "ztampede" }
local BARE = {
    offroad = "allterrain", rally = "allterrain", mud = "extreme", monster = "extreme", tractor = "extreme",
    car = "road", muscle = "road", lowrider = "road", vintage = "road", truck = "road", dump = "road",
    race = "slick", track = "slick", drift = "slick", drag = "slick", vdrag = "slick", lowpro = "slick",
}

local byHash = {}
local function add(name, family)
    byHash[Hash.joaat(name) & 0xFFFFFFFF] = { name = name, family = family }
    byHash[Hash.joaat("vehiclemod_" .. name) & 0xFFFFFFFF] = { name = name, family = family }
end
for use, family in pairs(PRESETS) do
    for _, maker in ipairs(MAKERS) do
        for n = 1, 5 do
            add(("tyre_preset_%s_%s_%03d"):format(use, maker, n), family)
            add(("tyre_preset_%s_%s_%03da"):format(use, maker, n), family)
        end
    end
end
for use, family in pairs(BARE) do
    for n = 1, 6 do
        add(("tyre_%s_%03d"):format(use, n), family)
    end
end

-- The family and the name of the tyres among a car's parts; standard ones when
-- none is known.
function tyresAmong(parts)
    for _, part in ipairs(parts) do
        local known = byHash[part & 0xFFFFFFFF]
        if known then
            return known.family, known.name
        end
    end
    return "road", nil
end
