# Mounted Place · Inventory & Architecture

Goal: a game that mounts a place package under `res://places/<id>/` stands the whole place in one call through the shared engine, with zero place names, coordinates or numbers in `addons/anka_world/`:

```gdscript
var world := Mounted.new()
add_child(world)
world.stand("ocean_park_hanoi", {...what a game wants different...})
world.step(dt, eye)
```

---

## 1. Package Inventory

### 1.1 `ocean_park_hanoi` (`~/places/ocean-park-hanoi`, private branch `place/ocean-park-hanoi`)

| Package file(s) | Kind | Shared module today | Game-only script today (Novino) | Package gap |
| --- | --- | --- | --- | --- |
| `data/place.json` | Geography, air, start, datum | `place.gd`, `lighting/clock.gd`, `lighting/light_rig.gd` | `main.gd` wires `air` fields into `rig.setup()` | None |
| `data/look.json` | Sun-elevation grading, depth air fog, moon | `lighting/light_rig.gd` (`grade`, `air_fog`, `moon_energy`) | `game/place/rig.gd` (now superseded) | None |
| `built/town/*` | Road/kerb/building sections, `footing`, `buildings.json` | `streets/town.gd`, `streets/footing.gd` | None (game opens `built/town`) | None |
| `built/finish/*`, `data/finish.json`, `built/beside.bin`, `built/lawns.bin`, `built/sward.bin` | Ground scans, fronts/rooms/signs, trees, litter, sky, grounds walls, live `over` & `shows` | `finish/finish.gd`, `paving/paving.gd`, `fronts/fronts.gd`, `planting/grove.gd`, `planting/lawn.gd`, `planting/tufts.gd`, `environment/canyon.gd` | `game/place/finish.gd` applies `data/finish.json` `over`, white-balance/3-tin paint, `beside.bin`, `carved`/`homely`, `shows`, `trading`, `tufts`, `canyon`; `pits.gd` draws tree pits; `fences.gd` loads `grounds.json` walls | None (all binary maps already packed) |
| `data/surfaces.json`, `built/ground/{shores.glb.bin,lawn.bin,crossings.json,land.bin,plants.json}`, `built/scans/*` | Lakes, sloping shores, beach sand, zebra crossings, parking slabs, delta far country | `lagoon/lagoon.gd` (`reflections`, `detailed_shore`), `environment/mirror.gd`, `environment/skyline.gd`, `shore/sand_relief.gd`, `landscape/far_country.gd` | `game/place/ground.gd` wires lakes, sand (`sand.gdshader`), crossings, parking concrete floors, mirror, skyline, far country | `surfaces.json` has `villages.tones` (sRGB) and `water`/`evening`/`zebra`/`paint`; already complete |
| `data/furniture.json`, `data/lamps.json`, `built/ground/{set.json,signs.bin}`, `built/furniture_solids.json` | Lamps, signs, shelters, benches, courts, huts, cables, rails, roofs, halos, pools | `roadside/kit.gd`, `roadside/lamps.gd`, `roadside/courts.gd`, `roadside/spread.gd`, `streets/furniture.gd` | `game/place/furniture.gd` reads `set.json` + `furniture.json` + `lamps.json`, adds `kerb_high`, `mesh_fence`, `roofs`, `rails`, `courts`, `cables`, `ware.gdshader` weathering | None (all data already present) |
| `data/shopfronts.json` | Trade-matched shop pavement seating/wares | `roadside/trade.gd`, `fronts/fronts.gd` (`sign_row`, `shop_strips`, `strip_place`) | `game/place/shopfronts.gd` + `wares.gd` (`board`, `rail`, `flowers`, `boxes`, `tyres`) | No `shopfronts.bin` in package; `Mounted` / `finish/shopfronts.gd` supports both precomputed `shopfronts.bin` and live clearance check against `footing` |
| `data/landmarks.json`, `data/porches.json`, `built/finish/points.json` | Fins, canopies, colonnades, towers, arches, fountain, spire, vault, screens, letters, porch lights | `props/shapes.gd`, `fronts/boards.gd` | `game/place/landmarks.gd`, `porch.gd`, `colonnade.gd` (floor & bay lamps; `gym()` is Novino story-only) | `landmarks.json` relies on `id.begins_with("vinuni")` for plaster joints and `colonnade.gd` hardcodes `ID == "vinuni colonnade"` for stone floor + bay lamps. Add generic `plaster: true` and `floor: {...}` fields in package `data/landmarks.json` (sourced from the same measured records) |
| `data/{views,stops,bays}.json`, `built/paths.json` | Fixed cameras, transit stops, parking bays, walking paths | `place.gd` | Read directly by game scripts | None |
| Novino-only (stays out of package & engine) | `pier.gd` (story round pier), `colonnade.gd` `gym()` (M9), `named.gd` (`story_places.json` story overrides), `lobby.gd`, `arena.gd`, `street.gd` (street fight), `vista.gd` (menu backdrop), `life.gd` / `driving.gd` (traffic/vehicles) | — | Stays in Novino | Intentionally excluded |

