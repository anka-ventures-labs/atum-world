# __NAME__

A small, playable story game built on [Atum World](https://github.com/anka-ventures-labs/atum-world). Needs Godot 4.7.2 and Python 3.

```sh
$GODOT --path game                                             # play: WASD/stick to walk, E/A to use, T/Y to wait, Esc/Start to pause
python3 atum/tools/story/check.py game/data/manifest.json      # static check of missions, words, dialogue and schedules
GODOT=$GODOT python3 atum/tools/play/check.py tests/checks.json
```

It opens on the title menu over a sunlit courtyard and runs through two connected missions with a live choice, a readable notice, a mission card, opening hours (17:00–22:00), pause, settings with live key rebinding, saves that load, and two languages (English and Vietnamese). Everything is driven by plain JSON files under `game/data/` and connected by one short glue script (`game/main.gd`).

## Replace with your own game

| To change | Edit |
| --- | --- |
| **Story & missions** | `game/data/missions.json` (`journey/line.gd` stops, steps, opening hours `open`, delayed `in`/`drop` consequences, `beats` for scenes/papers/cards/rewards, and contextual `lessons`) and `game/data/choices.json` |
| **Dialogue** | `game/data/dialogues.json` (lines played by `Cinema.talk`), with speaker names and line text keys in `game/data/words/*.json` |
| **Words & languages** | `game/data/words/en.json` and `game/data/words/vi.json` (add another language code to `manifest.json`, `main.gd`'s `Loc` config and `Settings.standard` `names`). Run `check.py` to catch missing keys or mismatched `{placeholders}` |
| **Place** | `game/data/place.json` (`floors`, `blocks`, named `places` anchors, `start`, `latitude`/`declination`/`hour`). Every visible block also stops `walking/walker.gd` and `camera/sight.gd`. Set `"acoustics": true` to turn on `audio/acoustics.gd` |
| **People & relationships** | `game/data/people.json`, `game/data/regard.json` and `game/data/schedules.json` |
| **Look (colours & fonts)** | Set `Look.accent`, `Look.plate`, `Look.ink`, `Look.set_type(...)` or `Look.add_fallback(...)` before UI creation in `game/main.gd` (`game/addons/anka_world/interface/README.md`) |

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
- **Not included:** no journal (intentionally journal-free), no combat, stealth, vehicles, voice-over recordings, real architectural meshes, or touch overlay. Add those from `game/addons/anka_world/` as your game needs them.
- **Engine updates:** never edit `game/addons/anka_world/` or `atum/`. Update from Atum World with `python3 engine.py update ENGINE SHA` and verify with `python3 engine.py`.
