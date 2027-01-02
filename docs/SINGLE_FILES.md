# Taking single files from Atum World

Most places pin the whole addon and `tools/` through `tools/play/engine.py` (`python3 engine.py update ENGINE SHA`) and trim unused modules at export time with `python3 engine.py modules --apply Web`.

Some smaller projects — such as a browser viewer with a tight first-visit pack budget — copy only selected scripts, shaders or Python tools instead of the whole `addons/anka_world/` tree. When you copy single files, follow these rules:

1. **Keep the relative folder layout.** GDScript `preload`/`extends` and shader `#include` resolve relative paths (`walking/walker.gd` preloads `../underfoot.gd` and `walking/ground.gd` preloads `surface.gd`; `interior/furnished.gd` preloads `../pictures.gd` and `baked.gdshader`, which includes `../roomlight/roomlight.gdshaderinc`; `handling/*.gdshader` include `cloth.gdshaderinc`). Moving a file into a flatter folder without its neighbour breaks compilation.
2. **Take every companion file in the bundle.** Use `python3 tools/play/files.py --needs FILE ...` to compute the exact transitive closure of any file, or `python3 tools/play/files.py --check-set FILE ...` in your sync script to fail immediately if a companion file is missing.
3. **Check `CHANGELOG.md` on every upgrade.** New palette roles added to `tools/interior/finishes.py` (for example the 13 café and hotel roles `accent.soil`, `accent.concrete`, `accent.grout`, `accent.bake`, `accent.crust`, `accent.board`, `accent.shade`, `accent.tag`, `accent.marble`, `accent.soot`, `accent.log`, `accent.fire`, `accent.wicker`, plus `textile.voile`) and any new companion files are named in `CHANGELOG.md` in the same change.
4. **Never edit copied files in place.** Record the Atum World commit SHA and file SHA-256 digests in your sync manifest, fix faults in Atum World first, and sync again after merge.

## Files that belong together

Every row below is verified against real GDScript `preload`/`load`/`extends`, shader `#include`, and Python imports by `python3 tools/play/files.py`.

| Bundle | Keep folder layout | Files that belong together |
| --- | --- | --- |
| `walking` | `walking/` beside `underfoot.gd` one level up | `addons/anka_world/underfoot.gd`, `addons/anka_world/walking/ground.gd`, `addons/anka_world/walking/stride.gd`, `addons/anka_world/walking/surface.gd`, `addons/anka_world/walking/walker.gd`, `addons/anka_world/walking/wayfinder.gd` |
| `handling` | all four in one `handling/` folder | `addons/anka_world/handling/cloth.gdshaderinc`, `addons/anka_world/handling/drape.gdshader`, `addons/anka_world/handling/handling.gd`, `addons/anka_world/handling/sheer.gdshader` |
| `measuring` | all four in one `measuring/` folder | `addons/anka_world/measuring/fit.gd`, `addons/anka_world/measuring/marks.gd`, `addons/anka_world/measuring/surfaces.gd`, `addons/anka_world/measuring/tape.gd` |
| `roomlight` | both in one `roomlight/` folder | `addons/anka_world/roomlight/boxes.gdshaderinc`, `addons/anka_world/roomlight/roomlight.gdshaderinc` |
| `outlook` | all six in one `outlook/` folder | `addons/anka_world/outlook/outlook.gd`, `addons/anka_world/outlook/outlook_far.gdshader`, `addons/anka_world/outlook/outlook_ground.gdshader`, `addons/anka_world/outlook/outlook_haze.gdshader`, `addons/anka_world/outlook/outlook_near.gdshader`, `addons/anka_world/outlook/outlook_near.gdshaderinc` |
| `interior` | `interior/` and `roomlight/` beside `pictures.gd` one level up | `addons/anka_world/pictures.gd`, `addons/anka_world/roomlight/roomlight.gdshaderinc`, `addons/anka_world/interior/baked.gdshader`, `addons/anka_world/interior/furnished.gd` |
| `cutaway` | standalone (no companion files) | `addons/anka_world/camera/cutaway.gd` |
| `display_scale` | both in one `display/` folder | `addons/anka_world/display/panel.gd`, `addons/anka_world/display/ladder.gd` |
| `tools_interior` | sibling `interior/`, `roomlight/`, `solids/`, `walking/` under one Python root | `tools/interior/*.py`, `tools/roomlight/*.py`, `tools/solids/*.py`, `tools/walking/*.py` |
| `tools_outlook` | sibling `outlook/` and `solids/` under one Python root | `tools/outlook/*.py`, `tools/solids/*.py` |
| `tools_measuring` | `pointing` helpers (standalone Python modules) | `tools/measuring/__init__.py`, `tools/measuring/look.py`, `tools/measuring/surfaces.py` |
| `web_pack_select` | standalone browser script | `tools/play/web/pack-select.js` |
