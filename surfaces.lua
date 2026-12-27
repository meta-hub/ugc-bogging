-- Which surface a ground material is. The game knows a material by the hash of
-- its name, <group>_<kind>[_<quality>]; this makes the names and sorts them.
-- Seen in game 2026-12-27 are the ones in SEEN; the rest are guesses that do no
-- harm when the game has no such name.
local KINDS = {
    mud = "hardmud", clay = "hardmud", silt = "softmud", peat = "softmud", marsh = "liquidmud", swamp = "liquidmud", bog = "liquidmud",
    dirt = "dirt", soil = "dirt", earth = "dirt", sand = "sand", gravel = "gravel", pebbles = "gravel", shells = "gravel",
    grass = "grass", leaves = "grass", seaweed = "grass", reeds = "grass", moss = "grass", mulch = "loosedirt",
    rock = "hard", stone = "hard", tarmac = "hard", asphalt = "hard", concrete = "hard", pavement = "hard",
    brick = "hard", cobblestone = "hard", limestone = "hard", metal = "hard", wood = "hard",
}
local QUALITIES = { "", "soft", "hard", "wet", "dry", "loose", "compact", "deep", "small", "medium", "large", "short",
    "long", "dead", "old", "new", "track", "thin", "muddy" }
local SPECIAL = {
    mud_soft = "softmud", mud_wet = "wetmud", mud_deep = "liquidmud", mud_loose = "softmud",
    dirt_loose = "loosedirt", dirt_soft = "loosedirt", dirt_wet = "hardmud", dirt_muddy = "softmud",
    sand_loose = "loosesand", sand_soft = "loosesand", sand_deep = "loosesand", sand_dry = "loosesand",
    grass_wet = "grass", grass_muddy = "hardmud",
}

local byHash = {}
for _, group in ipairs({ "", "terrain", "deform", "track", "path", "road" }) do
    for kind, surface in pairs(KINDS) do
        for _, quality in ipairs(QUALITIES) do
            local tail = quality == "" and kind or kind .. "_" .. quality
            local name = group == "" and tail or group .. "_" .. tail
            byHash[Hash.joaat(name)] = { name = name, surface = SPECIAL[tail] or surface }
        end
    end
end

-- Names not known, but where they were seen on 2026-12-27.
for hash, surface in pairs({
    [0xEF035B2F] = "hardmud",  -- deformable, among wet and dry mud
    [0x1DEA481B] = "dirt",     -- beside packed dirt
    [0x80169A5E] = "dirt",     -- beside a dirt track and hard mud
}) do
    byHash[hash] = { name = ("0x%08X"):format(hash), surface = surface }
end

-- Ground the names miss: mostly hard, unless the game calls it deformable.
local DEFORMABLE = 512

function materialOf(hash, flags)
    local known = byHash[hash]
    if known then
        return known.surface, known.name
    end
    return flags & DEFORMABLE ~= 0 and "loosedirt" or "hard", ("0x%08X"):format(hash), true
end
