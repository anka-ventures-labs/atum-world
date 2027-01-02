# Moving Mirasa's cutaway, pixel-budget sharpness, browser pack tools and single-file rules into Atum World

Rows **18b**, **3b** and **35a** of `docs/BACKLOG.md`. Reference checkout inspected read-only: *Mirasa* branch `sync/atum-world-5766681`. No Mirasa room names, unit names, addresses, client labels, Vietnamese HUD copy or private photographs appear anywhere in Atum World.

---

## 1. File by file: what Mirasa deletes and what it sets instead

| File or block in Mirasa (`sync/atum-world-5766681`) | Action on switch | Atum World replacement / what Mirasa sets instead |
| --- | --- | --- |
| `foundation/godot/tour.gd` `class Cutaway` (~360 lines: camera path, shader slicing, paper table, hanging-fixture culling, mouse/touch orbit & pinch, room picking/wash) | **Delete class** | Use `addons/anka_world/camera/cutaway.gd`. Call `cutaway.setup({"camera": camera, "building": building, "environment": env, "sun": sun, "floors": unit.floors, "walls": wall_aabbs, "ceiling_height": spec.ceiling_height, "doors": door_tops, "lowest_soffit": ..., "hanging": hanging_aabbs, "curtains": curtains, "outside": exterior_nodes, "baked": baked, "overhead_fill": 0.0 if baked else 0.26, "custom_shader_own": {SURFACE_SHADER: OWN_SURFACE}, "wall_predicate": ..., "transparent_predicate": ..., "is_blocked": ..., "room_at": ..., "floor_y_at": ..., "room_view": ..., "on_refine": sharp.refine if web else Callable()})`. Connect `cutaway.room_hovered` -> `host.plan_room(...)` / native pill, `cutaway.room_selected` -> `jump`/standing update, and `cutaway.closed` -> `aim_probes()` / `habitat.quiet`. |
| `foundation/godot/sharp.gd` (83 lines: pixel-budget `share()`, `MOST`, `refine(to)`, second adaptive step-down loop) | **Delete file** | Use `addons/anka_world/display/panel.gd` (`Panel.budget_for()`, `Panel.share()`, `Panel.plan_budget()`) and `addons/anka_world/display/ladder.gd` as the **single owner** of `scaling_3d_scale`: `ladder.pixel_budget = Panel.budget_for(web, touch)`, `ladder.ladder = Ladder.pixel_rungs()`, `ladder.enabled = true`, `ladder.bind_viewport(get_window())`, and wire `cutaway.on_refine = ladder.refine`. |
| `foundation/export_web.py` plain-script export comment (`script_export_mode=1` vs `2`) and `spared()`/`fitted()` transfer-budget shrinking loop | **Shrink** (delete custom budget shrinker & manual mode toggle if moving to `pack.mjs`) | Use `tools/play/web/pack.mjs --plain-scripts --budget <MB> --vram-budget <MB> --coverage <maps.json> [--min-texture 64]`, and `tools/play/web/publish.mjs --budget <MB>`. Leaves output untouched when flags are omitted. |
| `foundation/kit/pack.py` (Godot 4.7 PCK v4 MD5 parser, `.ctex` format/mip/VRAM inspection) | **Delete** (or call Node helper from verification) | Replaced for web packing by `parsePck()`, `writePck()`, `textureInfo()`, `inspectPack()`, `plainScripts()`, `stripTopMips()` and `fitPackBudget()` in `tools/play/web/lighten.mjs`. |
| `foundation/kit/budgets.py` G1/G2 transfer-budget check & `pack.py` VRAM accounting (general part) | **Shrink** | Keep Mirasa-specific privacy/P4 photo review gates and unit-listing thresholds (`G3`, `W7`, `P4`); delegate pack `.br` transfer checks and `.ctex` VRAM / mip fitting to `tools/play/web/{pack,lighten,publish}.mjs`. |
| `foundation/kit/light_check.mjs` `small()` WebGL 2 sampler-unit clash & 16-unit cap hook | **Shrink** | Enable `window.atumWeb = { checkUnits: true, maxTextureUnits: 16 }` (or `?checkUnits=1&maxTextureUnits=16`) in `tools/play/web/renderer.js` and read `window.atumRenderer.checkUnits()` instead of monkey-patching `WebGL2RenderingContext.prototype` locally. Keep Mirasa's listing-specific room-lamp night-ratio check in Mirasa. |
| `foundation/acceptance/run.py` digest-cached resume & evidence loop (`watched`, `looked_at`, `kept`, `perform`, `--again`) | **Delete engine / shrink to data** | Replace the generic resume runner with `tools/play/check.py --resume BUILD/evidence [--again]` using `"cmd"`, `"promises"`, `"leaves"`, `"watch"` and `"draw": true` entries in a `checks.json` manifest (with `ATUM_PATIENCE` for software machines). Keep Mirasa's gate-id mapping (`foundation/verify.py`) in Mirasa. |
| `foundation/atum/sync.py` (hand-maintained companion file comments) | **Keep (thin sync script) + verify** | Run `python3 tools/play/files.py --check-set ...` against `TAKES` (and consult `docs/SINGLE_FILES.md` + `CHANGELOG.md` palette roles on upgrades) so missing companion files like `../underfoot.gd` or `cloth.gdshaderinc` are caught before staging. |
| `tests/cutaway_sums.gd`, `tests/test_cutaway.py` (shared math/shader tests) | **Shrink** | Shared cutaway math, framing, path continuity, shader slicing, multi-storey, keyboard/gamepad, mouse/touch and exact-restoration tests now live in Atum World `tests/anka_cutaway.gd` and `tests/anka_cutaway_views.gd`. Keep only Mirasa's web-HUD/iframe bridge checks (`tests/cutaway_web.mjs`) and unit-specific walkthrough (`tests/cutaway_check.gd`) in Mirasa. |

