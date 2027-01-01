# Horses, mule and ox

Five rigged, tacked animals in metres, Y up, facing `-Z`, soles at `Y = 0`, read by [horses](../../../addons/anka_world/horses/README.md).

```gdscript
const Horse := preload("res://addons/anka_world/horses/horse.gd")
var h := Horse.create("courier", 7) # loads res://assets/horses/stock/courier.glb.bin
```

| Kind | Withers (m) | Length (m) | Saddle (m) | Source |
| --- | ---: | ---: | ---: | --- |
| `pony` | 1.25 | 1.99 | 1.31 | Measured height range (Guizhou/Mongolian ponies); proportions estimated |
| `courier` | 1.42 | 2.14 | 1.49 | Proportions estimated from riding horse scan |
| `war` | 1.50 | 2.21 | 1.55 | Proportions estimated from riding horse scan |
| `mule` | 1.35 | 2.08 | 1.41 | Proportions estimated (ears, narrow hooves, thin mane) |
| `ox` | 1.28 | 2.01 | 1.28 | Proportions estimated from cow scan with generated horns and yoke |

- Files carry `.glb.bin` and `.png.bin` suffixes so `assets/.gdignore` keeps them unimported; `horse.gd` loads them through `GLTFDocument.append_from_buffer` and `Image.load_png_from_buffer`.
- Built by [tools/horses](../../../tools/horses/README.md). Both source models are **CC BY 4.0**: show the credits in [CREDITS.md](CREDITS.md).
- Limits: one LOD mesh per surface (`hide`, `hair`, `tack`, ~14,000–27,000 triangles total per kind); tack style is historical wooden-tree saddle and yoke, not modern English/Western gear.
