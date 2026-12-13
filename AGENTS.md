# Notes for AI coding assistants

Read this before changing anything. It keeps changes from many contributors compatible.

## Project

Open-world game set in real Indian neighbourhoods. Godot 4.3+, GDScript only.
Maps come from OpenStreetMap through `tools/osm_to_game.py`.

## Structure

- `game/scripts/main.gd`: world setup, spawning, enter/exit vehicles, HUD, input map
  (actions are defined in code in `_setup_input`, not in project.godot).
- `game/scripts/city_builder.gd`: turns the map JSON into merged meshes. Keep it merged:
  one mesh per material, never one node per building.
- `game/scripts/vehicle.gd`: arcade driving, horn, and the traffic autopilot.
- `game/scripts/player.gd`, `camera_rig.gd`, `cow.gd`.
- Coordinates: metres, +x east, -z north, y up, origin at the map's spawn point.
- Traffic drives on the **left**.

## Conventions

- Static typing in GDScript (`var x: float`, `:=` where the type is obvious).
- Tabs for indentation in `.gd` files.
- Build things in code or as `.tscn` scenes; don't commit `.godot/` (editor cache).
- New maps: run the converter, put the JSON in `game/data/`, keep the attribution field.
- One feature per pull request. Don't reformat files you aren't changing.

## Before you finish

```bash
godot --headless --path game --import
godot --headless --path game --quit-after 300
godot --headless --path game --quit-after 600 -- --autodrive   # prints position, speed and moving traffic
```

All must finish with no `SCRIPT ERROR` or `ERROR` lines, and in `--autodrive` the speed
should reach ~50 km/h with most traffic moving. To look at it, render frames instead of
running headless: `godot --path game --write-movie /some/dir/f.png --fixed-fps 30 --quit-after 200 -- --autodrive`
(or `-- --overview` for a view from above).

## Content rules

Original game only: never copy names, characters, maps, art or music from an existing
game. Use invented brands. No violence at real religious sites, schools or hospitals, and
no real public figures.