---

## 2. What was NOT taken from Mirasa, and why

- **Mirasa's web HUD, iframe postMessage bridge and listing gallery (`web/godot-hud.*`, `web/godot-controls.js`, `foundation/godot/host_web.gd`, `foundation/acceptance/bridge.mjs`)**: listing-page and client-embedding protocol (`mirasa.tour/1`, Vietnamese/English listing copy, 2D floorplan image overlay, privacy backdrop). Belongs in Mirasa.
- **Listing privacy / photo EXIF / exterior panorama review gates (`foundation/kit/privacy.py`, `budgets.py` `p4`/`w7`)**: tied to Mirasa's owner-submitted photo gallery and reviewed exterior panoramas. Belongs in Mirasa.
- **Mirasa's 3-pack build orchestration (`index.pck` + `unit.mobile.pck` + `unit.desktop.pck` built from three clean Godot imports in `foundation/export_web.py`)**: `tools/play/web/pack-select.js` already picks among those packs in the browser; `export_web.py`'s multi-import build script is coupled to Mirasa's `unit_frame.json`, `surface.py` tiers and `light/web/` layout, so we took only the reusable parts (`--plain-scripts`, coverage-ordered `--budget`/`--vram-budget`, PCK/CTEX inspection, and WebGL 2 unit-clash checking) as opt-in flags of the existing `tools/play/web/` pipeline instead of adding a second export pipeline.
- **iPhone Swift/Xcode runner (`foundation/acceptance/iphone.py`, `iphone.swift`)**: device-specific local test harness outside Atum World's cross-platform `tools/play/` scope.
- **Gaussian splat toggle (`splat.gd`, `toggle_splat()`)**: Mirasa-only experimental viewer mode (`addons/gdgs`), not part of Atum World.

---

## 3. Verification, numbers, faults caught and visual review

### Display pixel-budget scale (`display/panel.gd`, `display/ladder.gd`)
- `tests/anka_display.gd` (**21 checks**) and `tests/anka_phone_display.gd` (**45 checks**): verified pixel budgets (`native` 1.0 M, `web` 2.6 M, `touch` 1.6 M), density floor `1 / density`, supersampling `refine(1.6)` within budget, adaptive state snapshot & restore on `refine(1.0)`, `Ladder.pixel_rungs()`, and `bind_viewport()`/`unbind_viewport()`.
- **3 hand-injected faults caught**: `no_density_floor`, `overshoot_phone_budget`, `no_refine_restore`.

### Cutaway (`camera/cutaway.gd`)
- Tested on two unlike invented buildings (`tests/fixtures/cutaway_buildings.gd`):
  1. `flat_4`: 4-room single-storey flat (living, kitchen with soffit & ceiling-hung pendant, study, recessed bath) with `interior/baked.gdshader`, `StandardMaterial3D`, curtains, glazing, and exterior yard.
  2. `house_2f`: 2-storey authored house with a 42° steep pitched gable roof, staircase, windowless pantry, chandeliers on both storeys, multi-storey cut switching, and garden lawn.
- `tests/anka_cutaway.gd`: **70 checks, 0 failed, 0 skipped** in both Forward+ and Compatibility (`gl_compatibility`). Wired into `tests/run.sh` (`things`, both Forward+ and Compatibility).
- **4 hand-injected faults caught**: `extra_sampler`, `midway_jump`, `leak_shader`, `no_storey_switch`.
- **Alternating-turn CPU cost** (4 turns × 400 steps on `house_2f`, headless Godot 4.7.2 on shared Linux host):
  - Closed (`not up`): **`0.16–0.20 µs/step`**
  - Open (`up`): **`16.32–20.11 µs/step`**
