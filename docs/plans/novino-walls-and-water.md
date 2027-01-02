# Moving Novino's walls, shop windows, wet streets and water into Atum World

Backlog rows 20a and 19. Everything Novino got by patching engine shader text at run time (`game/place/shops.gd`, `walls.gd`, `mirror.gd`, `skyline.gd`, `water.gdshader`, `shore.gdshader`, `spill.gdshader`, and the wet-street film/streak lines of `turf.gd`) is now a setting of `fronts/`, `paving/`, `lagoon/` and `environment/`, off by default.

When every new setting is left off, the shaders load without the new `#define`s and compile to the same programs as before. Every search string that Novino's current runtime patchers look for stays character-for-character until Novino switches, verified by `tests/anka_walls_and_water.gd`.

## What Novino deletes and what it sets instead

| Novino file or block | Action on switch | Atum World setting or call instead |
| --- | --- | --- |
| `game/place/shops.gd` (lit daytime shops, clear shop glass, ceiling tubes, reflective floor tiles, softer opposite-street windows, sharper goods mip bias) | Delete file | `fronts.shops = true` before `setup()`, then `fronts.trading(trading(), SHOP_LAMP * outside.y * rig.day)` in `lit()` |
| `game/place/shops.gd` (`CHANGES[1..2]`: large-scale bleached/damp wall fields, painted-over mended render) | Delete (same file) | `fronts.weathered_paint = true` before `setup()` |
| `game/place/shops.gd` (`DULL`: ignore specular from `light_specular == 0` bounce lights) | Delete (same file) | `fronts.dull_glass = true` before `setup()` |
| `game/place/walls.gd` (stretch frustum/backface culling, shadow-only MultiMeshes, `_flat` fallback shell for mirrors/probes) | Delete subclass | `fronts.sparing = true`, `fronts.watched = main.camera` before `setup()` (`fronts.sparing` can still be toggled at run time to compare cost) |
| `game/place/walls.gd` (`BACK` pane grazing AO clamp) | Delete (same file) | `fronts.occlude_panes = true` before `setup()` |
| `game/place/walls.gd` (`_rooms()` plain upper walls for books/clothes) | Delete (same file) | `fronts.upper_walls = {"books": "plain", "clothes": "plain"}` before `goods()` |
| `game/place/walls.gd` (`named()`) | Delete (same file) | `fronts.named()` |
| `game/place/shopfronts.gd` (`row_of`, `shops`, `place` reaching into `_records`/`_styles`) | Keep place prop layout; drop private `_records` access | `Fronts.sign_row(seed, rows)`, `fronts.shop_strips()`, `fronts.strip_place(i)` |
| `game/place/spill.gdshader` | Delete file | `res://addons/anka_world/fronts/spill.gdshader` with `anka_spill_reach = 2.3`, `anka_spill_lift = 0.05`, `anka_spill_strength = 0.4` (`fronts.adopt()` + `fronts.trading()` sync `anka_front_trading`) |
| `game/place/mirror.gd` & `mirror.gdshaderinc` | Delete both files | `res://addons/anka_world/environment/mirror.gd`: `mirror.setup(camera, rig.environment, lakes.water_places())`, `mirror.street(paving.materials())`, `mirror.step(wet.amount)` |
| `game/place/mirror.gd` `wet_street()` runtime patch of `laid.gdshader` | Delete (same file) | `paving.mirror = true` before `material()`/`together()` (and `paving.mirror_turn(phase)` if using a temporal upscaler) |
| `game/place/turf.gd` wet-street continuous film, sunk pavement puddles, `street_lamps` and `car_lamps` streaks | Delete wet-street pairs from `GROUND` | `paving.wet_film = true` before `material()`/`together()`, `paving.street_lamps(skyline.over_streets, tone, 1.0)`, `paving.car_lamps(lamps, tones)` |
| `game/place/skyline.gd` | Delete file | `res://addons/anka_world/environment/skyline.gd`: `skyline.open(buildings)`, `skyline.hang(heads, lies, frame)`, `skyline.step(eye)` |
| `game/place/water.gdshader` & `ground.gd` `_faces()` / water lighting loop | Delete shader and helper | `lakes.reflections = true` before `open()`, `lakes.set_water_layer(Mirror.SELF)`, `lakes.bind_rig(rig)`, `lakes.bind_skyline(skyline)`, `lakes.light(rig, TOWN, WINDOWS, evening_wind, balance, city, city_way, dusk)` |
| `game/place/shore.gdshader` | Delete file | `lakes.detailed_shore = true` before `open()`, `lakes.bind_sand(relief, sand_low, sand_high)` |
| `game/place/walls.gd` `novino_back()` bounce-emission hook | Stays until Row 20 (`shade.gd`) moves | Anchor lines in `cell.gdshader` and `shell.gdshader` stay unchanged so `shade.gd` continues working until Row 20 |
| `game/place/furniture.gd` `pool()` anchor | Stays until Row 20 | Anchor line in `roadside/pool.gdshader` stays unchanged |

## Renderer notes (Forward+ and Compatibility)