### 1.2 California packages (`~/places/california-*`, private branches `place/california-*`)

| Package | Data files in package | Shared module today | Game-only script today (Wanderlust) | Package gap |
| --- | --- | --- | --- | --- |
| `california_santa_monica` | `data/sm/` (town), `data/sm_streets/` (`ways.json`, `homes.json`, `bank.json`, `cracks.png`), `data/sm_{street,houses}{,_olympic,_shore}`, `data/sm_homes{,_2..7}`, `data/sm_plants/`, `data/sm_bluff/`, `data/sm_sea/`, `data/sm_dewey/`, `data/sm_bubueys/`, `data/venues/*.json`, `shaders/` | `streets/town.gd`, `streets/sheet.gd`, `streets/bank.gd`, `streets/signals.gd`, `fronts/fronts.gd`, `architecture/homes.gd`, `kerbside/street.gd`, `planting/{thicket,hedges,turf,growth}.gd`, `water/sea.gd` | `sm_streets.gd` (parcel streamer for ways/homes/plants/signals/sheet/turf) & `sm_coast.gd` (Santa Monica Bay + hills) | **Missing root `data/place.json`** declaring latitude, start pose, town folder (`data/sm`), and corridor layout (`streets`, `plants`, `scans`, `bluff`, `sea`, `stucco`, `tints`). Add `data/place.json` (sourced from `data/sm/town.json` & `sm_streets.gd`) to `place/california-santa-monica` |
| `california_big_sur` | `data/place.json`, `data/road.json`, `data/views.json`, `data/services.json`, `data/far.{bin,json,webp}`, `data/stretches/{bixby,little_sur,point_sur,...}`, `assets/plants/big_sur/`, `assets/scans/` | `onward/road.gd`, `environment/scanned.gd`, `planting/thicket.gd`, `water/sea.gd`, `streets/roadside.gd` | `game/story.gd` builds `road.look` from `data/place.json` (`ground`, `plants`, `roadside`, `hills`, `sea`) and calls `road.open()` + `road.start()` | None — `data/place.json` already uses package-relative paths (`assets/plants/big_sur`, `data/far`) |
| `california_san_francisco` | `data/sf_fort/` (`place.json`, `road.json`, `fort_point/`, `bridge/`, `fort/`, `shore/`), `data/sf_bush/` (town + row fronts + kerbside), `data/sf_golden_gate/`, `data/venues/sf_golden_gate.json` | `onward/road.gd`, `streets/town.gd`, `streets/suspension.gd`, `stones/stones.gd`, `architecture/painted.gd` | `sf_fort_point.gd`, `sf_bush_looks.gd`, `sf_golden_gate.gd` | Optional root `data/place.json` pointing to `sf_fort` / `sf_bush` (or caller passes `{"subplace": "sf_fort"}` / `{"layout": ...}`) |
| `california_coast_approaches` | `data/through/{south,central,north,city}`, `data/through/{appearance,connections,registration}.json`, `data/malibu_{landing,parking,road}`, `data/pacific_light.json`, `assets/{plants/southern_coast,skies}` | `onward/profile_road.gd`, `weather/sea_mist.gd`, `landscape/worn.gd` | `through.gd`, `malibu_landing.gd`, `pier_parking.gd`, `pacific_light.gd` | Profile-road corridor + venues; `Mounted` can stand `profile_road` legs when declared in `place.json` |

---

## 2. Shared Engine Modules Added or Extended

All additions respect `addons/anka_world/README.md` layers (`tests/circles.py`) and keep every existing default unchanged:

