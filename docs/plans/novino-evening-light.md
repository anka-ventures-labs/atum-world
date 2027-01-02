# Moving Novino's evening light, narrow-street shade, halos, beams, spray, lawns, far crowns, living guests and night face lights into Atum World

Backlog rows 20 and 18a (plus Novino `feat/living-town-7` commit `445a1a4`: living shop guests, calm exterior light strips, volumetric far tree crowns and night no-neon foliage). Everything *Novino* built in `game/place/rig.gd`, `air.gdshaderinc`, `sky.gdshader`, `shade.gd`, `canyon.gdshader`, `halo.gdshader`, `beams.gd`, `beams.gdshader`, `spray.gd`, `spray.gdshader`, `furniture.gd` (`pool()`, halos, `opened()`), `turf.gd` (lawns, verges, sward, foliage, night tuning, `ROUND` far crowns), `tufts.gd`, `tufts.gdshader`, `sward.gdshaderinc`, `thin.gdshaderinc`, `rows.gdshaderinc`, `faces.gd`, `shops.gd` (animated guests & calm wall light strips) and `fin.gdshader` is now opt-in settings and modules of `lighting/`, `environment/`, `roadside/`, `weather/`, `planting/`, `paving/`, `camera/`, `fronts/` and `vegetation/`.

When every new setting is left off, all shaders compile unchanged to the same programs as before, proven pixel-for-pixel (`0.000/255`, `max=0`) against the starting commit `aed41fec` in both Forward+ and Compatibility. Every runtime patch anchor searched by released *Novino* stays character-for-character intact and is guarded by `tests/anka_walls_and_water.gd` and `tests/anka_evening_light.gd`.

## What Novino deletes and what it sets instead

