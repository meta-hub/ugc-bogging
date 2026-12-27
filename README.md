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

- **Rain** wets the ground and it dries again. Each surface moves towards a wetter one:
  packed dirt to damp mud, soft mud towards liquid mud; loose sand gets firmer. Players'
  games say how hard it rains, and the server takes the middle and keeps one wetness for
  everyone, the whole map alike.
- **Types of vehicle** (the Vehicles mod's) are stock, use the shared values, or multiply
  them with their own. Off-road is a type of your own: put any models in it. By default
  SUVs, pickups, quads and Off-road bog, and the rest is stock.

**The panel** is on F4 or `/bogging`. Its Debug page shows every value the script works
with, and stays on screen while driving if you like. `/bogmark <words>` notes the ground
under you in the log.

**Who sets the values.** Players with `command.bogging.admin` (which `command` covers) are
admins: what they change counts on their own car until they push it to everyone. They
choose whether players must use the server's values or may tune their own, can replace
the players' own with a push, go back to one of the last 8 pushes, and hold the ground
dry, wet or soaked whatever the weather. Players' own values and admins' drafts are kept
on their PC, for each server; pushes are kept in the server's `resource-data/bogging`.
Anything never pushed is as `config.lua` has it. Leaving the panel logs what was changed
as `tuned:` in `ugc.log`.

**Limits.** Wheelspin is worked out from the pedals and the speed: scripts can't read the
wheels. Grip is one value for every car on the player's PC, traffic included, not one per
wheel. Bikes can't bog. It needs the Vehicles mod, and a client and ViceHook with
`Vehicles.setTyreGrip` (player Beta 0.1.60).

`python tests/test.py` drives the model in a made-up car, the client in a made-up game
and the server with made-up players (needs `lupa`).
