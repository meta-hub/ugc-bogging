# Bogging

A mod for gta6-ugc-mp servers: soft ground takes grip and drags at a car, spinning
wheels dig it in until it is stuck, and rain softens the ground further.

**Needs** the Vehicles mod, and players on Beta 0.1.64 or newer.

## Driving

- **Mud, sand, dirt and grass** each have their own grip and drag. Water over mud turns
  it to liquid mud, the deeper the worse.
- **Wheelspin digs you in.** Rolling climbs out again. Ease off, or rock back and forth,
  before it is too deep; after that you need a tow or a winch.
- **Crawling** is safe nearly everywhere: only soft and liquid mud swallow a slow car, and
  very slowly.
- **Each wheel has its own ground**, hole, mud and grip: two wheels on the verge slip while
  the other two still pull.
- **Tyres** matter: mud tyres lose less in mud, sand tyres less in sand. Muddy tyres slip
  on tarmac until they have rolled clean.
- **Rain** soaks the ground over some minutes, and it dries again afterwards. Dirt turns to
  mud; loose sand gets firmer.

SUVs, pickups and quads bog. Everything else drives as the game made it, until an admin
says otherwise. Motorbikes can't bog.

## The panel

**F4** or `/bogging` opens it. Everyone can look at the values, and at the Debug page,
which shows what the mod is doing and can stay on screen while driving.

Admins are the players with `command.bogging.admin`, which `command` covers. They can:

- change any value, feel it on their own car first, then **push** it to everyone, and go
  back to one of the last 8 pushes;
- set each type of vehicle to stock, to the shared values, or to multipliers of its own;
- add vehicles the game data gives no type, such as buggies and trucks, to any type but
  motorbikes;
- make up to 8 types of their own, with any vehicles that can bog in them;
- choose whether players must use the server's values or may tune their own;
- hold the ground dry, wet or soaked, or let it follow the rain.

Pushes are kept in the server's `resource-data/bogging`. What was never pushed is as
`config.lua` has it. Players' own values, and what an admin hasn't pushed yet, stay on
their PC.

## Good to know

- The ground is equally wet over the whole map: the server goes by how hard the players'
  games say it rains.
- Only the car you drive loses grip: traffic and other players' cars keep theirs.
- The car's drag, and whether it is stuck, come from all its wheels together.
- Wheelspin is worked out from the pedals and the speed, since scripts can't read the
  wheels.

## Changing the mod

`config.lua` has every value, `surfaces.lua` sorts the game's ground materials into
surfaces, `tyres.lua` the tyres into families, and `model.lua` does the sums.
`/bogmark <words>` notes the ground under you in the player's `ugc.log`, for a material that
feels wrong. `python tests/test.py` runs the tests (needs `lupa`).

The panel's font is Barlow, under the SIL Open Font License (`ui/fonts/Barlow-OFL.txt`).
