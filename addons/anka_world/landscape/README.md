# landscape

- `land.gd`: ground from a grid of heights, drawn to the horizon in pieces that other threads make, and walked on. Cells that somebody else draws, such as roads, stay open.
- `heights.gd`: the heights alone, `land.heights`. Whoever asks on another thread asks these, since they outlast the land.
- `ground.gd`, `ground.gdshader`: its surface. The colour comes from an aerial photograph, the grain near the eye from four scans that change with slope and green. `scrub` lets domes stand in for bushes too far off to be drawn.
  `below()` gives it `floor.webp` of `tools/landscape/growth.py`: under trees that are drawn, the ground has the colour of the open ground around and not that of their crowns.
  A fifth scan, `litter`, lies there: needles, dead leaves, twigs. Its colour comes from `floor.webp`, where every kind of tree may have its own (`litter` in the plan of the tool). It never shows its tiles, as from place to place another part of the scan lies there. Without it nothing changes.

Along a road of many stretches `own` keeps a land to its part, hills give way to the finer ground that is there (`gives_way`), and [onward](../onward/README.md) sees to both.

[tools/landscape](../../../tools/landscape/README.md) says how to make the files, in order, and shows the whole in use. Checked by `tests/country.py` and `tests/anka_country.gd`.

## Following a road by distance

`profile.gd` reads one section of a measured road at a time. The [converter](../../../tools/landscape/README.md#a-road-sampled-across-its-width) describes the survey, units, limits and offline search. Read the index in survey order. One section is self-contained. An app can open a local file or pass the bytes of a completed download to `decode(bytes)`. Both return a boolean and leave a previous section intact on failure. Use only a trusted survey. The digest detects accidental damage.

```gdscript
const Profile := preload("res://addons/anka_world/landscape/profile.gd")

func deck(path: String, distance_m: float) -> Vector3:
    var part := Profile.new()
    if not part.open(path): return Vector3.INF
    var i := part.interval(distance_m)
    var t := clampf(inverse_lerp(part.s[i], part.s[i + 1], distance_m), 0.0, 1.0)
    return part.points[i].lerp(part.points[i + 1], t)
```

Keep that object for as long as its section is in use. Each section contains **both ends**. The last row of one is the first of the next. Draw spans `[i, i+1]` once per section. When placing props or counting stations, take the last row only on the final section. To express a point from `a` in `b`'s frame add `Vector3(a.base_x - b.base_x, 0.0, a.base_z - b.base_z)`. Subtract the two scalar bases before constructing the vector, so the subtractions retain double precision. A vertical shift, if used, is up to the caller.

- The `id` and bases match the index. `s` holds global distance in metres. `interval(distance_m)` gives the lower row, clamped to valid spans or −1 before loading. `lon` and `lat` are geographic doubles. `points` gives local east, deck height and local south.
- Each row has `flags`, `lanes`, `width`, `shoulder`, `bearing` and `shore`. No known shore gives `is_nan(part.shore[i])`. Use `part.forward(i)` and `part.forward(i).cross(Vector3.UP)` for along and right.
- For offset `j` of row `i` take `k = i * part.offsets.size() + j`. The sample at signed distance `part.offsets[j]` gives `heights[k]`, `colors[k]` (0xRRGGBB), and an ASCII byte `cover[k]`. The deck can lie well above or below this ground. Far samples may overlap on a bend. Cull or stitch such ground in the renderer.
- Each building takes six floats of `buildings` (local east, local south, length, width, bearing, height). The matching pair in `building_lonlat` gives centre longitude and latitude.

For `n` stations, `m` offsets and `b` buildings, the arrays use `n * (54 + 9 * m) + 4 * m + 40 * b` bytes on the usual single-precision Godot build. Opening temporarily needs the compressed file, uncompressed data and some column copies. Uncompressed sections are capped at 8 MiB. Offsets and flags are shared conventions with the converter. The land cover codes and any vertical datum belong to the survey. Checked by `tests/land_profile.py` and `tests/anka_profile.gd`.