| Novino file or block | Action on switch | Atum World setting or call instead |
| --- | --- | --- |
| `game/place/rig.gd` (sun-elevation grading table, auto white-balance `balance`, AgX white/contrast, 256×1 colour LUT, depth fog `air_fog`, `moon` directional light, `opens`, `closed_white`, `city_glow`/`dusk_glow`) | Delete subclass | `lighting/light_rig.gd`: pass `"grade"`, `"air_fog"`, `"moon_energy"`, `"city_way"` in `rig.setup(profile)`, set `rig.opens = lamps.exposure_open(...)` and `rig.closed_white` as needed (`lagoon.light(rig, ...)` auto-reads `rig.balance`/`city_glow`/`city_way`/`dusk_glow`) |
| `game/place/air.gdshaderinc` & `game/place/sky.gdshader` | Delete both files | Built into `lighting/sky.gdshaderinc` (`anka_sky_air()`) and `lighting/sky.gdshader` (`anka_city_glow`, `anka_city_way`, `anka_dusk_glow`, `anka_dusk_sun`), updated automatically by `LightRig.update_sky()` |
| `game/place/shade.gd` & `game/place/canyon.gdshader` (runtime patching of `field.gdshaderinc`, `cell.gdshader`, `shell.gdshader`, `laid.gdshader`) | Delete both files | `environment/canyon.gd` + `canyon.gdshader`: `canyon.setup(still)`, `canyon.bind(materials)`, `canyon.light(rig)`. `canyon.on`, `canyon.throws`, `canyon.paint` tune it; `fronts/cell`, `fronts/shell` and `paving/laid` include built-in bounce hooks |
| `game/place/halo.gdshader` & `furniture.gd` halo MultiMeshes | Delete shader & helper | `roadside/lamps.gd`: pass `"halo": strength` in `lamps.setup(rows, profile)` (reuses the single lamp-head list, 1 MultiMesh draw per 250 m block, 0 draws by day) |
| `game/place/furniture.gd` `pool()` near-pool culling, `WET_POOL`, `WET_SPECULAR`, `opened()` | Delete helpers | `roadside/lamps.gd`: pass `"cull_pools": true`, `"wet_pool": 0.12`, `"wet_specular": 0.3`, `"dark_stop": 1.65` in `lamps.setup(...)`; set `lamps.wet = amount`; read `lamps.heads()`, `lamps.unlit_share(eye)` and `lamps.exposure_open(eye, sun_y)` |
| `game/place/beams.gd` & `beams.gdshader` | Delete both files | `roadside/beams.gd` + `beams.gdshader`: `beams.setup(paving, spray)`, `beams.step(eye, night, vehicles, wet, rain, skyline)` (1 MultiMesh draw call for headlight beams + lamp glows; pushes up to 12 visible vehicle lamps to `paving` and `spray`) |
| `game/place/spray.gd` & `spray.gdshader` | Delete both files | `weather/spray.gd` + `spray.gdshader`: `lamps.reach([spray.look])`, `spray.step(delta, eye, vehicles, wet, sky_light)` (1 MultiMesh draw call, up to 8 vehicles × 4 wheels × 25 quads; hidden when dry or slow) |
| `game/place/turf.gd` (`GROUND` lawns/sward/wear/rows/dust/spills/straight pavement bands, `SOAKED` wet furniture) | Delete file | `paving.detailed_lawns = true`, `paving.detailed_roads = true`, `paving.set_lawns(tex)`, `paving.set_sward(Paving.pack_sward_sheet(img), 1.0)`, `paving.set_lamplit(night)`; `ware.gdshader` uniform `wet` |
| `game/place/sward.gdshaderinc`, `thin.gdshaderinc`, `rows.gdshaderinc` | Delete all three files | Built into `paving/sward.gdshaderinc`, `paving/lawn_rows.gdshaderinc` and `vegetation/vegetation.gdshaderinc` (`anka_lawn_thin`, `anka_lawn_straw`) |
| `game/place/turf.gd` (`BLADES`, `clear()`) & `game/place/tufts.gd`, `tufts.gdshader` | Delete files & blocks | `planting/lawn.gd`: `"lush": true` in `lawn.setup(...)`, `Lawn.clear_mask(blades, lawns)`, `lawn.set_lamplit(night)`; `planting/tufts.gd` + `tufts.gdshader`: `tufts.setup(lawn.material)`, `tufts.set_lamplit(night)`, `tufts.set_temporal(turn, calm)`, `tufts.update(eye)` |
| `game/place/turf.gd` (`DOTS`, `TRADE`, `TREES`, `WAX`, `SUNLIT`, `FINE`, `HASTE`, `BUNCHES`, `ROUND`, `CLOSE`, `HEDGES`, `NIGHT`, `BARK`, `rides()`) | Delete (same file) | `planting/grove.gd`: `"rich_foliage": true`, `"foliage_bunches": true`, `"round_crowns": true`, `"temporal_dither": true` in `grove.open(folder, profile)` (omit `foliage_bunches` and `round_crowns` on low-cost tiers); `grove.set_temporal(turn, Grove.calm_for_speed(speed))` |
| `game/place/faces.gd` (Row 18a: 60 m warm key + cool rim on people and crowds) | Delete file | `camera/face_light.gd`: `face_light.use_street([crowd_root], true)`, `face_light.enabled = true`, `face_light.update_street(cam.global_transform, night, lamps.unlit_share(eye), darkness, not own_scene_lit)` |
| `game/place/shops.gd` (`anka_heads`, `anka_pose`, `anka_guest`, `anka_guests_now`) | Delete from `shops.gd`; save head table as `heads.json` beside guest WebP pictures | `fronts.living_guests = true` before `setup()`; `fronts.guests(folder)` auto-loads `heads.json` (or call `fronts.guest_heads(rows, counter_head)`) |
| `game/place/shops.gd` (`anka_line` / `cell` slot 19 near-calm strips) & `game/place/fin.gdshader` | Delete from `shops.gd` & delete `fin.gdshader` | `fronts.calm_strips = true` (`fronts.strip_near = 1.9`) before `setup()`, and `res://addons/anka_world/fronts/light_strip.gdshader` for standalone exterior fins/strips |

## Renderer notes (Forward+ and Compatibility)

All shaders stay at or under Compatibility's 11-sampler cap (`tests/shader_pictures.py` passes across all 134 shaders):