- **Visual inspection & repairs** (`tests/anka_cutaway_views.gd`, via `tools/play/draw.py` under Lavapipe software Vulkan / OpenGL):
  - Rendered 7–8 steps (`01_eyes` -> `02_lift18` -> `03_lift45` -> `04_lift75` -> `05_oblique` -> `06_plan_top` [plus `06b_upper` for `house_2f`] -> `07_back`) across both buildings, both Forward+ and Compatibility, both lying (`720×420`) and upright (`420×720`) — 60 verified real pictures, `BEFORE_AFTER_DIFF = 0.00000` on all 8 sequences.
  - Four visual defects caught by inspecting the rendered strips and repaired:
    1. Coplanar z-fighting stripes between `SlabMid*` and `F1Floor*` on `house_2f` upper floor (`06b_upper`) -> separated slab top (`2.94 m`) below upper floor finish (`2.94..3.02 m`).
    2. Slow radial cut cylinder (`smoothstep(0.02, 0.50, share)`) leaving a severed upper-floor wedge floating in the corner at `02_lift18` -> widened radial opening (`smoothstep(0.02, 0.16, share)`) and aligned table fade (`smoothstep(0.06, 0.30, share)`).
    3. Over-bright `interior/baked.gdshader` test wall blowing out to pure white in `flat_4` -> calibrated indoor radiance.
    4. Compatibility upright views looking slightly washed out with `overhead_fill = 0.42` -> tuned default `overhead_fill = 0.26` with `0.72×` Compatibility factor so rooms stay brightly readable without clipping (including the windowless pantry at `0.69–0.83` luma).
  - Final 12 curated JPGs (longest side `<= 1100 px`, total **`649.0 KiB < 2.5 MB`**) published on orphan branch `pictures/from-mirasa` (`88b94783`, never merged).

### Browser packs (`tools/play/web/{lighten,pack,publish,renderer}.*`)
- `tests/web_packs.mjs`: **43 checks, 0 failed**, wired into `tests/run.sh` (`things`). Existing `web_phone.mjs`, `web_phone_speed.mjs`, `web_integrity.mjs` and `page.mjs` all pass unchanged.
- **4 hand-injected faults caught**: `ignore_plain_savings`, `wrong_coverage_order`, `swallow_impossible_budget`, `miss_unit_clash`.
- **Real Godot 4.7.2 `.gdc` measurement** (11 real addon scripts exported with `script_export_mode=2`, 3 alternating turns):
  - `.br` pack size: **`101,660 B -> 85,694 B` (`-15,966 B` / `-15.6 KiB`, `-15.7%`)**
  - Pack wall time: **`87–95 ms`** (default) vs **`167–171 ms`** (`--plain-scripts`)
  - Repacked `.pck` verified executing cleanly under `Godot --headless --main-pack`.

### Single-file guide, checker and resumable acceptance (`docs/SINGLE_FILES.md`, `tools/play/files.py`, `tools/play/check.py`)
- `tools/play/files.py` verified **12 bundles** in `docs/SINGLE_FILES.md` against real loads/includes/imports; caught missing `../underfoot.gd`, missing `cloth.gdshaderinc`, and broken bundle doc faults.
- `tools/play/check.py --resume` tested end-to-end in `tests/play_tools.py`: skips unchanged passing steps, retries failed steps, invalidates on missing output `leaves` or changed watched inputs, and forces reruns with `--again`.
- All 13 café/hotel palette roles added to `tools/interior/finishes.py` (`accent.soil`, `accent.concrete`, `accent.grout`, `accent.bake`, `accent.crust`, `accent.board`, `accent.shade`, `accent.tag`, `accent.marble`, `accent.soot`, `accent.log`, `accent.fire`, `accent.wicker`) plus `textile.voile` are named in `CHANGELOG.md`.

---

## 4. What remains unproven

- Live *Mirasa* switch deleting its own copies against this commit and comparing its real unit captures in a real browser.
- Interactive human playtest of cutaway orbit/tilt/pinch/gamepad feel and transitions in motion at 60 Hz on desktop, Mac Retina (MetalFX) and a real phone (all visual captures here are Lavapipe/llvmpipe software renders).
- Real GPU frame timing of cutaway and pixel-budget scaling on target hardware (Mac M2 / iPhone / desktop GPU).
- Real browser WebGL 2 execution of `renderer.js` `checkUnits` / `maxTextureUnits` (verified in Node `vm` against a mock WebGL 2 context here).
- Independent review by someone who did not build it.
