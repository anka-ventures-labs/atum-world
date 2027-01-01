# story

Shared host for data-driven story games (`Node3D`). A game keeps its data, place, custom step kinds, custom player or extra screens, and lets `addons/anka_world/story/` wire everything else.

| File | Job |
| --- | --- |
| `story_game.gd` | `Node3D` host: loads `manifest.json` and story JSON tables, runs `line` + `step_host` + `regard` + `schedule` + `clock`, spots/marks/notices/wait spots, player/camera/audio hooks, and coordinates `cast.gd`, `screens.gd` and `saves.gd` |
| `cast.gd` | Cast library (`People` or `StandIn`), world `Controller`s, and staged `Cinema.talk` conversations driving facial moods and talking (`people/face.gd`) and everyday gestures (`people/gestures.gd`) cleanly across hurry, skip and abort |
| `screens.gd` | `Loc`, `Keys`, `Settings`, `SettingsScreen`, `Menu`, `Choice`, `StoryCard` (with data-driven `standing` and `first` rows), `Paper`, `Journal`, `Touch`, `Presenting`, `Spots`, `Marks`, `LessonCard`, `Legend`, HUD and subtitles |
| `saves.gd` | Versioned saves (`FORMAT_VERSION = 2`) over `interface/keep.gd`, `v1 -> v2` migration, partial/junk save recovery via `like` + sanitization, and refusing saves mid-conversation |

## Smallest game

```gdscript
extends "res://addons/anka_world/story/story_game.gd"
```

Put your JSON files (`manifest.json`, `place.json`, `people.json`, `missions.json`, `dialogues.json`, `choices.json`, `regard.json`, `schedules.json`, `words/*.json`) in `res://data/` and attach that one-line script to the root `Node3D` of `main.tscn`. Or add `StoryGame.new()` as a child and set `data_dir` / `saves` before `add_child()`.

## Data keys

All game-specific names, places, languages, tasks, wait spots, notices and dynamic card values live in JSON, checked statically by `tools/story/check.py`:

| File | Keys |
| --- | --- |
| `manifest.json` | `root`, `hours_per_day`, `languages`, `language_names` (`{code: label}`), `placeholders` (extra `Loc` variables), `title`, `subtitle`, `end_title`, `credits` (`[{"head", "text"}]`), `moods` / `acts` (optional extra moods/gestures), `placement_verbs` (optional `standing_rules` for `StepHost`), `saving_messages`, `files` (`stops`, `dialogues`, `choices`, `place`, `people`, `regard`, `schedules`, `texts`) |
| `missions.json` | `stops` (each with `id`, `name`, `note`, `when`, `open`, `beats`, `steps`), `lessons`, and `notices` (`[{"id"?, "fact" | "when", "text"}]` — one-shot HUD notices triggered by a fact or condition, persisted in saves). Beat `card` `data` supports `"ends": true` and dynamic `rows` values: `{"standing": "<cast_id>", "prefix"?: "standing."}` and `{"first": [[cond_list, text_key], ...], "else"?: text_key}` |
| `dialogues.json` | `scene_id -> [{"who", "text", "place"?, "to"?, "time"?, "mood"?, "act"?}]`. `mood` drives `people/face.gd` (`neutral`, `smile`, `grin`, `angry`, `worried`, `surprised`, `hurt`, `tired`, `smug`); `act` drives `people/gestures.gd` (`wave`, `nod`, `shrug`, `point`, etc.) and ends cleanly on hurry, skip or abort |
| `choices.json` | `choice_id -> {"over", "ask", "note"?, "seconds"?, "otherwise"?, "leave"?, "first"?, "options": [{"id", "text", "note"?, "shut"?, "then": [...]}]}` |
| `place.json` | `latitude`, `declination`, `aerosol_depth`, `hour`, `acoustics`, `sound_bank`, `start` (`{at, yaw}`), `floors`, `blocks`, `places` (`{id: {at, yaw}}`), optional `wait` (`{"place", "label", "radius"?}` for waiting out closed opening hours), optional `map` (`{"credit"?, "zoom"?, "day"?, "ground"?, "pins": [{"id", "place"|"at", "letter", "says", "note"?, "colour"?, "when"?}]}` for the journal map) |
| `people.json` | `library` (path to a `People` pack or `""` for `StandIn`), `version` (default `"game"`), `player`, `cast` (`id -> {name, note?, knows?, when?, known_at_start?, standing_prefix?, height?, eye?, body?, hair?, top?, legs?, shoes?}`) |
| `regard.json` / `schedules.json` | Passed directly to `regard/regard.gd` and `regard/schedule.gd` |

