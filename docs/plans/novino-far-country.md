# Moving Novino's far country, town-plan continuity and delta villages into Atum World

Backlog row 21a. Everything *Novino* built in `game/place/ground.gd` (`around()`, `villages()`, `_rim`), `game/place/delta.gdshader`, `game/place/village.gdshader` and `game/place/rim.gdshader` is now opt-in settings of `addons/anka_world/landscape/far_country.gd`, `fields.gdshader`, `villages.gdshader`, `far_trees.gdshader`, `horizon_rim.gdshader`, `far_band.gdshader`, `far_air.gdshaderinc` and `lighting/sky.gdshaderinc` (`anka_graded_haze`, `anka_graded_distance`), all off by default.

When all new settings are left off, existing calls of `far_country.gd` compile the stock shaders unchanged and render identically (`0.000/255`, `max = 0`) in both Forward+ and Compatibility against the starting commit `99e56f38`.

## What Novino deletes and what it sets instead

| Novino file or block | Action on switch | Atum World setting or call instead |
| --- | --- | --- |
| `game/place/delta.gdshader` | Delete file | `landscape/fields.gdshader` via `FarCountry.setup()` with `"town": {"finish": finish, "land": DATA + "land.bin", "row_of": ["grass", "road", "pavement", "path", "kerb", "yard", "grass", "leaves", "sand", "grass", "concrete"], "water": "discard", "blend": 140.0}` and `"fields": {"block": [330, 250], "widths": [0.5, 6.0, 3.0], "detail": true}` |
| `game/place/village.gdshader` | Delete file | `landscape/villages.gdshader` via `FarCountry.setup()` with `"villages": {"seed": 11, "count": int(surfaces.villages.count), "density": float(surfaces.villages.houses), "inner_radius": 1900.0, "outer_radius": 7100.0, "srgb_tones": true, "avoid_water": true, "kinds": [...]}` (or legacy `wall_tones: surfaces.villages.tones` with `srgb_tones: true`) |
| `game/place/rim.gdshader` & `_rim` cylinder in `ground.gd` | Delete file & node | `landscape/horizon_rim.gdshader` via `FarCountry.setup()` `"rim": {"radius": 19000.0, "graded": true}` and `"depth_safe": true` + `country.follow(eye)` in `ground.gd` `step()` |
| `game/place/ground.gd` `around()` and `villages()` | Delete both methods (keep `main.camera.far = 20000.0` in game setup) | Instantiate `FarCountry.new()`, call `country.setup(main.rig, cfg)` once (passing `still: finish.still`, `canyon: canyon`, `graded_air: true`, `depth_safe: true`, `wet: true`, `exclude: [Rect2(-1660, -1300, 3320, 2600)]`, optional `dykes`/`canals`), call `country.follow(eye)` in `step()`, `country.sync_light(main.rig)` in `lit()`, and `country.adopt_wet(main.wet)` (or `country.set_wet(main.wet.amount)`) |
| Town-plan frame duplication (`finish.tell_lies` + manual `town` uniform + manual `tones`/`drift`/`row_of` loops) | Delete manual extraction loops | Single map frame via `"town": {"finish": finish, "land": ..., "row_of": [...]}` (`FarCountry.map_frame()` / `FarCountry.still_frame()`); `FarCountry` extracts linear midtones, `Paving.drift_of()`, `drifts`, `lies`, and binds `still` and `canyon` automatically |

## Replacement pattern in Novino

```gdscript
const FarCountry := preload("res://addons/anka_world/landscape/far_country.gd")
var country := FarCountry.new()

func setup_country(main, finish, canyon, surfaces) -> void:
	add_child(country)
	main.camera.far = 20000.0
	country.setup(main.rig, {
		"ground_y": 0.0,
		"extent": 40000.0,
		"exclude": [Rect2(-1660.0, -1300.0, 3320.0, 2600.0)],
		"depth_safe": true,
		"graded_air": true,
		"wet": true,
		"still": finish.still,
		"canyon": canyon,
		"town": {
			"finish": finish,
			"land": DATA + "land.bin",
			"row_of": ["grass", "road", "pavement", "path", "kerb", "yard", "grass", "leaves", "sand", "grass", "concrete"],
			"water": "discard",
			"blend": 140.0,
		},
		"fields": {"block": [330.0, 250.0], "widths": [0.5, 6.0, 3.0], "detail": true, "furrows": 0.55},
		"villages": {
			"seed": 11,
			"count": int(surfaces.villages.count),
			"density": float(surfaces.villages.houses),
			"inner_radius": 1900.0,
			"outer_radius": 7100.0,
			"srgb_tones": true,
			"avoid_water": true,
			"kinds": surfaces.villages.kinds, # data-driven rowhouse/cottage/workshop/hall specs
		},
		"trees": {"varied": true, "along_fields": 28, "spacing": 16.0},
		"rim": {"radius": 19000.0, "graded": true},
	})
	country.adopt_wet(main.wet)
```

