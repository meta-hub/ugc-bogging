-- Every number worth tuning. The F4 panel makes a slider of each: what feels
-- right there belongs here.
--
-- grip: times the game's own grip on that ground. drag: m/s2 against the car.
-- sink: how deep it can dig in, 1 being stuck. crawl: how fast driving slowly
-- sinks it, 1 being the crawl slider's full rate. mud: how muddy tyres get.
SURFACES = {
    { id = "hard",      label = "Tarmac, stone",   grip = 1.00, drag = 0.0, sink = 0.00, crawl = 0.0, mud = 0.0 },
    { id = "gravel",    label = "Gravel",          grip = 0.80, drag = 0.5, sink = 0.15, crawl = 0.0, mud = 0.0 },
    { id = "dirt",      label = "Packed dirt",     grip = 0.85, drag = 0.3, sink = 0.00, crawl = 0.0, mud = 0.05 },
    { id = "loosedirt", label = "Loose dirt",      grip = 0.65, drag = 1.0, sink = 0.35, crawl = 0.0, mud = 0.10 },
    { id = "grass",     label = "Grass, leaves",   grip = 0.70, drag = 0.5, sink = 0.15, crawl = 0.0, mud = 0.05 },
    { id = "sand",      label = "Packed sand",     grip = 0.75, drag = 0.8, sink = 0.25, crawl = 0.0, mud = 0.0 },
    { id = "loosesand", label = "Loose sand",      grip = 0.50, drag = 2.5, sink = 0.90, crawl = 0.0, mud = 0.0 },
    { id = "hardmud",   label = "Hard mud",        grip = 0.65, drag = 1.0, sink = 0.35, crawl = 0.0, mud = 0.35 },
    { id = "softmud",   label = "Soft mud",        grip = 0.35, drag = 3.0, sink = 1.00, crawl = 0.4, mud = 0.85 },
    { id = "wetmud",    label = "Wet mud, swamp",  grip = 0.30, drag = 4.0, sink = 1.00, crawl = 1.0, mud = 1.00 },
}

SURFACE_SLIDERS = {
    { id = "grip",  label = "Grip",            min = 0.05, max = 1,  step = 0.05 },
    { id = "drag",  label = "Drag",            min = 0,    max = 10, step = 0.25 },
    { id = "sink",  label = "How deep",        min = 0,    max = 1,  step = 0.05 },
    { id = "crawl", label = "Sinks at a crawl", min = 0,   max = 1,  step = 0.05 },
    { id = "mud",   label = "Muddies tyres",   min = 0,    max = 1,  step = 0.05 },
}

SLIDERS = {
    { id = "digSeconds",  group = "dig", label = "Full wheelspin digs in fully after", unit = "s", min = 2, max = 60, step = 1, value = 9 },
    { id = "spinSpeed",   group = "dig", label = "Wheel speed at full throttle", unit = "m/s", min = 5, max = 30, step = 1, value = 14 },
    { id = "spinFrom",    group = "dig", label = "Wheelspin that starts digging", unit = "m/s", min = 0, max = 10, step = 0.5, value = 3 },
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

    { id = "dragFull",    group = "tyres", label = "Drag is full from", unit = "m/s", min = 0.2, max = 5, step = 0.1, value = 2 },
    { id = "ease",        group = "tyres", label = "Ground changes ease in over", unit = "s", min = 0.05, max = 1.5, step = 0.05, value = 0.25 },
}
MOST_DRAG = 12 -- all of it together, so a winch still wins
