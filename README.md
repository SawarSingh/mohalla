# Mohalla (working title)

An open-source, open-world game set in real Indian neighbourhoods. Walk around,
hop into an auto-rickshaw or a car, and drive through streets built from
[OpenStreetMap](https://www.openstreetmap.org) data. Anyone can add their own area.

The first area is **Dwarka Sector 19, New Delhi** (about 2 km × 2 km).

> Early prototype. The buildings are simple blocks and the vehicles are made of boxes.
> Contributors replace them with proper models over time.

## Play it

1. Install [Godot 4.3 or newer](https://godotengine.org/download) (free and open source).
2. Open Godot, click **Import**, and pick `game/project.godot`.
3. Press **F5** (Run).

Or, from a terminal:

```bash
godot --path game
```

| Key | Action |
| --- | --- |
| W A S D / arrows | Walk, or drive |
| Mouse | Look around |
| Shift | Run |
| Space | Jump (on foot), brake (driving) |
| E | Get into / out of a vehicle |
| H | Horn |
| Esc | Free the mouse |

## What's in it right now

- 580 buildings, 587 roads and 106 parks and other areas from OpenStreetMap, built into 3D
  (the converter skips buildings that OpenStreetMap draws across a road, so traffic isn't blocked)
- A player you can walk around as
- An auto-rickshaw and a car parked near the start, which you can get into and drive
- Traffic that drives on the left and stops for people, cows and other vehicles
- Cows that wander about
- Place names floating over buildings and parks

## Add your own area

```bash
# 1. Download an area from OpenStreetMap (bbox = west,south,east,north; keep it about 2 km wide)
curl -o tools/data/my_area.osm \
  "https://api.openstreetmap.org/api/0.6/map?bbox=77.2150,28.6250,77.2250,28.6350"

# 2. Convert it. --spawn is the lat,lon where the player starts.
python3 tools/osm_to_game.py tools/data/my_area.osm game/data/my_area.json \
  --name "Connaught Place" --spawn 28.6315,77.2167

# 3. In game/scenes/main.tscn, change map_file to res://data/my_area.json
```

The quickest way to make an area look more real is to improve OpenStreetMap
itself: add building heights (`building:levels`), names and missing roads at
openstreetmap.org. Then re-run the converter, and everyone benefits.

## Project layout

```
game/                Godot project
  data/              Map files made by the converter
  scenes/main.tscn   Entry scene
  scripts/           All game code (GDScript)
tools/
  osm_to_game.py     OpenStreetMap → game map converter
  data/              Raw .osm downloads (not committed)
```

## Licences

- **Code**: MIT, see [LICENSE](LICENSE).
- **Art, models, sounds** contributed to this repo: CC BY-SA 4.0, see [ASSETS_LICENSE.md](ASSETS_LICENSE.md).
- **Map data**: © OpenStreetMap contributors, [ODbL 1.0](https://opendatacommons.org/licenses/odbl/).

See [CONTRIBUTING.md](CONTRIBUTING.md) to help build it, with or without an AI assistant.