- **Forward+**: Every setting runs in full, including `FORMAT_RGBAH` 1D grading LUT, directional `anka_canyon_map` wall height falloff & wall-to-wall bounce, packed `RG8` sward (`paving/laid.gdshader` at 11 samplers), `ANKA_ROOMS` + `ANKA_LIVING_GUESTS`, `ANKA_ROUND_CROWNS`, halos, beams, spray and 60 m warm/cool `FaceLight`.
- **Compatibility (`gl_compatibility`)**:
  - `lighting/light_rig.gd`: uses `Image.FORMAT_RGBA8` instead of `FORMAT_RGBAH` for the 256×1 grading LUT (identical curve/lift/gain within 8-bit precision).
  - `environment/canyon.gd` / `field.gdshaderinc`: `anka_canyon_map` (the directional canyon sampler) stays off in Compatibility (`#if CURRENT_RENDERER != RENDERER_COMPATIBILITY`) so `fronts/cell.gdshader` and `fronts/shell.gdshader` remain at 11 samplers. Narrow-street `anka_canyon_sees` darkening and ground bounce still run.
  - `roadside/halo.gdshader`, `roadside/beams.gdshader`, `weather/spray.gdshader`: reconstruct view depth from OpenGL NDC `z * 2.0 - 1.0` under `CURRENT_RENDERER == RENDERER_COMPATIBILITY`.
  - `paving/laid.gdshader`: packs sward blades (R) + clover (G) into a single `FORMAT_RG8` texture (`anka_sward`), keeping `laid.gdshader` at **11 samplers** with `mirror`, `wet_film`, `detailed_lawns` and `detailed_roads` all enabled simultaneously.
  - `fronts/`: `calm_strips` and `light_strip.gdshader` (0 samplers) work in both renderers; `living_guests` lives inside `ANKA_ROOMS`, which Compatibility omits to stay within 11 samplers.
  - `planting/`: `rich_foliage`, `foliage_bunches`, `round_crowns`, `temporal_dither`, `lawn` (`lush`) and `tufts` add zero extra samplers and work in both renderers.

## Reference photographs (reference only, nothing copied)

Visual comparisons were checked against real wet city evening street photography on Wikimedia Commons (reference only, no pixels or assets copied):

- `https://commons.wikimedia.org/wiki/Category:Wet_streets`
- `https://commons.wikimedia.org/wiki/Category:Reflections_in_pavement`
- `https://commons.wikimedia.org/wiki/Category:Streets_at_night`
- `https://commons.wikimedia.org/wiki/Category:Reflections_of_lights`
- `https://commons.wikimedia.org/wiki/Category:Street_lights`

## Verification, faults and measured costs

### 1. Off-by-default pixel equality against starting commit (`aed41fec`)

Rendered the 7-view suite (`street_day_dry`, `street_dusk_wet`, `street_night_wet`, `street_night_dry`, `lawn_trees_night`, `crowns_far_day`, `strip_near_night`) at `480×270` via `tools/play/draw.py` on both `aed41fec` and `feat/evening-light` with all new settings left at defaults, and compared with `tests/walls_and_water_compare.py --max-mean 0.0`:

- **Forward+**: `0.000/255` (`p99 = 0.00`, `max = 0`) across all 7 views.
- **Compatibility (`gl_compatibility`)**: `0.000/255` (`p99 = 0.00`, `max = 0`) across all 7 views.

### 2. Two unlike invented places & visual inspection repairs

Rendered and visually inspected both places at `800×450` in Forward+ and Compatibility across day, dusk, night, dry and wet (curated 16 JPGs `<= 800 px`, total `921.4 KiB < 2.5 MB`, pushed on orphan branch `pictures/evening-light` at `2e83fc14`, never merged):

- **Place A (`warm_avenue`)**: 22° N warm coastal plaster avenue, warm amber lamps (`#ffd9a8`), wide boulevard with central lawn/verges, 4 moving vehicles, 4 pedestrians.
- **Place B (`north_canyon`)**: 55.8° N dark red brick narrow street canyon, cool blue-white lamps (`#e6eef9`), darker verge, 2 moving vehicles, 3 pedestrians.

Issues caught by inspecting the rendered frames and repaired:
1. Pillow's `WEBP` lossless save without `exact=True` zeroed RGB pixels where `alpha == 0` in `lawns.bin`, causing `laid.gdshader` to draw beige wet pavement beneath grass blades. Fixed with `exact=True` in `tests/evening_light_data.py` and re-verified clean green lawns and crisp kerbs.
2. `lawn_blades.bin` encoded a non-zero green height channel (`12.5 cm` offset) above the flat test ground, lifting blades/tufts slightly. Zeroed the green height offset so blades sit flush.
3. Lavapipe's asynchronous Vulkan pipeline compilation left buildings untextured white on early capture frames. Added pipeline compilation settle detection (`PIPELINE_COMPILATIONS_SURFACE + SPECIALIZATION`) in `tests/anka_evening_light_views.gd`.
4. `street_dusk_wet` initially placed the sun azimuth behind the camera, hiding the twilight horizon gradient; aimed the sun ahead (`az_deg = 88°`) so blue-hour zenith and rose-amber horizon glow render clearly.

