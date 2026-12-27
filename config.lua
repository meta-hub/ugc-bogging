-- Every number worth tuning. The F4 panel makes a slider of each: what feels
-- right there belongs here.
--
-- grip: times the game's own grip on that ground. drag: m/s2 against the car.
-- sink: how deep it can dig in, 1 being stuck. crawl: how fast driving slowly
-- sinks it, 1 being the crawl slider's full rate. mud: how muddy tyres get.
-- flood: how much of it turns to liquid mud under enough water. on: which
-- of the tyres' numbers below count there.
-- soaked: what rain makes of it, another surface or these values; rain: how far
-- it gets there on fully soaked ground.
SURFACES = {
    { id = "hard",      label = "Tarmac, stone", on = "hard",   grip = 1.00, drag = 0.0, sink = 0.00, crawl = 0.0, mud = 0.0, flood = 0.0,
      soaked = { label = "Slippery", grip = 0.6 }, rain = 0.5 },
    { id = "gravel",    label = "Gravel", on = "mud",          grip = 0.90, drag = 0.25, sink = 0.15, crawl = 0.0, mud = 0.0, flood = 0.0,
      soaked = { label = "Slippery", grip = 0.6 }, rain = 0.3 },
    { id = "dirt",      label = "Packed dirt", on = "mud",     grip = 0.90, drag = 0.0, sink = 0.00, crawl = 0.0, mud = 0.05, flood = 0.4,
      soaked = { to = "wetmud" }, rain = 0.6 },
    { id = "loosedirt", label = "Loose dirt", on = "mud",      grip = 0.85, drag = 0.5, sink = 0.35, crawl = 0.0, mud = 0.10, flood = 0.6,
      soaked = { to = "softmud" }, rain = 0.7 },
    { id = "grass",     label = "Grass, leaves", on = "mud",   grip = 0.75, drag = 0.0, sink = 0.15, crawl = 0.0, mud = 0.05, flood = 0.4,
      soaked = { to = "wetmud" }, rain = 0.6 },
    { id = "sand",      label = "Packed sand", on = "sand",     grip = 0.80, drag = 0.75, sink = 0.25, crawl = 0.0, mud = 0.0, flood = 0.0,
      soaked = { label = "Firm sand", grip = 0.85, drag = 0.4, sink = 0.1 }, rain = 0.2 },
    { id = "loosesand", label = "Loose sand", on = "sand",      grip = 0.65, drag = 2.0, sink = 0.90, crawl = 0.0, mud = 0.0, flood = 0.0,
      soaked = { to = "sand" }, rain = 0.6 },
    { id = "hardmud",   label = "Hard mud", on = "mud",        grip = 0.85, drag = 0.0, sink = 0.35, crawl = 0.0, mud = 0.35, flood = 0.7,
      soaked = { to = "softmud" }, rain = 0.8 },
    { id = "softmud",   label = "Soft mud",        on = "mud", grip = 0.60, drag = 0.75, sink = 0.95, crawl = 0.3, mud = 0.85, flood = 1.0,
      soaked = { to = "liquidmud" }, rain = 0.4 },
    -- What the game calls wet mud is any that looks damp: slippery, not deep.
    { id = "wetmud",    label = "Damp mud",        on = "mud", grip = 0.70, drag = 0.25, sink = 0.50, crawl = 0.0, mud = 0.80, flood = 1.0,
      soaked = { to = "softmud" }, rain = 0.4 },
    -- No material of the game's: what the ones above turn to under water (flood).
    { id = "liquidmud", label = "Liquid mud, swamp", on = "mud", grip = 0.35, drag = 3.0, sink = 1.00, crawl = 1.0, mud = 1.00, flood = 0.0 },
}

SURFACE_SLIDERS = {
    { id = "grip",  label = "Grip",            min = 0.05, max = 1,  step = 0.05 },
    { id = "drag",  label = "Drag",            min = 0,    max = 10, step = 0.25 },
    { id = "sink",  label = "How deep",        min = 0,    max = 1,  step = 0.05 },
    { id = "crawl", label = "Sinks at a crawl", min = 0,   max = 1,  step = 0.05 },
    { id = "mud",   label = "Muddies tyres",   min = 0,    max = 1,  step = 0.05 },
    { id = "flood", label = "Turns to liquid mud under water", min = 0, max = 1, step = 0.05 },
}

