# Road story parts: Wanderlust migration map

This note lists, file by file, what *Wanderlust* (`places/bixby/game/`) deletes and what it writes instead once it pins the `feat/road-story-parts` commits of Atum World. All six mechanics now live in `addons/anka_world/` with zero California names, road sides, units, prices or story text.

## 1. Rooms from data (`addons/anka_world/interior/rooms.gd`)

| Wanderlust file | Action | What Wanderlust writes instead |
| --- | --- | --- |
| `game/story/shell.gd` (279 lines) | **Delete** | Mount each venue with `interior/rooms.gd` (`Rooms.new().open(spec)` + `attach_to(ground)`), or list it under `place.json` `"buildings"` in `StoryGame`. |
| `game/story/places/sm_dewey.gd` (431 lines) | **Delete** (keep thin story hook only if bespoke NPC shader remains) | Declarative building JSON (`parts`: `room.json` + `front.glb.bin`, `doors`, `rooms`, `anchors`, `reach`, `tones`, `pictures`). |
| `game/story/places/sm_bubueys.gd` (1,365 lines) | **Delete** building/floor/door/lighting/visibility boilerplate; keep café menu/guests overlay | Declarative building JSON with `Furnished` parts, `strip_finishes`, `doors`, `rooms`, `anchors`, `eye_outside`. |
| `game/story/places/sf_golden_gate.gd` (525 lines) | **Delete** building/storey/stair/baked-light/visibility boilerplate; keep desk staff greeting hook | Declarative building JSON (`front.glb.bin` + `lobby.json` + `upper.json` at `offset: [0, 4.0, 0]`, `stairs`, `floors` with `storey`, `rooms`, `tones`, `pictures`). |

## 2. Sound that knows inside from outside (`addons/anka_world/audio/acoustics.gd`, `place_sound.gd`)

| Wanderlust file | Action | What Wanderlust writes instead |
| --- | --- | --- |
| `game/story/heard.gd` (221 lines) | **Delete** | Call `place_sound.setup_venue(venue_data, frame, anchors, bank, voices, open_bank)` (or put `"heard"` directly on each building in `place.json`). |
| `game/ears.gd` (100 lines) | **Shrink to thin game sound config (~30 lines)** | Register building rooms on `voices.acoustics.add_building(building)` (automatic in `StoryGame`) and call `voices.acoustics.sync(dt, ear)`. Keep only Wanderlust's own bank paths and custom foley calls. |

## 3. Pulling out, stopping by the way & nudged cruise (`streets/parking.gd`, `streets/driver.gd`, `streets/ride.gd`, `story/mechanics/drive.gd`)

| Wanderlust file | Action | What Wanderlust writes instead |
| --- | --- | --- |
| `game/story/approach.gd` (88 lines) | **Delete** | Call `Parking.approach_before(net, own_rect, goal, dist_m)`. |
| `game/story/pilot.gd` (516 lines) | **Shrink to story task-picker (~180 lines)** | Delegate pull-in/blocked-bay/no-gap/rejoin to `ride.pull_in(..., {"progressive": true, "max_bay_distance": ...})` and `ride.rejoin()`, or use `story/mechanics/drive.gd` `kind: "stop_at"` and `pulled_over` / `cruising` conditions from JSON. |
| `game/story.gd:1661-1700` (cruise nudge + manual pedal) | **Delete** | Set `ride.driver.cruise_step = 5.0 * MPH`, `cruise_min = 10.0 * MPH`, `cruise_max = 75.0 * MPH` and call `ride.nudge_cruise(+1 / -1)`. Keep only HUD mph formatting in the game. |

## 4. Stops by the way (`addons/anka_world/streets/wayside.gd`)

| Wanderlust file | Action | What Wanderlust writes instead |
| --- | --- | --- |
| `game/journey.gd:220-310` (spatial ahead/reserve stop picking) | **Delete** | Load `services.json` and `registration.json` into `Wayside.new()` (`open_data` / `add_stops`), call `wayside.ahead(stretch_id, pos, heading, opts)` with caller-supplied `safe_range_m` and `filter`, and keep prices/wallet/energy rules in `journey.gd`. |
| `game/story/through.gd:155-172` (`_put_posts`) & `game/story.gd:3280-3409` (auto-service bay lookup) | **Replace with shared calls** | Call `wayside.build_apron(parent, stretch_id, ground, opts)` to lay paving/paint/fixture posts and register solids, and `wayside.plan_stop(stop, net, ground, traffic, kind, half, opts)` to get entry/bay/exit poses and pedestrian walk path (or derived shoulder bay where there is no apron). |
| `game/story/wayside.gd` (368 lines) | **Shrink** | Keep only Wanderlust's journey-step condition parser and map polyline wrapper; use `streets/wayside.gd` for stop selection, bay geometry and walk-to-service access. |

## 5. Seamless corridor handoff (`addons/anka_world/onward/corridor.gd`)

| Wanderlust file | Action | What Wanderlust writes instead |
| --- | --- | --- |
| `game/story/through.gd` (217 lines, `open`, `find_exit`, `goal`, `crossing`, `delay`, `cue`) | **Delete** | Load `connections.json` + `registration.json` with `Corridor.new().open(path, installed)`. Keep only Wanderlust's road-appearance/landmark callbacks (~40 lines). |
| `game/story.gd:790-995, 1760-1876` (pre-staging, crossing check, handoff speed/pose, retry cooldown) | **Replace with `corridor.step()` callbacks** | Provide `stage_scene`, `commit_scene` and `release_scene` callbacks on `Corridor`; `corridor.step(pose, speed, automatic)` pre-stages the next road/town at approach distance, cancels if the driver turns back, swaps atomically without a black frame preserving `min(speed, max_speed)` and pose, and cools down on failure. |

## 6. Old saves brought forward (`addons/anka_world/interface/keep.gd`, `story/saves.gd`)

| Wanderlust file | Action | What Wanderlust writes instead |
| --- | --- | --- |
| `game/older.gd` (149 lines) | **Shrink to pure data-mapping lambdas (~45 lines)** | Register numbered steps `keep.add_step(2, fn)` (or `saves.register_step(2, fn)`) and call `keep.import_legacy(sources)` for read-only pre-`Keep` save imports. `Keep` handles deep-copy isolation, ascending step order, validation, and leaving legacy files untouched on disk. |
