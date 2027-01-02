# place

One-call host (`mounted.gd`) that stands a mounted place package (`res://places/<id>/`, pinned by `tools/play/place.py`) from its own data, without any place names, coordinates or tuning in the engine.

## Usage

```gdscript
const Mounted := preload("res://addons/anka_world/place/mounted.gd")

var world := Mounted.new()
add_child(world)
world.stand("my_place", {"camera": camera, "rig": rig})   # or omit rig to let Mounted build it
world.step(dt, eye)
```

## Options

| Key | Type | Effect |
| --- | --- | --- |
| `parts` | `Dictionary` | Switch a part off (`false`), pass settings (`Dictionary`), or replace it (`Node` or `Callable(mounted) -> Node`) |
| `facts` / `overlay` | `Dictionary` / `String` | RFC 7396 merge patch layered over `data/place.json` |
| `overlays` | `Dictionary` | Per-file overrides (`finish`, `surfaces`, `furniture`, `landmarks`, `porches`, `look`, `shopfronts`, `views`, `stops`, `bays`) |
| `rig` | `LightRig` / `false` | Bind an existing rig instead of creating one |
| `camera` | `Camera3D` | Camera used for front culling, planar mirrors, far clipping and night exposure |
| `wet` | `Wet` | Shared weather/wetness state |
| `quality` | `String` | `"full"`, `"middle"`, `"cheap"`, or `"auto"` (reads `--cheap`/`--middle`) |
| `assets` | `String` | Shared engine assets root (default `"res://assets"`) |
| `invented_signs` | `bool` | Keep the finish pack's default invented shop signs instead of the package's `over.walls.signs` |
| `show` | `String` | Force a seasonal/holiday palette show, or `"none"` to disable date matching |
| `offset` | `Vector3` | World offset so two mounted places can stand side by side |

## What it hands out

- `town`, `finish`, `rig`, `clock`, `wet`
- `ground()` — `Footing` or `Ground` for walkers and vehicles
- `hulls()` — obstacle `blocks`, `floors`, `walls` and `outlines`
- `places()` / `place_at(name)` / `views()` / `start_pose()`
- `part(name)` / `active_parts()`
- `progress()` / `stage()` / `ready_to_show()`
- `teardown()` — releases all threads and nodes cleanly without leaks

## Cost & limits

- Stands only parts whose data exists in the package; absent parts add zero nodes, draws or memory.
- Layer: **Systems** (`tests/circles.py`). Never imports `story/` or any place-specific names.
