# Bogging

A mod for gta6-ugc-mp servers: soft ground takes grip and drags at a car, spinning
wheels dig it in until it is stuck, and mud stays on the tyres for a while.

- **Ground** sets grip and drag (`config.lua`, by surface; `surfaces.lua` sorts the
  game's materials into surfaces).
- **Digging in** comes from wheelspin. Rolling climbs out again; easing off or rocking
  gets a car out until it is too deep, then it needs a tow or a winch.
- **Wheels** take a moment to spin up, so tapping the throttle crawls. Going back and
  forth rocks: for a moment after each turn the hole holds less.
- **Tyres** count: `tyres.lua` reads the ones fitted from the car's parts, and each
  family loses more or less in mud and in sand (`config.lua`).
- **Crawling** sinks a car too, but only in soft and liquid mud, and very slowly.
- **Water** turns mud to liquid mud, by its depth over the ground at each wheel.
  Mud that only looks wet (the game's `mud_wet`) is damp mud: slippery, not deep.
- **Muddy tyres** lose grip on hard ground until they have rolled clean.

F4 or `/bogging` opens the readout: every value the script works with. With the sliders
open, what you change applies at once and is kept on your PC; closing them logs it as
`tuned:` in `ugc.log`. `/bogmark <words>` notes the ground under you in the log.

**Not there yet.** Rain and wet ground. Wheelspin is worked out from the pedals and the
speed: scripts can't read the wheels. Grip is one value for every car on the player's PC,
traffic included, not one per wheel. It needs the research builds of the client and
ViceHook (`Vehicles.tyreGripProbe`, gta6-ugc-mp N311).

`python tests/test.py` drives the model in a made-up car and the client in a made-up game
(needs `lupa`).