## Renderer notes (Forward+ and Compatibility)

All five far-country shaders stay within Compatibility's 11-sampler cap (`tests/shader_pictures.py`):

- `landscape/fields.gdshader`: **9** counted samplers in Compatibility (6 actual at runtime with `ANKA_SKY_NO_CLOUDS`).
- `landscape/villages.gdshader`, `far_trees.gdshader`, `horizon_rim.gdshader`, `far_band.gdshader`: **4** counted samplers each (1 actual at runtime).
- **What stays off in Compatibility (`gl_compatibility`)**: `environment/field.gdshaderinc` gates `anka_canyon_map` behind `#if CURRENT_RENDERER != RENDERER_COMPATIBILITY` (directional opposite-wall height falloff stays off), while `anka_field` sky visibility, `anka_canyon_sees` narrow-street darkening, ground bounce, town-plan continuity, furrows, wetness, 3D dykes/canals, all 5 house roof silhouettes (`flat`, `gable`, `hip`, `shed`, `parapet`), varied trees, graded evening/dusk/night air and `depth_safe` horizon melting all run in both Forward+ and Compatibility.
- **Depth stability at 10–40 km**: `depth_safe = true` sets `depth_draw_never` on `horizon_rim.gdshader`, snaps the flat fields plane to the camera in grid steps (`extent / subdivisions`), supports dynamic `set_loaded_rect()` / `set_loaded_circle()` cutouts under loaded town sections, and melts outer fields/villages/trees/dykes/canals into `anka_graded_haze` across `[0.78 * rim_radius, 0.98 * rim_radius]` so 24-bit Compatibility depth quantization produces zero visible flicker.

## Reference photographs (reference only, nothing copied)

Visual comparisons were checked against real aerial and ground-level countryside photography on Wikimedia Commons (reference only; no pixels or assets copied):

- `https://commons.wikimedia.org/wiki/Category:Red_River_Delta`
- `https://commons.wikimedia.org/wiki/Category:Aerial_photographs_of_river_deltas`
- `https://commons.wikimedia.org/wiki/Category:Aerial_photographs_of_fields`
- `https://commons.wikimedia.org/wiki/Category:Aerial_photographs_of_farms`

## Verification, visual repairs, faults and measured costs

### 1. Off-by-default pixel equality against starting commit (`99e56f38`)

Rendered `tests/anka_far_country_views.gd` (`plain_day_high`, `plain_night_high`, `upland_dry_day`, `upland_low_view`, `960×540`) on both `99e56f38` and `feat/far-country` and compared via `tests/walls_and_water_compare.py --max-mean 0.0`:

- **Forward+**: `0.000/255` (`p99 = 0.00`, `max = 0`) across all 4 views.
- **Compatibility (`gl_compatibility`)**: `0.000/255` (`p99 = 0.00`, `max = 0`) across all 4 views.

### 2. Two unlike invented places & visual inspection repairs

Rendered and inspected both invented places (`delta_plain`: 20.5° N flat alluvial plain with town maps, 3 dykes, 2 canals, 4 house kinds, cluster/ribbon villages; `dry_upland`: 43.5° N rolling hills at `y ~ 60 m`, dry wide grain parcels, 3 house kinds, scattered farms + hamlet, unloaded pond drawing) from ground, roof and air across day, dusk, night, dry and wet in both Forward+ and Compatibility. 16 curated JPGs (`960×540`, `350.9 KiB < 2.5 MB`) are pushed on orphan branch `pictures/far-country` (`27af0066`, never merged).

Issues caught by inspecting rendered frames and repaired:
1. **Houses in water & rigid tree rows (baseline)**: baseline villages spawned directly across blue field ditches and tree lines looked like uniform bowling-ball rows. Added exact CPU `anka_hash`/`anka_patch` water & canal/dyke avoidance (`is_water`, `is_on_dyke` — 0 houses and 0 trees in water verified in tests) and organic multi-height clumping with natural clearings along tree lines and village shelterbelts.
2. **Bright glowing ditches at dusk**: initial `fields.gdshader` water Fresnel `EMISSION` + low roughness (`0.15..0.20`) double-counted Godot's dusk sky cubemap reflection, turning narrow irrigation ditches into bright pale stripes at dusk. Restrained ditch roughness (`0.72`) and removed double-counted emission on `fields.gdshader` and `far_band.gdshader` so dusk canals and ditches stay naturally dark.
3. **Compatibility horizon band step**: `horizon_rim` top extended `+4 m` above `eye.y`, and unadapted `sky.gdshader` wrote raw linear while Compatibility spatial `FOG` encoded sRGB. Anchored rim top cleanly to `eye.y` and applied `Simple.adapt()` on runtime `#define` variants in Compatibility; Compatibility now matches Forward+ seamlessly across day, dusk and night (`0.558` vs `0.559` mean luma on `delta_air_day_dry`).
4. **Town map resolution & exit continuity**: upgraded test fixture `lies.bin` to `1024×1024` / `768×768` and connected the main town avenue onto a delta causeway dyke so roads run cleanly out into the villages without staircase shores or abrupt ends.