## Where a game puts its own

Override any hook on a subclass of `StoryGame` (or pass callbacks / call registration helpers when adding `StoryGame` as a child):

| Extension point | Purpose |
| --- | --- |
| `load_data()` | Load tables from another path or in memory |
| `build_place()`, `ground_height_at(at)`, `place_point(id)`, `place_frame(id)` | Supply a real place (mapped town, terrain, rooms, custom sun/sky) instead of `place.json` boxes |
| `build_player()`, `reset_player(at, yaw)`, `step_player(dt)`, `player_position()`, `player_eyes()`, `player_velocity()`, `player_yaw()`, `player_subject()`, `player_seated()`, `snapshot_player()`, `restore_player(data)` | Replace the walking player with a driver, rider or custom controller |
| `build_people()` / `set_people_library(lib)` | Supply a custom `People` character library |
| `build_camera()`, `step_camera(dt)`, `build_audio()` | Custom camera rig/modes or audio setup |
| `register_steps()` / `register_step(key, fn)` | Register game-specific `StepHost` step kinds or `stop/step` handlers |
| `ask_extra(words)` / `on_ask`, `perform_extra(words)` / `on_perform` | Game-specific `line.gd` conditions and results |
| `before_ui()` | Set `Look.*` colours, fonts or fallback scripts before UI creation |
| `extra_keys()`, `on_action(action)` | Add game keys/touch buttons and handle presses |
| `extra_settings()`, `extra_menu_pages()`, `customize_menu(pages)`, `on_menu_action(page, id)` | Extra settings rows and menu pages |
| `map_config()` | Supply `journal.map` (`ground`, `at`, `pins`, `credit`) from a real town or terrain |
| `can_save()`, `save_extra()`, `restore_extra(data)`, `upgrade_save(from_version, data)` | Extra save state, version upgrades and save guards |
| `step_extra(dt)` / `world_stepped(dt)` | Per-frame game hook |

## Cost and limits

- Measured headless in Godot 4.7.2 on Linux (4 turns of 300 walk frames and 120 talk frames on the sample story, shared machine):
  - Before (788-line `starter/story/game/main.gd`, unstepped cinema actors): walk `1,165–1,179 µs/frame`, talk `576–640 µs/frame`.
  - After (`addons/anka_world/story/` with live `Touch`, `Journal`, `Face` + `Gestures` actor stepping): walk `1,274–1,424 µs/frame` (+100–245 µs), talk `1,013–1,214 µs/frame` (+437–574 µs because cinema speakers now animate face moods, speech and gestures every frame instead of standing still).
- Uses `Cinema.talk()` for dialogue scenes; multi-camera authored cutscenes should be supplied by a custom `present_ways` handler or `staging/cinema.gd` directly.
- Saves refuse to write while `cinema.playing()` is true so a player is never stranded mid-conversation; autosaves happen cleanly at spot/choice boundaries. A slot without campaign data (`line`) or with a truncated player position (`at.size() != 3`) is refused without disturbing a live game; corrupt values inside a valid v2 save (bad clock, non-finite coordinates, broken extra fields) are replaced with safe defaults while preserving valid campaign and regard progress.
- Verified by `tests/anka_story_host.gd` (second unlike story: winter relay station, French/German, 3 people, 3 missions with a losable step, no opening hours, custom rover player, custom `calibrate` step kind, mood/act, journal, touch, save versioning/junk/mid-conversation guards) and `tests/starter.py`.
