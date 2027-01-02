# __NAME__

A small, playable story game built on [Atum World](https://github.com/anka-ventures-labs/atum-world)'s shared story host (`game/addons/anka_world/story/`). Needs Godot 4.7.2 and Python 3.

```sh
$GODOT --path game                                             # play: WASD/stick to walk, E/A to use, J/X for journal, T/Y to wait, Esc/Start to pause
python3 atum/tools/story/check.py game/data/manifest.json      # static check of missions, words, dialogue, moods/acts, choices, place and schedules
GODOT=$GODOT python3 atum/tools/play/check.py tests/checks.json
```

It opens on the title menu over a sunlit courtyard and runs through two connected missions with a live choice, facial moods and everyday gestures in dialogue, a readable notice, dynamic mission cards, a journal (missions, people met with standing, papers, courtyard map and lessons), touch controls for phones, opening hours (17:00–22:00), pause, settings with live key rebinding, versioned saves that load, and two languages (English and Vietnamese). All shared wiring lives in `game/addons/anka_world/story/`; `game/main.gd` only extends `story_game.gd` and keeps the sample's fixed-view `--capture`.

## Replace with your own game

| To change | Edit |
| --- | --- |
| **Story, missions & notices** | `game/data/missions.json` (`stops`, `steps`, `open`, `in`/`drop`, `beats` with `{"standing": ...}` / `{"first": ...}` card rows, `notices`, and `lessons`) and `game/data/choices.json` |
| **Dialogue, moods & acts** | `game/data/dialogues.json` (`who`, `text`, `place`, `mood` for `people/face.gd`, `act` for `people/gestures.gd`). Unknown moods or acts fail `check.py` |
| **Words & languages** | `game/data/manifest.json` (`languages`, `language_names`, `placeholders`, `files.texts`) and `game/data/words/*.json`. Run `check.py` to catch missing keys or mismatched `{placeholders}` |
| **Place, wait spot & map** | `game/data/place.json` (`floors`, `blocks`, `places`, `wait`, `map`, `start`, `latitude`/`declination`/`hour`). Override `build_place()` / `map_config()` in `game/main.gd` for a real place instead of boxes |
| **People & relationships** | `game/data/people.json` (including journal `note` and `knows`), `game/data/regard.json` and `game/data/schedules.json` |
| **Custom player, steps or look** | Override hooks on `story_game.gd` in `game/main.gd` (`build_player()`, `register_steps()`, `ask_extra()`, `perform_extra()`, `before_ui()`, `extra_settings()`, `extra_menu_pages()`, `save_extra()`, `step_extra()`). See `game/addons/anka_world/story/README.md` |

`$GODOT --headless --path game --script "$PWD/atum/tools/play/start_picture.gd"` puts the name of the game in the window while it starts, which can take many seconds and is plain dark until then.

## Putting real people in

By default `game/data/people.json` leaves `"library": ""` empty, so the game uses `addons/anka_world/people/standin.gd` (rigged blockout figures with no external files or downloads).

To switch to real rigged characters:
1. Build or copy a `People` character library (`looks.json` + `game/*.res`) into `game/people/` (see `atum/PLAYBOOK.md` and `game/addons/anka_world/people/README.md`). Record its maker, licence and SHA-256 in `CREDITS.md`.
2. Set `"library": "res://people"` in `game/data/people.json` and match each character's key (`player`, `linh`, `tuan` or your own IDs) to a look ID in `looks.json`.
3. No code in `game/main.gd` needs to change: both `StandIn` and `People` use the same `figure()`, `Controller`, `Feet`, `Wrists`, `Gestures` and `Face` pipeline.

## Sound

`audio/voices.gd` is wired and `audio/acoustics.gd` stays off (`"acoustics": false` in `place.json`). Add a sound bank (`game/assets/sounds/story.json` + `.bin` built with `atum/tools/sound_bank.py`) and call `voices.play(...)` on your events.

## What it costs and what it cannot do

- **Cost:** pure JSON loading and a few low-poly stand-in meshes/figures; headless playthrough across all `lab/walker.gd` modes takes a few seconds and uses minimal memory.
- **Not included:** no combat, stealth, vehicles, voice-over recordings, or real architectural meshes. Add those from `game/addons/anka_world/` and override the corresponding hooks in `game/main.gd` as your game needs them.
- **Engine updates:** never edit `game/addons/anka_world/` or `atum/`. Update from Atum World with `python3 engine.py update ENGINE SHA` and verify with `python3 engine.py`.