### 3. Hand-injected faults seen failing

- **8 visual faults** injected in `tests/anka_far_country_suite.gd` (`delta_plain`, Forward+, `480×270`, compared via `tests/walls_and_water_compare.py --expect-diff-min`):
  - `town_maps_off`: `17.805/255` (`>= 1.000`)
  - `field_canyon_off`: `3.606/255` (`>= 0.050`)
  - `wet_off`: `3.275/255` (`>= 0.300`)
  - `silhouettes_off`: `0.431/255` (`>= 0.250`)
  - `dykes_canals_off`: `0.248/255` (`>= 0.150`, `p99 = 6.00`, `max = 141`)
  - `graded_air_off`: `54.787/255` (`>= 1.000`)
  - `rich_trees_off`: `0.183/255` (`>= 0.100`)
  - `horizon_rim_off`: `1.065/255` (`>= 0.020`)
- **4 hand-injected headless faults** in `far_country.gd` caught by `tests/anka_far_country.gd` (`187 checks`):
  - `water_avoid_broken`: caught (`delta_plain: zero houses in water (found 399)`)
  - `map_frame_broken`: caught (`map_frame from Rect2`)
  - `rim_follow_broken`: caught (`rim follows eye XZ`)
  - `house_sink_broken`: caught (`all houses sit on ground_y=-6.5 (max err 2.0000)`)
- **Missing-data rejection**: running `tests/anka_far_country.gd` without its `-- DATA_DIR` exits non-zero (`missing data directory`).
- **Repository & shader checks**: `tests/circles.py` (45 modules, 17 invented faults), `tests/shader_names.py` (135 shaders), `tests/shader_places.py` (6 shaders, adding `landscape/far_band.gdshader`), `tests/shader_pictures.py` (all shaders `<= 11` samplers; `fields.gdshader` = 9, others = 4), `tools/play/lint.py --include-addons .`, and `tests/anka_scripts.gd`.

### 4. Alternating-turn cost (`delta_plain`, Forward+, `480×270`, 3 alternating off/on turns)

Measured on the shared 7 GB Linux host under **Lavapipe software Vulkan** (`llvmpipe`); frame times reflect CPU software rasterisation and shared-host scheduling noise, not real GPU timing. `off` is legacy 4-draw far country (+1 foreground town strip = 5 draws when town strip is in frustum); `on` adds town continuity, Still/Canyon, wetness, data-driven 24-tri village silhouettes, 49-tri varied trees, graded air and 3D dykes + canals (+2 draws):

| View | Draws (off -> on) | Triangles (off -> on) | Frame ms range off (Lavapipe) | Frame ms range on (Lavapipe) |
| --- | --- | --- | --- | --- |
| `delta_ground_day` | `5 -> 7` | `162,982 -> 235,517` | `30.4–44.3 ms` | `49.2–56.2 ms` |
| `delta_roof_dusk` | `5 -> 7` | `162,982 -> 235,517` | `34.5–47.9 ms` | `50.2–58.4 ms` |
| `delta_roof_night_wet` | `5 -> 7` | `162,982 -> 235,517` | `29.1–41.2 ms` | `47.4–55.1 ms` |
| `delta_air_day_dry` | `4 -> 6` | `162,470 -> 235,005` | `30.8–38.2 ms` | `50.1–70.4 ms` |
| `delta_air_day_wet` | `4 -> 6` | `162,470 -> 235,005` | `30.4–41.1 ms` | `49.5–53.1 ms` |
| `delta_air_dusk` | `5 -> 7` | `162,982 -> 235,517` | `29.7–41.8 ms` | `49.2–55.4 ms` |

Without explicit 3D `dykes` and `canals` (as in `dry_upland`), `FarCountry` stays at **4 draw calls** (`120,983` total triangles including foreground strip = 5 draws in `dry_upland`, `33.2–44.4 ms` Forward+ / `28.4–36.9 ms` Compatibility at `960×540`).

### 5. What remains unproven

- Real target-GPU frame timing (Apple M2 / desktop GPU / mobile WebGL 2) — Linux measurements are software Lavapipe CPU time with shared-host scheduling noise.
- Live *Novino* switch deleting `delta.gdshader`, `village.gdshader`, `rim.gdshader` and `ground.gd` `around()`/`villages()` against this commit and comparing its real aerial/roof views.
- Interactive motion watched at driving/flying speed (only fixed multi-view stills were inspected here).
- Real-browser WebGL 2 execution of Compatibility mode (verified on Linux Mesa `llvmpipe` OpenGL 4.6 Compatibility).
- Independent review by someone who did not build it.
