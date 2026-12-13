# Contributing

Everyone is welcome: coders, 3D artists, people who know their street well, and
people who build things with AI assistants (Claude Code, Cursor, Copilot and so on).

## Ways to help

| You have | You can |
| --- | --- |
| Local knowledge | Fix your area on openstreetmap.org (names, building floors, missing roads), then open an issue to re-import it |
| Photos of a place | Open an issue with **reference** photos of a landmark, so someone can model it |
| 3D skills | Model a landmark, shop front, vehicle or prop (Blender → `.glb`) |
| Code (yourself or with AI) | Take an issue labelled `good first issue` |

## Rules for photos and references

- Only submit photos you took yourself, or ones under a free licence (say which one).
- Blur faces and number plates.
- No photos inside private homes or of people who did not agree to it.

## Rules for game content

- This is an original game. Do not copy names, characters, art, music, maps or
  logos from any existing game.
- Use made-up brand names for shops and products.
- No violence or crime missions set at real religious places, schools or hospitals,
  and no real politicians or other public figures.

## Pull requests

- Keep each pull request small and about one thing.
- The game must still open and run (`godot --headless --path game --quit` with no errors).
- If an AI wrote part of it, say so in the description. You're still responsible
  for checking it works.
- Never commit secrets, API keys, or raw `.osm` downloads (`tools/data/` is ignored).

By contributing you agree your code is released under MIT and your assets under
CC BY-SA 4.0.