### 3. Hand-injected faults seen failing

- **9 visual faults** injected in `tests/anka_evening_light_views.gd` (`warm_avenue`, Forward+, `480×270`, compared via `tests/walls_and_water_compare.py --expect-diff-min`):
  - `grade_off`: `16.662/255` (`>= 1.000`)
  - `canyon_off`: `1.991/255` (`>= 0.300`)
  - `halo_off`: `5.423/255` (`>= 0.050`)
  - `beams_off`: `1.572/255` (`>= 0.100`)
  - `spray_off`: `0.155/255` (`>= 0.020`)
  - `lawns_off`: `2.952/255` (`>= 0.200`)
  - `round_crowns_off`: `0.921/255` (`>= 0.050`)
  - `face_light_off`: `0.165/255` (`>= 0.020`)
  - `light_strip_off`: `1.366/255` (`>= 0.050`)
- **Living shop guests motion (`Fronts.living_guests` + `heads.json`)**: dedicated two-frame render check (`t0` vs `t1`) confirmed `0.0000/255` (`max = 0`, `0` changed pixels) with `living_guests = false` and `0.0343/255` (`max = 140/255`, `292` changed guest pixels, visibly leaning/turning) with `living_guests = true`.
- **10 runtime-patch anchor faults** injected and caught in `tests/anka_evening_light.gd` (including the `ROUND` anchors in `planting/far.gdshaderinc`, also guarded in `tests/anka_walls_and_water.gd`), plus missing-data rejection (running `tests/anka_evening_light.gd` without its data folder exits non-zero).
- **Static & repository checks**: `tests/circles.py` (45 modules, 17 invented faults), `tests/shader_names.py` (134 shaders), `tests/shader_places.py` (5 shaders), `tests/shader_pictures.py` (all shaders `<= 11` samplers), `tools/play/lint.py --include-addons .`, and `tests/anka_scripts.gd`.

### 4. Draw calls, primitives and alternating-turn cost (`warm_avenue`, Forward+, `480×270`, 3 alternating off/on turns)

Measured on the shared 7 GB Linux host under **Lavapipe software Vulkan** (`llvmpipe`); frame times reflect CPU software rasterisation and shared-host scheduling noise, not real GPU timing:

| View | Draws (off -> on) | Primitives (off -> on) | Frame ms range off (Lavapipe) | Frame ms range on (Lavapipe) |
| --- | --- | --- | --- | --- |
| `street_day_dry` | `104 -> 123` | `229,839 -> 257,469` | `215.5–312.1 ms` | `393.5–443.8 ms` |
| `street_dusk_wet` | `47 -> 73` | `161,089 -> 195,563` | `147.1–359.2 ms` | `252.7–282.9 ms` |
| `street_night_wet` | `47 -> 73` | `161,089 -> 195,563` | `140.7–220.9 ms` | `232.9–277.9 ms` |
| `street_night_dry` | `47 -> 72` | `161,089 -> 194,863` | `148.7–223.3 ms` | `273.7–312.4 ms` |
| `lawn_trees_night` | `38 -> 73` | `145,718 -> 201,678` | `144.5–296.2 ms` | `313.1–401.0 ms` |
| `crowns_far_day` | `89 -> 112` | `235,271 -> 283,505` | `146.0–389.1 ms` | `313.1–338.4 ms` |
| `strip_near_night` | `39 -> 65` | `167,628 -> 211,986` | `121.9–452.1 ms` | `150.9–280.4 ms` |

Per-feature draw counts in `warm_avenue`: `halo` = **4 draws** (1 MultiMesh per 250 m block; 0 by day), `beams` = **1 draw** (12 instances; 0 by day), `spray` = **1 draw** (14 rolling wheels — the `+1` draw between `street_night_dry` 72 and `street_night_wet` 73; 0 when dry or slow), `tufts` = **53 tiles** culled to lawn-occupied grid cells.

### 5. What remains unproven

- Real target-GPU frame timing (Apple M2 / desktop GPU / mobile WebGL 2) — Linux measurements above are software Lavapipe CPU time with wide host-load noise.
- Live *Novino* switch deleting its `game/place/` files against this commit and comparing its real street captures.
- Motion watched interactively at driving/walking speed (only multi-frame still captures were inspected here, including `living_guests` `t0` vs `t1`).
- Real browser WebGL 2 rendering of Compatibility mode and `tests/anka_finish.gd` (not run here).
- Independent review by someone who did not build it.