- **Forward+**: Every setting works (`fronts`: `shops`, `weathered_paint`, `dull_glass`, `occlude_panes`, `sparing`, `upper_walls`; `paving`: `mirror`, `wet_film`; `lagoon`: `reflections`, `detailed_shore`; `environment`: `Mirror`, `Skyline`).
- **Compatibility (`gl_compatibility`)**:
  - `fronts`: `shops` works for clear glass, daytime trading/lamps, reflective tile floors, softer opposite-street windows and sharper goods lookups. Ceiling tubes inside `rooms.gdshaderinc` (`ANKA_ROOMS`) stay off in Compatibility because Compatibility caps shaders at 11 samplers and omits `rooms.gdshaderinc`. `weathered_paint`, `dull_glass`, `occlude_panes` and `sparing` all work.
  - `paving`: `mirror` (8 samplers) and `wet_film` (9 samplers with both on) stay within the 11-sampler cap and work.
  - `lagoon`: `reflections` (8 samplers) and `detailed_shore` (3 samplers) stay within the 11-sampler cap and work.
  - `environment/mirror.gd`: disables `use_hdr_2d` on the reflection `SubViewport` under `gl_compatibility` (LDR reflection buffer; bright lamps clamp at 1.0 instead of 9.0 HDR).

## Compatibility guard while Novino migrates

`tests/anka_walls_and_water.gd` runs `tests/fixtures/novino_walls_and_water.gd` `verify_anchors()` and compiles Novino's patched `cell.gdshader`, `shell.gdshader` and `laid.gdshader` on every test run. If any search string used by Novino's `shops.gd`, `walls.gd`, `mirror.gd`, `turf.gd` (paving) or `furniture.gd` (`pool.gdshader`) changes, the test fails.

## Verification and measured costs

- **Pixel comparison (`tests/anka_walls_and_water_views.gd` + `tests/walls_and_water_compare.py`, 480×270 Lavapipe)**:
  - All new settings off vs starting commit `9bef384c` (12 views: `near`, `mid`, `far`, `lake` × `day`, `dusk`, `night`): **0.000/255 (max=0)** in Forward+ and **0.000/255 (max=0)** in Compatibility.
  - Credited Novino fixture replacements vs new engine settings (15 views, adding `lake_nomirror` × `day`, `dusk`, `night`): **0.000/255 (max=0)** in Forward+ and **0.000/255 (max=0)** in Compatibility.
  - `fronts.sparing = false` vs `true` in Forward+: `0.000/255` on `mid_day` and `lake_day`, `0.564/255` on `near_day` (expected: culled off-side strips reflect as `_flat` instead of 3D balconies in the wet street mirror).
  - Second unlike place (`place_b`: 55.9° N northern brick market town with dentil cornices, hardware/books/chemist/bakery shops, granite quay, deeper choppy dark lake, low autumn sun glitter) rendered cleanly in both Forward+ and Compatibility.
- **Fault injection**: 13 visual faults (one per setting: `shops_off`, `trading_zero`, `weathered_paint_off`, `occlude_panes_off`, `upper_walls_fault`, `dull_glass_off`, `sparing_flat_broken`, `paving_mirror_off`, `paving_wet_film_off`, `mirror_off`, `skyline_empty`, `lagoon_reflections_off`, `lagoon_shore_off`) plus 3 anchor-guard faults (`shell.gdshader`, `pool.gdshader`, `laid.gdshader`) were injected by hand and caught.
- **Alternating-turn Forward+ costs** (3 turns each `off` vs `settings`, 480×270 Lavapipe software rendering — relative comparison only, shared-machine CPU noise present):
  - Compiled programs: **7** unique 3D shaders in both `off` and `settings` (`_flat` reuses `_shell.shader`); Vulkan pipeline compilations **25 surface / 22 specialization / 2 canvas** (`off`) vs **25 surface / 22 specialization / 3 canvas** (`settings`, +1 canvas for `sand_relief`).
  - `fronts.sparing = true` vs `false` (both with mirror active): `near_day` 229 -> 149 draws (-35%), 296,498 -> 202,962 prims (-32%); `mid_day` 231 -> 151 draws (-35%), 296,506 -> 120,278 prims (-59%); `lake_day` 226 -> 156 draws (-31%), 245,472 -> 83,000 prims (-66%).
  - `off` vs `settings` (mirror + `sparing`): `near_day` 117/148,310 -> 149/202,962 (61.8–89.9 ms -> 132.4–209.4 ms); `mid_day` 117/148,310 -> 151/120,278 (68.0–86.5 ms -> 93.1–173.8 ms); `far_dusk` 23/1,378 -> 46/2,686 (24.7–36.5 ms -> 56.0–79.4 ms); `lake_day` 106/112,648 -> 156/83,000 (52.2–66.5 ms -> 75.5–126.5 ms); `lake_night` 11/586 -> 22/1,562 (13.3–20.6 ms -> 18.9–27.6 ms); `lake_nomirror_day` 75/39,710 (52.1–70.1 ms).