1. **`addons/anka_world/lighting/porch.gd` (Basics):** General canopy/downlight, round-roof, tall-window, street-facing and underwater architectural night lights (moved from Novino `porch.gd`).
2. **`addons/anka_world/roadside/ware.gdshader` (Things):** Opt-in `worn` (0.0 default) weathering/scuffs/rain-streaks and `joints` (`vec2(0.0)` default) plaster field joints (0 extra samplers).
3. **`addons/anka_world/roadside/kit.gd` & `roadside/trade.gd` (Things):** Add `Kit.kerb_high(style)` and 5 shop-pavement wares (`Trade.board`, `rail`, `flowers`, `boxes`, `tyres`, moved from Novino `wares.gd`).
4. **`addons/anka_world/roadside/pits.gd` (Things):** Procedural stone-bordered tree pits around street trees on paving (moved from Novino `pits.gd`).
5. **`addons/anka_world/shore/beach.gdshader` (Things):** Level beach sand with `sand_relief.gd` footprints/ripples blended cleanly into lawn edges (moved from `sand.gdshader`, <= 11 samplers).
6. **`addons/anka_world/architecture/landmarks.gd` (Things):** Data-driven procedural landmarks (`bars`, `canopy`, `colonnade` + optional stone floor & bay lamps, `court`, `fountain`, `gate`, `letters`, `parasol`, `pillars`, `points`, `screen`, `spire`, `tower`, `vault`, `window`, `facing`, `sign`, `awning`, `basin`), adding solids to `footing` and night lights to `lighting/porch.gd`. Zero place names.
7. **`addons/anka_world/streets/furniture.gd` & `streets/fences.gd` (Systems):** Extend `StreetFurniture` with `open_set()` for `set.json` + `furniture.json` + optional `lamps.json` (courts, roofs, rails, mesh fences, halos, pool culling, dark-stop exposure); add `streets/fences.gd` for `grounds.json` walls in `footing` and camera sight.
8. **`addons/anka_world/finish/finish.gd` & `finish/shopfronts.gd` (Systems):** Add opt-in `apply_over()` (live ground/walls/paint/signs/night overlay), `apply_show()` (seasonal palette override), `dress_rich()` (enables rows 19–20a settings on `fronts`/`paving`/`grove`/`lawn`), and `finish/shopfronts.gd` (trade-matched shop pavement dressing with invented-signs switch).
9. **`addons/anka_world/place/` (Systems — new module):**
   - `place/mounted.gd`: One-call host (`stand(id, options)`, `step(dt, eye)`, `fill(eye)`, `light()`, `progress()`, `teardown()`, `ground()`, `hulls()`, `places()`, `part(name)`). Supports town+finish+lagoon+furniture+landmarks+far_country packages, parcelled street-corridor packages (`place/corridor.gd`), and onward-road packages (`onward/road.gd`), side-by-side multi-place mounting, part switching/replacement, and clean teardown.
   - `place/corridor.gd`: Generic parcelled street-corridor streamer (from `sm_streets.gd` + `sm_coast.gd` patterns, driven purely by `place.json` `"corridor"` data).
   - `place/README.md`: Module documentation.

---

## 3. Small Slices Order

1. Inventory doc (`docs/plans/mounted-place.md`) — this file.
2. Core `addons/anka_world/place/mounted.gd` standing `town` + `finish` + `rig`/`clock` + `ground`/`plants`, plus `addons/anka_world/README.md` Systems entry and initial test.
3. Water & shore (`lagoon/`, `mirror`, `skyline`, `shore/beach.gdshader` + `sand_relief`), `canyon`, `lawn`/`tufts`, `roadside/pits.gd`, crossings & parking concrete floors, `look.json` grading.
4. Street furniture, lamps & halos (`streets/furniture.gd` `open_set`, `kit.gd`, `ware.gdshader`), `streets/fences.gd`, `roadside/trade.gd`, `finish/shopfronts.gd` (with invented-signs switch).
5. `lighting/porch.gd`, `architecture/landmarks.gd`, `landscape/far_country.gd`, plus minimal metadata update in `~/places/ocean-park-hanoi` (`plaster` & colonnade `floor` flags).
6. California support (`place/corridor.gd` + `onward/road.gd` builder), plus `data/place.json` in `~/places/california-santa-monica`.
7. `starter/place` and `starter/story` integration, full invented-place test suite (with hand-injected faults) in `tests/run.sh`, `PLAYBOOK.md`, `GAME_PLAYBOOK.md`, `place/README.md`.
8. Ocean Park test game, `pack.gd`, 8+ fixed views (day/evening/night, both quality tiers, Novino comparison), visual inspection & repairs, `pictures/mounted-place` orphan branch, 4-turn cost measurements, full lint & verification suite.