-- What the tyres fitted change. mud, sand: how much of the grip that ground takes
-- they still lose (drag follows, less). hard: times the grip on hard ground.
-- dig: times how fast spinning them digs in.
TYRES = {
    { id = "road",       label = "Standard, truck",    mud = 1.00, sand = 1.00, hard = 1.00, dig = 1.00 },
    { id = "slick",      label = "Sport, race, drag",  mud = 1.15, sand = 1.15, hard = 1.00, dig = 1.25 },
    { id = "allterrain", label = "All-terrain, rally", mud = 0.92, sand = 0.90, hard = 0.95, dig = 0.80 },
    { id = "extreme",    label = "Mud, extreme",       mud = 0.80, sand = 0.85, hard = 0.85, dig = 0.65 },
    { id = "paddle",     label = "Sand, paddle",       mud = 0.95, sand = 0.60, hard = 0.80, dig = 0.60 },
}

TYRE_SLIDERS = {
    { id = "mud",  label = "Grip lost in mud, dirt, grass", unit = "x", min = 0.2, max = 1.5, step = 0.05 },
    { id = "sand", label = "Grip lost in sand",       unit = "x", min = 0.2, max = 1.5, step = 0.05 },
    { id = "hard", label = "Grip on hard ground",     unit = "x", min = 0.5, max = 1,   step = 0.05 },
    { id = "dig",  label = "Digs in this fast",       unit = "x", min = 0.2, max = 2,   step = 0.05 },
}

SLIDERS = {
    { id = "digSeconds",  group = "dig", label = "Full wheelspin digs in fully after", unit = "s", min = 2, max = 60, step = 1, value = 9 },
    { id = "spinSpeed",   group = "dig", label = "Wheel speed at full throttle", unit = "m/s", min = 5, max = 40, step = 1, value = 20 },
    { id = "spinGrip",    group = "dig", label = "Wheels spin on grip below", min = 0.2, max = 1, step = 0.05, value = 0.8 },
    { id = "spinUp",      group = "dig", label = "Wheels spin up over, without grip", unit = "s", min = 0.2, max = 10, step = 0.1, value = 2.5 },
    { id = "spinDown",    group = "dig", label = "Wheels stop spinning over", unit = "s", min = 0.1, max = 3, step = 0.1, value = 0.5 },
    { id = "rockHelp",    group = "dig", label = "Rocking takes this much of the hole's drag", min = 0, max = 1, step = 0.05, value = 0.7 },
    { id = "rockSeconds", group = "dig", label = "Rocking helps for", unit = "s", min = 0.3, max = 5, step = 0.1, value = 1.5 },
    { id = "spinFrom",    group = "dig", label = "Wheelspin that starts digging", unit = "m/s", min = 0, max = 10, step = 0.5, value = 1.5 },
    { id = "spinFull",    group = "dig", label = "Counts as full wheelspin", unit = "m/s", min = 2, max = 30, step = 0.5, value = 8 },
    { id = "depthDrag",   group = "dig", label = "Drag added when deep", min = 0, max = 12, step = 0.5, value = 5 },
    { id = "depthGrip",   group = "dig", label = "Grip lost when deep", min = 0, max = 0.9, step = 0.05, value = 0.4 },
    { id = "climbMetres", group = "dig", label = "Rolling this far climbs out", unit = "m", min = 1, max = 30, step = 1, value = 6 },
    { id = "crawlSeconds", group = "dig", label = "Crawling sinks it fully after", unit = "s", min = 30, max = 900, step = 30, value = 300 },
    { id = "crawlBelow",  group = "dig", label = "Crawling is slower than", unit = "m/s", min = 0.5, max = 5, step = 0.25, value = 1.5 },
    { id = "crawlMost",   group = "dig", label = "Crawling sinks no deeper than", min = 0, max = 1, step = 0.05, value = 0.5 },
    { id = "stuckAt",     group = "dig", label = "Stuck from this deep", min = 0.5, max = 1, step = 0.05, value = 0.9 },
    -- Below the winch's strongest pull (14), so that it can pull a car out.
    { id = "stuckDrag",   group = "dig", label = "Hold when stuck", min = 3, max = 15, step = 0.5, value = 11 },

    { id = "pickMetres",  group = "tyres", label = "Tyres muddy up over", unit = "m", min = 2, max = 60, step = 1, value = 12 },
    { id = "cleanMetres", group = "tyres", label = "Tyres clean off over", unit = "m", min = 20, max = 600, step = 10, value = 150 },
    { id = "muddyGrip",   group = "tyres", label = "Grip lost on hard ground, muddy", min = 0, max = 0.9, step = 0.05, value = 0.45 },
    { id = "waterClean",  group = "tyres", label = "Water cleans faster by", unit = "x", min = 1, max = 20, step = 1, value = 6 },

    { id = "floodFull",   group = "tyres", label = "Water this deep makes mud liquid", unit = "m", min = 0.05, max = 1.5, step = 0.05, value = 0.4 },
    { id = "waterDrag",   group = "tyres", label = "Water's own drag, each metre deep", unit = "m/s2", min = 0, max = 8, step = 0.5, value = 2 },
    { id = "dragFull",    group = "tyres", label = "Drag is full from", unit = "m/s", min = 0.2, max = 5, step = 0.1, value = 2 },
    { id = "dragSpeed",   group = "tyres", label = "Drag grows with speed, each m/s", unit = "x", min = 0, max = 0.3, step = 0.01, value = 0.05 },
    { id = "ease",        group = "tyres", label = "Ground changes ease in over", unit = "s", min = 0.05, max = 1.5, step = 0.05, value = 0.25 },
}
MOST_DRAG = 12 -- all of it together, so a winch still wins

