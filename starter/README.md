# Starter templates

One script (`starter/new.py`) creates a new project folder with a pinned copy of `addons/anka_world`, `tools/` and the Atum World rules (`atum.lock.json` and `engine.py`).

## Place starter (default)

```sh
python3 starter/new.py "Name of the place" FOLDER [--finish tropical_city|dry_coast|temperate_brick] [--branch main]
```

Lives in `starter/place/`. Gives a place with latitude-based lighting, a clock, rain, walking, a mapped town and car hookup, photographs, saves and fixed-view capture.

## Story starter (`--story`)

```sh
python3 starter/new.py my-game --story [--branch main]
python3 starter/new.py "Name of the game" FOLDER --story [--branch main]
```

Lives in `starter/story/`. Gives a complete, journal-free, playable story game from one command:

- **Flow:** title menu -> walk around a small courtyard -> talk (`Cinema.talk`) -> choice -> act at a marked spot -> readable paper -> mission card -> second mission that depends on the choice and on opening hours (17:00–22:00) -> end card.
- **Systems wired:** `lighting`, `walking`, `people/standin.gd` + `people/controller.gd` (`feet`, `wrists`, `face`, `gestures`), `camera/view.gd` + `sight.gd`, `staging/cinema.gd`, `journey/line.gd` + `step_host.gd`, `regard/regard.gd` + `schedule.gd`, `audio/voices.gd` (`acoustics.gd` off by default), `interface/` (`menu`, `choice`, `story_card`, `paper`, `presenting`, `settings`, `settings_screen`, `keys`, `spots`, `marks`, `loc`, `look`, `lesson_card`, `legend`, `keep`), `lab/walker.gd` and `tools/story/check.py`.
- **Shape:** all story, dialogue, choices, cast, schedules, places and English/Vietnamese words live as plain JSON under `game/data/`, connected by one short glue file (`game/main.gd`). Replace `game/data/` with your own story and write no mechanics.
- **People:** uses `addons/anka_world/people/standin.gd` by default (zero private files or downloads). Set `"library": "res://people"` in `game/data/people.json` when real rigged characters are ready.
- **Cost & limits:** lightweight JSON + low-poly stand-ins; intentionally journal-free, no combat/vehicles/voice-over/touch overlay included out of the box.

Verified by `tests/starter.py` (including headless open, `lab/walker.gd` across both branches, opening hours and mid-run saves, `tools/story/check.py --strict`, English/Vietnamese switching, synthetic keyboard and gamepad input, and five hand-injected faults).
