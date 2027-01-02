# Atum World · from one page of idea to a playable story game

This document takes an engineer or agent who has never seen this repository from a one-page game idea to a checked, photographed, exportable story game built on Atum World (Godot 4.7.2). Read [AGENTS.md](AGENTS.md) first. For building a real place from maps, surveys and photographs, read [PLAYBOOK.md](PLAYBOOK.md). For traps already paid for, read [LESSONS.md](LESSONS.md).

---

## 1. From idea to a running game

### Step 1 · One page of idea

- **Decide:** premise, era and setting, 2–4 cast members with distinct silhouettes and goals, 2+ connected missions, at least one real choice with a consequence, opening hours (if time of day matters), one readable paper, one spoken scene, two languages, colour palette, and which shared mechanics beyond walking the story needs.
- **Files:** keep this as a short `DESIGN.md` in your game repository before editing JSON. Keep real names, studio cast files and private reference photographs out of public Git ([AGENTS.md](AGENTS.md)).
- **How to see it worked:** every mission can be listed as `when -> steps -> beats -> facts`, and every mechanic maps to a row in [Section 2](#2-what-to-use-and-what-is-proven).
- **What usually goes wrong:** writing mission JSON before deciding facts and consequences, or planning a mechanic without checking whether it exists or what its limits are.

### Step 2 · Start the repository

- **Decide:** game title, folder name, and whether to pin `main` or a branch (`--branch`).
- **Command:**
  ```sh
  git -C atum-world fetch origin
  python3 atum-world/starter/new.py "Title of the Game" my-game --story
  ```
- **Files created:** `engine.py`, `atum.lock.json`, `atum/` (docs and tools), `game/addons/anka_world/`, `game/main.gd` (~150 lines extending `story_game.gd` plus `--capture`), `game/main.tscn`, `game/data/*.json`, `tests/story.gd`, `tests/checks.json`. See [starter/README.md](starter/README.md).
- **How to see it worked:**
  ```sh
  python3 engine.py
  python3 atum/tools/story/check.py game/data/manifest.json --strict
  GODOT=/path/to/godot python3 atum/tools/play/check.py tests/checks.json
  ```
- **What usually goes wrong:** omitting `--story` (which scaffolds a place starter from `starter/place/` instead of a story game), editing `game/addons/anka_world/` directly (which `engine.py` rejects), or passing `--finish` with `--story` (refused).

### Step 3 · World and place

- **Decide** between three paths:
  1. **Invented place (fastest slice):** edit `game/data/place.json` (`latitude`, `declination`, `aerosol_depth`, `hour`, `start`, `floors`, `blocks`, `places`, optional `wait`, optional `map`). Every stand-in number carries `"from": "stand-in"`.
  2. **Mounted real place package:** pin a versioned place repository (`place.package.json`) read-only under `game/places/<id>/` with [tools/play/place.py](tools/play/README.md#places-as-packages-placepackagejson-and-placepy), then set `"place": "<id>"` in `game/data/place.json` (both `starter/place` and `starter/story` stand it automatically via [place/mounted.gd](addons/anka_world/place/mounted.gd) `Mounted.stand()` and `Mounted.step()`). Keep game overrides in `game/data/overlays/<id>/` or `place.json` `"facts"` / `"mounted"` options, and read extra files via `addons/anka_world/place.gd` (`Place.load_data()`, `Place.path()`):
     ```sh
     python3 atum/tools/play/place.py take ../place-repo FULL_40_HEX_SHA --branch main --store /path/to/store --engine ../atum-world
     "$GODOT" --headless --path game --import
     python3 atum/tools/play/place.py check
     ```
  3. **New real place:** build a mapped town or surveyed coast following [PLAYBOOK.md](PLAYBOOK.md) (`tools/streets/fetch.py`, `tools/streets/build.py`, `tools/finish/dress.py`, `tools/landscape/`), then override `build_place()`, `ground_height_at()`, `place_point()`, `place_frame()` and `map_config()` in `game/main.gd`.
- **Excerpt (`game/data/place.json`):**
  ```json
  {
    "latitude": {"value": 46.5, "from": "stand-in"},
    "hour": 14.5,
    "start": {"at": [0.0, 0.0, 6.0], "yaw": 0.0},
    "wait": {"place": "bench_spot", "label": "spot.wait", "radius": 2.5},
    "floors": [{"min_x": -12.0, "max_x": 12.0, "min_z": -12.0, "max_z": 12.0, "y": 0.0, "color": "#7b8085", "from": "stand-in"}],
    "blocks": {"pier_wall": {"at": [0.0, 1.2, -10.0], "size": [16.0, 2.4, 0.8], "color": "#646c72", "from": "stand-in"}},
    "places": {"bench_spot": {"at": [-4.0, 0.0, 3.0], "yaw": 1.57}}
  }
  ```
- **How to see it worked:** open `game/main.tscn` (or run `tests/story.gd`); every `places` entry stands on a valid floor and outside solid `blocks`.
- **What usually goes wrong:** putting a spot inside a `blocks` AABB (unreachable), forgetting `places/*.bin,places/*.txt,*CREDITS.md` in `export_presets.cfg`, forgetting `"indoor": true` on an indoor place/floor when you want `camera/sight.gd`'s 2.35 m default ceiling, or leaving `ground.floors` / `blocks` without `low`/`high` on stacked storeys (see [walking/README.md](addons/anka_world/walking/README.md)).

### Step 4 · Cast

- **Decide:** player and NPC IDs, heights, eye heights, colours (for `StandIn`), and journal bios (`note`, `knows`, optional `known_at_start`).
- **Files:** `game/data/people.json` (read by [story/cast.gd](addons/anka_world/story/cast.gd)). Leave `"library": ""` to start with zero-download rigged `people/standin.gd` figures; switch to `"library": "res://people"` once a real `People` character pack (`looks.json` + `game/*.res`) is ready and credited in `CREDITS.md`. See [people/README.md](addons/anka_world/people/README.md).
- **Excerpt (`game/data/people.json`):**
  ```json
  {
    "library": "",
    "player": {"id": "player", "name": "cast.player", "height": 1.72, "eye": 1.62, "top": "#2f5d62"},
    "cast": {
      "mira": {
        "name": "cast.mira", "note": "cast.mira.note",
        "knows": ["cast.mira.knows.1", {"text": "cast.mira.knows.2", "when": ["fact gate.open"]}],
        "height": 1.68, "eye": 1.58, "top": "#c86d51"
      }
    }
  }
  ```
- **How to see it worked:** cast members appear at their `schedules.json` positions, turn to look at the player within 4.5 m, and animate facial moods and gestures during `Cinema.talk()`.
- **What usually goes wrong:** forgetting to list a speaker in `manifest.json` `"cast"` (caught by `check.py`), or putting two characters at the exact same `place` without staging them.

### Step 5 · Story as data

- **Decide:** stops (missions), steps (`talk`, `use`, `choice`, or custom `kind:*`), opening hours (`open: [from, to]`), choices with consequences (`choices.json`), lost steps (`lost`/`else` + fallback step gated by `requires`), delayed consequences (`in <h> unless <cond>: ...` and `drop`), scenes (`dialogues.json` with `mood` and `act`), papers (`beats` `kind: "paper"` using `interface/leaf.gd`), HUD `notices`, `lessons`, `regard.json`, and `schedules.json`.
- **Files:** `game/data/manifest.json`, `missions.json`, `choices.json`, `dialogues.json`, `regard.json`, `schedules.json`. Full field tables live in [story/README.md](addons/anka_world/story/README.md), [journey/README.md](addons/anka_world/journey/README.md), [staging/README.md](addons/anka_world/staging/README.md), [regard/README.md](addons/anka_world/regard/README.md), and [tools/story/README.md](tools/story/README.md).
- **Excerpt (`game/data/missions.json`):**
  ```json
  {
    "id": "watch", "name": "m2.name", "when": ["done arrival"], "open": [18, 23],
    "beats": [
      {"at": "start", "kind": "card", "id": "m2_in", "data": {"kicker": "card.mission", "title": "m2.name", "short": true}},
      {"after": "inspect", "kind": "paper", "id": "log_sheet", "data": {"title": "paper.log.title", "pages": [{"heading": "paper.log.head", "text": "paper.log.body"}]}},
      {"at": "end", "kind": "card", "id": "m2_out", "data": {"kicker": "card.done", "title": "m2.name", "ends": true, "rows": [["card.standing", {"standing": "mira"}]]}}
    ],
    "steps": [
      {"id": "inspect", "kind": "use", "text": "step.inspect", "label": "spot.inspect", "mark": {"place": "tower"}, "fact": "log.read", "done": ["fact log.read"], "lost": ["fact spotted"], "else": ["fact detour.open"]},
      {"id": "detour", "kind": "use", "text": "step.detour", "label": "spot.detour", "mark": {"place": "back_gate"}, "requires": ["fact detour.open"], "fact": "back.clear", "done": ["fact back.clear"]}
    ]
  }
  ```
- **How to see it worked:** `python3 atum/tools/story/check.py game/data/manifest.json --strict` prints `OK:` with `0 errors, 0 warnings`.
- **What usually goes wrong:** facts set and never read (warning), facts read and never set (error), unknown `mood` or `act` in `dialogues.json`, step `open` window disjoint from stop `open`, casting one person in two places at once (bilocation), or leaking a `spoilers` word/fact early.

### Step 6 · Mechanics: how a game turns each one on

`story_game.gd` wires walking, camera, talks, choices, papers, journal, regard, schedules, touch and saves out of the box. Built-in mechanics are switched on purely by rows of JSON data in `manifest.json` `"mechanics"` and `place.json` — their keys, gamepad buttons, context-hidden touch buttons, camera modes, spots, mission steps, conditions, words, saves and `engine.py` export lists come with them automatically, and a game that names none loads zero extra files. Only one mechanic owns the player at a time (`story_game.claim_player()` / `story_game.release_player()`), and games can still register custom adapters via `build_mechanics()` / `register_mechanic()` or override hooks in `game/main.gd`:

- **Walking & vaults:** wired by default (`walking/walker.gd`, `walking/ground.gd`). Add `ground.add_node()` / `ground.add_mesh()` (`walking/surface.gd`) for stairs/ramps/terrain meshes, `walking/vault.gd` for low rails, and `walking/footpath.gd` for click-to-walk over a town.
- **Climbing, ladders, pipes & ropes:** set `"mechanics": {"climb": true}` (or `{"climb": {"rope": true}}` for grapple ropes) in `manifest.json` and add `"climbs": [{"id", "kind": "ladder"|"pipe"|"ledge"|"rope", "at", "height", "yaw"}]` in `place.json` ([story/mechanics/climb.gd](addons/anka_world/story/mechanics/climb.gd) over `walking/climb.gd` and `walking/rope.gd`). Use `kind: "climb"` / `kind: "rope"` steps and `climbing` / `climbed` / `above` / `below` / `rope_anchored` conditions.
- **Driving cars & riding scooters:** set `"mechanics": {"drive": true}` in `manifest.json` and add `"vehicles": [{"id", "kind": "car"|"scooter", "folder", "at", "yaw"}]` in `place.json` ([story/mechanics/drive.gd](addons/anka_world/story/mechanics/drive.gd) over `streets/ride.gd`, `streets/driver.gd`, `streets/parking.gd`, `vehicles/{car,drive,contact,scooter}.gd`, and `people/astride.gd`). Pull vehicle assets with `python3 engine.py add ENGINE assets/cars/model_y assets/bikes/vinfast_evo200 assets/sounds/everyday`. Use `kind: "drive"` ("drive to"), `kind: "park"` ("park at") and `kind: "stop_at"` ("pull over and stop at") steps and `driving` / `riding_scooter` / `in_vehicle` / `parked` / `parked_at` / `pulled_over` / `cruising` / `vehicle_at` conditions. For roadside service stops and seamless road/town handoffs, wire [streets/wayside.gd](addons/anka_world/streets/wayside.gd) and [onward/corridor.gd](addons/anka_world/onward/corridor.gd).
- **Buildings with rooms, stairs & doors:** add `"buildings": [{"id", "parts", "floors", "stairs", "solids", "doors", "anchors", "rooms", "heard"}]` in `place.json` (mounted lazily by `story_game.gd` via [interior/rooms.gd](addons/anka_world/interior/rooms.gd); standalone places use `interior/rooms.gd` directly). Building anchors join `places`, manual doors appear as localized interaction spots (blocked during scenes), and room polygons register automatically for indoor/outdoor sound muffling.
- **Horses & carts:** set `"mechanics": {"horse": true}` in `manifest.json` and add `"horses": [{"id", "kind": "courier"|"pony"|"war"|"mule"|"ox", "at", "yaw", "seed"}]` in `place.json` ([story/mechanics/horse.gd](addons/anka_world/story/mechanics/horse.gd) over `horses/mount.gd`, `horses/rider.gd`, `horses/reins.gd`, with `assets/horses/stock`). Use `kind: "ride_horse"` steps and `riding_horse` / `on_horse` / `horse_at` conditions. Hitched carts (`horses/cart.gd`) and road companies (`horses/troop.gd`) still wire from code.
- **Fights & sparring lessons:** set `"mechanics": {"fight": true}` in `manifest.json` and add `"fights": {"<id>": {"style", "rivals", "lesson"?}}` in `place.json` or inline on `kind: "fight"` / `kind: "fight_lesson"` steps with `win` / `lose` outcome branches ([story/mechanics/fight.gd](addons/anka_world/story/mechanics/fight.gd) over `fighting/host.gd` and `fighting/lesson.gd`). Non-lethal by default (`"lethal": true` opts in).
- **Stealth, guards, hiding & disguise:** set `"mechanics": {"stealth": true}` in `manifest.json` and add `"stealth": {"rules", "guards", "hides", "outfits"}` in `place.json` ([story/mechanics/stealth.gd](addons/anka_world/story/mechanics/stealth.gd) over `stealth/{pursuit,hunt,guard,senses}.gd`). Use `crouched` / `hidden` / `spotted` / `wanted` / `disguised` / `outfit` / `alert` / `in_zone` conditions and retryable `kind: "stealth"` / `kind: "sneak"` steps that reset cleanly on catch without reloading.
- **Weapons & bow:** load a sheet from `addons/anka_world/weapons/sheets/*.json` and wire `weapons/flight.gd` + `action.gd` + `aim.gd` + `lands.gd` (or `weapons/bow.gd` for bow/crossbow over `flight.gd` and `weapons/blade.gd` for melee), adding `assets/hands` and `assets/sounds/guns` via `engine.py add`.
- **Regard & schedules:** already wired in `story_game.gd` via `regard.json` and `schedules.json`. Use plain words (`bond`, `feeling`, `standing`, `knows`, `spread`, `at`, `available`, `claim`, `meet`) straight in `missions.json` and `choices.json`.
- **Minigames:** there is no shared minigame module in Atum World yet. Keep bespoke one-off minigames as small game-side custom steps (`register_step("kind:...", ...)`) or screens extending `interface/screen.gd`, and give them back if a second game needs the same mechanic.
- **How to see it worked:** run `python3 atum/tools/story/check.py game/data/manifest.json --strict` (checks mechanic names, hold/vehicle/horse/fight references, steps and conditions) and exercise the step in `tests/story.gd` through `Walker` including save/restore.
- **What usually goes wrong:** naming a mechanic step or condition without turning that mechanic on in `manifest.json` `"mechanics"`, referencing a hold/vehicle/horse/fight id that does not exist in `place.json`, or moving `player` after `player.step(dt)` in a custom mechanic (see [one-person.md](docs/plans/one-person.md)).

### Step 7 · Look and light

- **Decide:** UI colour palette (`Look.ink`, `quiet`, `plate`, `edge`, `accent`, `fresh`, `danger`, `paper`, `paper_ink`, `corner`), custom fonts (`Look.set_type()`), latitude/sun/haze in `place.json`, weather (`weather/wet.gd`, `rain.gd`, `sea_mist.gd`), optional evening grading (`lighting/light_rig.gd` `grade` / `air_fog` / `moon_energy`), and optional night face light (`camera/face_light.gd`).
- **Excerpt (`game/main.gd`):**
  ```gdscript
  func before_ui() -> void:
      Look.plate = Color(0.09, 0.12, 0.15, 0.92)
      Look.accent = Color("#d9822b")
      Look.fresh = Color("#d9822b")
      Look.paper = Color("#f4efe4")
      Look.paper_ink = Color("#1f2428")
  ```
- **How to see it worked:** run `--capture` in daylight and dusk/night; verify contrast with `Look.legible()` and check Retina scaling via `display/panel.gd` (`Panel_.fit()`).
- **What usually goes wrong:** setting `Look.*` after `_setup_ui()` (too late), choosing a pale accent without checking contrast (`Look.legible()`), or enabling `ssao_enabled` in Compatibility (`gl_compatibility`).

### Step 8 · Sound and voices

- **Decide:** ambient beds, footsteps, UI/event sounds, venue `"heard"` beds/points/lines ([audio/place_sound.gd](addons/anka_world/audio/place_sound.gd)), and whether wall/room occlusion and echo (`acoustics: true` in `place.json`, or `buildings` with `"rooms"`) are needed.
- **Command & files:** collect CC0/CC BY recordings with maker, licence and URL, write a recipe JSON, and pack a bank with `tools/sound_bank.py`:
  ```sh
  GODOT=/path/to/godot python3 atum/tools/sound_bank.py recipe.json recordings/ game/assets/sounds/
  ```
  Or pull shared banks (`assets/sounds/everyday`, `cafe`, `guns`, `falling_water`) with `python3 engine.py add ENGINE assets/sounds/everyday`. `story_game.gd` auto-loads `place.sound_bank` (default `res://assets/sounds/story.{json,bin}`) into `voices.bank`. See [audio/README.md](addons/anka_world/audio/README.md).
- **Voices & lip-sync:** `audio/bank.gd` + `audio/voices.gd` play recorded clips by dB(A), and `people/words.gd` turns a game-supplied reader callable into mouth curves for `people/face.gd`. `story/cast.gd` currently sets `actor.talking = true` during `Cinema.talk()`; recorded voice-over playback and per-language `Words.line()` readers are wired by the game.
- **How to see it worked:** `voices.play("bell", 68.0, at)` plays without missing-take warnings; `tools/play/clicks.py` checks recordings for audio breaks.
- **What usually goes wrong:** omitting `assets/*.bin` or `data/*.bin` from `export_presets.cfg`, using uncredited clips, or assuming `audio/acoustics.gd` bus filters run in WebGL Sample mode (WebGL degrades quietly to delay + volume attenuation; see [audio/README.md](addons/anka_world/audio/README.md#web-export-behaviour)).

### Step 9 · Screens, languages and words

- **Decide:** supported language codes (`manifest.json` `"languages"` and `"language_names"`), placeholders, and any overrides of built-in `ui.*` strings from `addons/anka_world/interface/words.gd`.
- **Files:** `game/data/words/<lang>.json`. Every screen (`Menu`, `Choice`, `StoryCard`, `Paper` + `Leaf`, `Journal`, `SettingsScreen`) reads `Loc` and rebuilds live on language switch. See [interface/README.md](addons/anka_world/interface/README.md).
- **How to see it worked:** `tools/story/check.py --strict` checks identical key sets and `{placeholder}` parity across every language; `lab/glyphs.gd` (`Look.PLAIN.has_char()`) confirms no missing glyphs; switching language mid-game updates HUD marks, subtitles and screens at once.
- **What usually goes wrong:** leaving a key out of one language file, forgetting `"fingers"` on a lesson so a phone says "Use Stick to walk", or forgetting to declare custom `{placeholder}` names in `manifest.json`.

### Step 10 · Touch, gamepad and keys

- **Decide:** extra actions beyond the default story table (`move`, `look`, `run`, `use`, `wait`, `journal`, `tips`, `hurry`, `skip`, `pause`), their keyboard, gamepad and `"touch"` placements (`main`, `near`, `far`, `side`, `top`, `move`, `edge`, `look`).
- **Files:** override `extra_keys()` and `on_action()` in `game/main.gd`. One table in `interface/keys.gd` drives keyboard, mouse, gamepad, live rebinding (`settings_screen.gd`), `interface/touch.gd`, and `touch_arrange.gd`.
- **Excerpt (`game/main.gd`):**
  ```gdscript
  func extra_keys() -> Array:
      return [{"id": "climb", "keys": [KEY_SPACE], "pad": [JOY_BUTTON_Y],
          "says": "key.climb", "short": "key.climb.short", "icon": "straight",
          "group": "key.group.move", "in": ["play"], "touch": {"play": "near"}}]
  ```
- **How to see it worked:** assert `Touch.faults_in(keys.rows).is_empty()` and `touch.faults(true).is_empty()` on an upright phone (`390x844`) in every language, and drive synthetic keyboard, gamepad and touch events in `tests/story.gd`.
- **What usually goes wrong:** binding two actions in the same `"in"` state to one key/button (clash at startup), naming a touch `"icon"` that is not in `Look.icons` (`interface/look.gd`; add custom SVG paths there in `before_ui()`), using long `short` labels that overflow a 46-point touch button, or polling `Input` directly instead of `keys` when a screen is open.

### Step 11 · Saves

- **Decide:** what extra state beyond `line`, `regard`, `schedule`, `journal`, `clock`, `player`, `met` and `notices` must survive save/load, and when saving is forbidden (`can_save()`).
- **Files:** [story/saves.gd](addons/anka_world/story/saves.gd) over [interface/keep.gd](addons/anka_world/interface/keep.gd) (`FORMAT_VERSION = 2`). Override `save_extra()`, `restore_extra()`, `register_save_steps()`, `upgrade_save()` and `can_save()` in `game/main.gd` (register numbered steps via `register_save_step()`, and import pre-`Keep` saves read-only via `saves.register_legacy()`). Old save files on disk are never overwritten during read migration. Always store plain JSON data only, never Godot objects.
- **How to see it worked:** `lab/walker.gd` `"save_restore"` mode round-trips `snapshot()` through JSON into a fresh scene at every step and queued presentation and asserts equal end-state `ledger` (zero double rewards).
- **What usually goes wrong:** allowing saves mid-conversation (refused by default in `story_game.gd`), forgetting to restore a custom mechanic's state in `restore_extra()`, or mutating a live game when reading a corrupt slot.

### Step 12 · The checker and the game that plays itself

- **Commands:**
  ```sh
  python3 atum/tools/story/check.py game/data/manifest.json --strict
  GODOT=/path/to/godot python3 atum/tools/play/lint.py .
  GODOT=/path/to/godot python3 atum/tools/play/check.py tests/checks.json
  ```
- **Files:** `tests/story.gd` wires `addons/anka_world/lab/walker.gd` across `straight`, `ways`, `hours`, `lose`, `save_restore`, and `branches`, plus live input, language, glyph and touch-fit checks. See [lab/README.md](addons/anka_world/lab/README.md).
- **How to see it worked:** zero errors, zero warnings, `skip_count == 0`, and **every new check seen failing on a fault put in by hand** ([AGENTS.md](AGENTS.md)).
- **What usually goes wrong:** forgetting to test a closed-hours attempt, leaving a `skip` uncounted in `walker.gd`, or ignoring `ERROR:` lines when Godot still exits `0` (`tools/play/check.py` catches them).

### Step 13 · Pictures at every size

- **Decide:** desktop (`1280x720`), lying phone (`844x390` points at 2× density = `1688x780` pixels with `--touch --scale 2` and pixel `--notch`), and standing phone (`390x844` points at 2× density = `780x1688` pixels with `--touch --scale 2` and pixel `--notch`), plus any second language (`--lang`). Pass Godot's `--resolution WxH` (not just `--draw-screen`, which only sizes Xvfb).
- **Commands (Linux without a screen uses `tools/play/draw.py`; macOS calls Godot directly):**
  ```sh
  GODOT=/path/to/godot python3 atum/tools/play/draw.py --path game --resolution 1280x720 -- --capture /tmp/shots/desktop
  GODOT=/path/to/godot python3 atum/tools/play/draw.py --path game --resolution 1688x780 -- --capture /tmp/shots/phone-land --touch --scale 2 --notch 88,0,88,42
  GODOT=/path/to/godot python3 atum/tools/play/draw.py --path game --resolution 780x1688 -- --capture /tmp/shots/phone-port --touch --scale 2 --notch 0,94,0,68 --lang fr
  ```
- **How to see it worked:** open and inspect every PNG yourself! Check that no panel clips or overlaps, subtitles sit above cinema bars and touch buttons, speakers stay in frame on a standing phone, and every accent/diacritic renders cleanly. Use `tools/play/verify_views.py` and `tools/play/compare_views.py` for regression sets.
- **What usually goes wrong:** passing `--draw-screen` without Godot's `--resolution` (which still renders at `1280x720`), only checking `1280x720` at scale 1 (hides Retina/phone scaling bugs), forgetting `--scale` when simulating a high-DPI phone on Linux, or skipping visual inspection of the rendered pictures.

### Step 14 · Export to desktop, browser and phone, and what to measure

- **Trim unused engine modules first:**
  ```sh
  python3 engine.py modules --apply macOS
  python3 engine.py modules --apply Web
  ```
- **Pack GPU textures before export** (when using scans, plants, crowds or vehicles):
  ```sh
  python3 atum/tools/play/packed.py game || "$GODOT" --headless --path game --script atum/tools/play/pack.gd
  ```
- **Desktop (macOS):**
  ```sh
  GODOT=/path/to/godot python3 atum/tools/play/package_mac.py game build/app --version 0.1.0
  ```
  Checks left-out files against `export_presets.cfg` and writes `NOTICES.txt` with all credits and licences.
- **Browser & phone (Compatibility / WebGL 2, no threads):**
  1. Export a Web preset using `atum/tools/play/web/shell.html` (add `window.atumWeb = { phone: true }` in `Head Include` for phones; on a disposable copy run `atum/tools/play/thin.gd` to shrink meshes if needed).
  2. Check left-out files and credits: `python3 atum/tools/play/package_mac.py game --check Web --notices build/web/NOTICES.txt`.
  3. Pack, publish and serve locally ([tools/play/README.md](tools/play/README.md#a-game-in-the-browser)):
     ```sh
     node atum/tools/play/web/pack.mjs build/web --mobile --lean
     node atum/tools/play/web/publish.mjs build/web build/site --days 30 --lean --shared
     node atum/tools/play/web/serve.mjs build/site --port 8020
     ```
- **What to measure** (always on target hardware, alternating before/after turns; never trust software Vulkan frame times):
  - Frame-time tails (`mean`, `median`, `p95`, `worst`): `addons/anka_world/lab/pace.gd` and `tools/play/numbers.gd` (or `tools/play/cpu.gd` on Linux headless).
  - Draw calls, triangles and GPU memory: `addons/anka_world/lab/memory.gd` and `tools/play/cost.gd`.
  - Specular/foliage flicker: `addons/anka_world/lab/flashes.gd`.
  - Audio seams/clicks in recordings: `tools/play/clicks.py`.
  - Surface bareness in a real town: `tools/play/bar.py`.
  - Adaptive phone quality: opt in to `addons/anka_world/display/ladder.gd` (`enabled = true`).

---

## 2. What to use, and what is proven

| I want ... | Use | Switched on by | Example that runs | Not proven yet |
| --- | --- | --- | --- | --- |
| A data-driven story game shell | [story/story_game.gd](addons/anka_world/story/story_game.gd), [cast.gd](addons/anka_world/story/cast.gd), [screens.gd](addons/anka_world/story/screens.gd), [saves.gd](addons/anka_world/story/saves.gd) | `starter/new.py my-game --story` or `extends ".../story_game.gd"` | [starter/story/](starter/story/README.md), [starter/examples/salt_watch/](starter/examples/salt_watch/README.md), [tests/anka_story_host.gd](tests/anka_story_host.gd) | Real phone in hand, physical notch and real gamepad hardware |
| Missions, hours, lost branches, beats, queue | [journey/line.gd](addons/anka_world/journey/line.gd), [step_host.gd](addons/anka_world/journey/step_host.gd), [trip.gd](addons/anka_world/journey/trip.gd), [rest.gd](addons/anka_world/journey/rest.gd) | `Line.new(missions)` + `StepHost.new(line, ...)` (default in `story_game.gd`) | [tests/anka_campaign.gd](tests/anka_campaign.gd), [tests/anka_line.gd](tests/anka_line.gd) | Existing studio games have not switched off their local copies yet |
| Staged talks & cutscenes | [staging/cinema.gd](addons/anka_world/staging/cinema.gd), [talk.gd](addons/anka_world/staging/talk.gd), [light.gd](addons/anka_world/staging/light.gd) | `Cinema.talk()` + `cinema.play()` (default in `story/cast.gd`) | [tests/anka_scenes.gd](tests/anka_scenes.gd), [tests/anka_staging.gd](tests/anka_staging.gd) | Multi-camera authored cutscenes stay custom; existing games not switched |
| Choices, cards, papers, menu, settings, journal | [interface/choice.gd](addons/anka_world/interface/choice.gd), [story_card.gd](addons/anka_world/interface/story_card.gd), [paper.gd](addons/anka_world/interface/paper.gd), [leaf.gd](addons/anka_world/interface/leaf.gd), [menu.gd](addons/anka_world/interface/menu.gd), [journal.gd](addons/anka_world/interface/journal.gd), [presenting.gd](addons/anka_world/interface/presenting.gd) | Wired in `story/screens.gd` (or add nodes to a `CanvasLayer`) | [tests/anka_screens.gd](tests/anka_screens.gd), [tests/anka_journal.gd](tests/anka_journal.gd) | No real phone, gamepad, TV or screen reader; RTL unchecked; studio games not switched |
| Touch controls, gamepad & key rebinding | [interface/keys.gd](addons/anka_world/interface/keys.gd), [touch.gd](addons/anka_world/interface/touch.gd), [touch_arrange.gd](addons/anka_world/interface/touch_arrange.gd), [settings_screen.gd](addons/anka_world/interface/settings_screen.gd) | `Keys.new(rows)` + `Touch.new()` (default in `story_game.gd`) | [tests/anka_keys.gd](tests/anka_keys.gd), [tests/anka_touch.gd](tests/anka_touch.gd) | No real phone, thumb or physical gamepad tested (synthetic events only) |
| Walking, uneven meshes, vaults & footpath | [walking/walker.gd](addons/anka_world/walking/walker.gd), [ground.gd](addons/anka_world/walking/ground.gd), [surface.gd](addons/anka_world/walking/surface.gd), [vault.gd](addons/anka_world/walking/vault.gd), [footpath.gd](addons/anka_world/walking/footpath.gd) | `walker.setup(ground)` (default); `ground.add_node()` for meshes | [tests/anka_walking.gd](tests/anka_walking.gd), [tests/anka_footing.gd](tests/anka_footing.gd) | `surface.gd` not switched into older games yet |
| Climbing ledges, ladders, pipes & ropes | [walking/climb.gd](addons/anka_world/walking/climb.gd), [rope.gd](addons/anka_world/walking/rope.gd), [story/mechanics/climb.gd](addons/anka_world/story/mechanics/climb.gd) | `"mechanics": {"climb": true}` + `place.json` `"climbs": [...]` | [tests/anka_climbing.gd](tests/anka_climbing.gd), [tests/anka_story_mechanics.gd](tests/anka_story_mechanics.gd), [starter/examples/salt_watch/](starter/examples/salt_watch/README.md) | Mid-air rope-to-rope transfers, round-corner shimmy; live game switch open |
| Rigged people, stand-ins, moods & gestures | [people/controller.gd](addons/anka_world/people/controller.gd), [standin.gd](addons/anka_world/people/standin.gd), [face.gd](addons/anka_world/people/face.gd), [gestures.gd](addons/anka_world/people/gestures.gd), [gestures/pair.gd](addons/anka_world/gestures/pair.gd) | `people.json` `"library"` or `StandIn` (default in `story/cast.gd`) | [tests/anka_standin.gd](tests/anka_standin.gd), [tests/anka_person_walk.gd](tests/anka_person_walk.gd), [tests/anka_gestures_two.gd](tests/anka_gestures_two.gd) | Studio games not switched off old controllers yet; no phone timing |
| Buildings with rooms, stairs, doors & baked light | [interior/rooms.gd](addons/anka_world/interior/rooms.gd), [interior/furnished.gd](addons/anka_world/interior/furnished.gd), [roomlight/lit.gdshader](addons/anka_world/roomlight/lit.gdshader) | `place.json` `"buildings": [...]` (lazy in `story_game.gd`) or `interior/rooms.gd` standalone | [tests/anka_rooms.gd](tests/anka_rooms.gd) | Wanderlust venues not yet switched off their local scripts; live lighting compared on one hotel only |
| Driving, traffic, pull-outs, wayside stops & corridors | [streets/ride.gd](addons/anka_world/streets/ride.gd), [streets/driver.gd](addons/anka_world/streets/driver.gd), [streets/parking.gd](addons/anka_world/streets/parking.gd), [streets/wayside.gd](addons/anka_world/streets/wayside.gd), [onward/corridor.gd](addons/anka_world/onward/corridor.gd), [vehicles/car.gd](addons/anka_world/vehicles/car.gd), [vehicles/manoeuvre.gd](addons/anka_world/vehicles/manoeuvre.gd), [story/mechanics/drive.gd](addons/anka_world/story/mechanics/drive.gd) | `"mechanics": {"drive": true}` + `place.json` `"vehicles": [...]`; `wayside.gd` + `corridor.gd` from road/connection JSON | [tests/anka_ride.gd](tests/anka_ride.gd), [tests/anka_pullout.gd](tests/anka_pullout.gd), [tests/anka_wayside.gd](tests/anka_wayside.gd), [tests/anka_corridor.gd](tests/anka_corridor.gd), [tests/anka_manoeuvre.gd](tests/anka_manoeuvre.gd), [tests/anka_story_mechanics.gd](tests/anka_story_mechanics.gd) | `manoeuvre.gd` not watched in a real street yet; traffic/wrecks/passengers still need a real `streets/town.gd`; live Wanderlust switch open |
| Two-wheel scooters & motorcycles | [people/astride.gd](addons/anka_world/people/astride.gd), [people/seat.gd](addons/anka_world/people/seat.gd), [vehicles/car.gd](addons/anka_world/vehicles/car.gd), [story/mechanics/drive.gd](addons/anka_world/story/mechanics/drive.gd) | `"mechanics": {"drive": true}` + `place.json` `"vehicles"` (`"kind": "scooter"`) | [tests/anka_two_wheels.gd](tests/anka_two_wheels.gd), [tests/anka_story_mechanics.gd](tests/anka_story_mechanics.gd) | Procedural helmet is a stand-in; no live playtest, pillion passengers from data, or scooter traffic audio |
| Horses, riding, harness, reins & carts | [horses/mount.gd](addons/anka_world/horses/mount.gd), [rider.gd](addons/anka_world/horses/rider.gd), [reins.gd](addons/anka_world/horses/reins.gd), [cart.gd](addons/anka_world/horses/cart.gd), [troop.gd](addons/anka_world/horses/troop.gd), [story/mechanics/horse.gd](addons/anka_world/story/mechanics/horse.gd) | `"mechanics": {"horse": true}` + `place.json` `"horses": [...]` | [tests/anka_horses.gd](tests/anka_horses.gd), [tests/anka_story_mechanics.gd](tests/anka_story_mechanics.gd) | Hitched carts and troops stay code-wired; driving reins cost ~0.5–1.0 ms/cart on CPU; live game switch open |
| Close-quarters fights, props, grab & disarm | [fighting/host.gd](addons/anka_world/fighting/host.gd), [grab.gd](addons/anka_world/fighting/grab.gd), [props.gd](addons/anka_world/fighting/props.gd), [lesson.gd](addons/anka_world/fighting/lesson.gd), [story/mechanics/fight.gd](addons/anka_world/story/mechanics/fight.gd) | `"mechanics": {"fight": true}` + `place.json` `"fights"` / `kind: "fight"` | [tests/anka_fights.gd](tests/anka_fights.gd), [tests/anka_story_mechanics.gd](tests/anka_story_mechanics.gd) | Nobody has played it live; weight, timing and camera judged from stills only; custom prop meshes stay code-registered |
| Guns, blades, thrown weapons & bows | [weapons/flight.gd](addons/anka_world/weapons/flight.gd), [action.gd](addons/anka_world/weapons/action.gd), [blade.gd](addons/anka_world/weapons/blade.gd), [thrown.gd](addons/anka_world/weapons/thrown.gd), [bow.gd](addons/anka_world/weapons/bow.gd) | Load `weapons/sheets/*.json` + `engine.py add ... assets/hands` | [tests/anka_weapons.gd](tests/anka_weapons.gd), [tests/anka_bow.gd](tests/anka_bow.gd) | Left-handed archers not built; weapon sound levels and hand poses estimated; live screen feel open |
| Stealth, guards, disguise & pursuit | [stealth/pursuit.gd](addons/anka_world/stealth/pursuit.gd), [hunt.gd](addons/anka_world/stealth/hunt.gd), [guard.gd](addons/anka_world/stealth/guard.gd), [senses.gd](addons/anka_world/stealth/senses.gd), [story/mechanics/stealth.gd](addons/anka_world/story/mechanics/stealth.gd) | `"mechanics": {"stealth": true}` + `place.json` `"stealth": {...}` | [tests/anka_guards.gd](tests/anka_guards.gd), [tests/anka_story_mechanics.gd](tests/anka_story_mechanics.gd) | Guard vehicles, thrown lures, oddities/bodies and outfit mesh swaps stay game-wired; live switch open |
| Place packages & one-call mounted world | [place/mounted.gd](addons/anka_world/place/mounted.gd), [place/corridor.gd](addons/anka_world/place/corridor.gd), [place.gd](addons/anka_world/place.gd), [tools/play/place.py](tools/play/README.md#places-as-packages-placepackagejson-and-placepy) | `"place": "<id>"` in `place.json` or `Mounted.stand()` + `Mounted.step()` | [tests/mounted_place.py](tests/mounted_place.py), [tests/place.py](tests/place.py) | Story-specific venues/interiors and bespoke game landmarks stay in games |
| Relationships, rumours & hourly schedules | [regard/regard.gd](addons/anka_world/regard/regard.gd), [regard/schedule.gd](addons/anka_world/regard/schedule.gd) | `regard.json` + `schedules.json` (default in `story_game.gd`) | [tests/anka_regard.gd](tests/anka_regard.gd) | Existing studio games have not switched off their local copies yet |
| Multi-mode camera & night face light | [camera/view.gd](addons/anka_world/camera/view.gd), [sight.gd](addons/anka_world/camera/sight.gd), [face_light.gd](addons/anka_world/camera/face_light.gd) | `view.set_mode(...)` (default); `face_light.use_street()` opt-in | [tests/anka_camera.gd](tests/anka_camera.gd), [tests/anka_evening_light.gd](tests/anka_evening_light.gd) | `view.gd` not watched in live motion by a human player yet; studio games not switched |
| Sky, evening light, weather & far country | [lighting/light_rig.gd](addons/anka_world/lighting/light_rig.gd), [weather/wet.gd](addons/anka_world/weather/wet.gd), [sea_mist.gd](addons/anka_world/weather/sea_mist.gd), [landscape/far_country.gd](addons/anka_world/landscape/far_country.gd) | `rig.setup({...})` (default); `grade`, `sea_mist`, `far_country` opt-in | [tests/anka_evening_light.gd](tests/anka_evening_light.gd), [tests/anka_far_country.gd](tests/anka_far_country.gd), [tests/anka_sea_mist.gd](tests/anka_sea_mist.gd) | Real-browser WebGL 2 checks and live studio game switches open; `far_country` setup needs a loading screen (0.3–0.5 s) |
| Sound banks, room muffling & venue sound | [audio/bank.gd](addons/anka_world/audio/bank.gd), [voices.gd](addons/anka_world/audio/voices.gd), [bed.gd](addons/anka_world/audio/bed.gd), [acoustics.gd](addons/anka_world/audio/acoustics.gd), [place_sound.gd](addons/anka_world/audio/place_sound.gd) | `place.json` `"sound_bank"`, `"acoustics": true` & `"buildings"` `"rooms"`/`"heard"` | [tests/anka_audio.gd](tests/anka_audio.gd), [tests/anka_acoustics.gd](tests/anka_acoustics.gd), [tests/anka_room_sound.gd](tests/anka_room_sound.gd) | Nobody has listened to `acoustics.gd` yet (only offline levels/spectra verified) |
| Numbered save migrations & legacy import | [interface/keep.gd](addons/anka_world/interface/keep.gd), [story/saves.gd](addons/anka_world/story/saves.gd) | `register_save_steps()` / `register_save_step()` in `StoryGame`, or `keep.add_step()` + `import_legacy()` | [tests/anka_save_migrations.gd](tests/anka_save_migrations.gd) | Live Wanderlust v1 save file migration checked on synthetic v0/v1 payloads, not real player saves yet |
| Mounted read-only place packages | [tools/play/place.py](tools/play/place.py), [addons/anka_world/place.gd](addons/anka_world/place.gd), [tools/play/store.py](tools/play/store.py) | `place.py take ...` + `Place.load_data()` | [tests/place.py](tests/place.py) | Tested on Linux and software rendering only; full GPU quality and real Mac/Web `.pck` export open |
| Browser & phone web export + quality ladder | [tools/play/web/pack.mjs](tools/play/web/pack.mjs), [publish.mjs](tools/play/web/publish.mjs), [shell.html](tools/play/web/shell.html), [display/ladder.gd](addons/anka_world/display/ladder.gd) | `web/pack.mjs --mobile` + `window.atumWeb = { phone: true }` | `tests/web_phone.mjs`, [tests/anka_phone_display.gd](tests/anka_phone_display.gd) | Phone WebGL speedups (`glCache`, `parallelShaders`, `horizonStep`) measured only in slowed Chrome, never on a real iPhone |
| Static story check & automated playthrough | [tools/story/check.py](tools/story/check.py), [addons/anka_world/lab/walker.gd](addons/anka_world/lab/walker.gd) | `check.py manifest.json --strict` and `Walker.new({...}).run_all()` | [tests/story_check.py](tests/story_check.py), [tests/anka_walker.gd](tests/anka_walker.gd) | Proves reachability, hours, spoilers and save idempotence, not fun, pacing or visual craft |

---

## 3. What belongs in the game and what in the foundation

1. **Game keeps:** storyline, dialogue text, missions, choices, cast bios, journal text, era/culture rules, credits, and tuning numbers (all as data).
2. **Game keeps:** its own place data (or pinned `places.lock.json` + small overlays), bespoke art/audio, and thin glue in `game/main.gd`.
3. **Foundation keeps:** every reusable mechanic, camera, screen, shader, walker, vehicle, fight, guard, save layer, checker and build tool.
4. **Never copy** a module out of `addons/anka_world/` into the game to edit it; add a setting or extend the module here ([AGENTS.md](AGENTS.md)).
5. **No place or game names** in `addons/anka_world/`, no autoloads, no editor plugins; metres, seconds, radians, Y up, forward `-Z`.
6. **How something goes back:** prove it in the game first, extract the general part into `addons/anka_world/` or `tools/` with zero game names, add tests on **two unlike invented settings** (plus hand-injected faults seen failing), measure cost before/after, update the module `README.md` and `CHANGELOG.md`, merge into `atum-world` first, then pin the new commit in the game with `python3 engine.py update` and delete the local copy.
7. **Every finished batch** ends with a change-log line stating what went into Atum World, or why it stayed in the game and which second use would move it.

---

## 4. Not here yet

Good ideas from earlier drafts and [docs/BACKLOG.md](docs/BACKLOG.md) that are **not built** yet — do not assume they exist:

- **Parallel mini-series / "Playable Show" pipeline:** no `film.gd` / `reel.py` filming runner, no Screening Room generator, and no Episode Jump-In URL bridge in `atum-world`.
- **Shared minigames and trading/buying:** no reusable minigame framework and no shop/buying-from-a-person mechanic yet.
- **Browser save portability & phone memory test:** no save export/import for browser players and no automated test catching phone out-of-memory kills.
- **Signed notarized Mac release & scooter traffic audio:** `package_mac.py` builds a local app and `NOTICES.txt`, not a notarized distribution; traffic scooters are still silent.
- **Voice-over pipeline & accessibility gaps:** `story/cast.gd` has no built-in voiced `.ogg` playback or per-language `people/words.gd` reader; screen readers and right-to-left layouts are unverified.
- **Real-device proof:** touch controls, `story/screens.gd`, `display/ladder.gd`, `fighting/host.gd`, `camera/view.gd` and `audio/acoustics.gd` have not yet been held in a real hand or judged on target phone/gamepad hardware.
