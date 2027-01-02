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

Lives in `starter/story/`. Gives a complete, playable story game built on `addons/anka_world/story/story_game.gd` from one command:

- **Flow:** title menu -> walk around a small courtyard -> talk (`Cinema.talk` with facial moods and everyday gestures) -> choice -> act at a marked spot -> readable paper -> dynamic mission card -> journal (missions, people with standing, papers, courtyard map, lessons) -> second mission that depends on the choice and on opening hours (17:00–22:00) -> end card.
- **Shared story host:** `addons/anka_world/story/` (`story_game.gd`, `cast.gd`, `screens.gd`, `saves.gd`) wires `lighting`, `walking`, `people/standin.gd` + `people/controller.gd` (`feet`, `wrists`, `face`, `gestures`), `camera/view.gd` + `sight.gd`, `staging/cinema.gd`, `journey/line.gd` + `step_host.gd`, `regard/regard.gd` + `schedule.gd`, `audio/voices.gd` (`acoustics.gd` off by default), `interface/` (`menu`, `choice`, `story_card`, `paper`, `journal`, `touch`, `presenting`, `settings`, `settings_screen`, `keys`, `spots`, `marks`, `loc`, `look`, `lesson_card`, `legend`, `keep`), `lab/walker.gd` and `tools/story/check.py`.
- **Shape:** all story, dialogue, moods/acts, choices, notices, cast, schedules, wait spot, map, places and English/Vietnamese words live as plain JSON under `game/data/`. `game/main.gd` is ~80 lines (extending `story_game.gd` plus `--capture` views). Replace `game/data/` or override hooks on `story_game.gd` (real place, custom player, custom steps, extra screens/settings) without editing the module.
- **People:** uses `addons/anka_world/people/standin.gd` by default (zero private files or downloads). Set `"library": "res://people"` in `game/data/people.json` when real rigged characters are ready.
- **Cost & limits:** lightweight JSON + low-poly stand-ins; no combat, stealth, vehicles or voice-over included out of the box.

Verified by `tests/starter.py` (headless open, `tools/story/check.py --strict`, `lab/walker.gd` across both branches, opening hours and mid-run saves, mood/act, journal, touch fit, EN/VI switching, synthetic keyboard and gamepad input, and five hand-injected faults) and `tests/anka_story_host.gd` (a second unlike winter station story in French and German with a rover player, custom step kind and losable mission).

## Second story example (`starter/examples/salt_watch/`)

[Salt Watch](examples/salt_watch/README.md) is a second unlike story game (north-sea stone pier, EN/FR, maritime slate/brass palette, stacked 3.2 m tower deck with real `walking/climb.gd` ladder climbing) built by following [GAME_PLAYBOOK.md](../GAME_PLAYBOOK.md) and checked by `tests/example_salt_watch.py`.