SOAK_SLIDER = { id = "rain", label = "Changes this far when soaked", min = 0, max = 1, step = 0.05 }

-- The server works the ground's wetness out with these, the same for everyone.
RAIN_SLIDERS = {
    { id = "soakMin",  label = "Heavy rain soaks dry ground in", unit = "min", min = 1, max = 60, step = 1, value = 15 },
    { id = "dryMin",   label = "Soaked ground dries in", unit = "min", min = 5, max = 180, step = 5, value = 45 },
    { id = "rainFrom", label = "Ignore rain lighter than", min = 0, max = 0.5, step = 0.05, value = 0.1 },
}

-- What each type of vehicle uses: "stock" is the game's own driving, "shared" the
-- values above, "own" those times its own. The ids are the Vehicles mod's types,
-- but for unlabelled: the ones it gives no type.
TYPES = {
    { id = "suv",        label = "SUVs",       uses = "shared" },
    { id = "pickup",     label = "Pickups",    uses = "shared" },
    { id = "quad",       label = "Quads",      uses = "shared" },
    { id = "van",        label = "Vans",       uses = "stock" },
    { id = "utility",    label = "Utility",    uses = "stock" },
    { id = "sedan",      label = "Sedans",     uses = "stock" },
    { id = "coupe",      label = "Coupes",     uses = "stock" },
    { id = "muscle",     label = "Muscle",     uses = "stock" },
    { id = "sports",     label = "Sports",     uses = "stock" },
    { id = "super",      label = "Super",      uses = "stock" },
    { id = "motorcycle", label = "Motorbikes", uses = "stock" }, -- two wheels: the mod can't bog them yet
    { id = "unlabelled", label = "No type",    uses = "stock" },
}
-- Room for types an admin makes in the panel. One is there once it has a name.
CUSTOM_TYPES = 8
for i = 1, CUSTOM_TYPES do
    TYPES[#TYPES + 1] = { id = "custom" .. i, label = "Custom", uses = "shared", custom = true }
end

TYPE_SLIDERS = {
    { id = "grip",  label = "Grip lost",                unit = "x", min = 0,   max = 2, step = 0.05 },
    { id = "drag",  label = "Drag",                     unit = "x", min = 0,   max = 2, step = 0.05 },
    { id = "dig",   label = "Digs in this fast",        unit = "x", min = 0,   max = 2, step = 0.05 },
    { id = "climb", label = "Climbs out this fast",     unit = "x", min = 0.2, max = 3, step = 0.05 },
    { id = "mud",   label = "Tyres get muddy this fast", unit = "x", min = 0,  max = 2, step = 0.05 },
    { id = "most",  label = "Digs in no deeper than",   min = 0, max = 1, step = 0.05 },
}
