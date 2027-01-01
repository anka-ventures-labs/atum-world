# A Hyundai Grand i10 (hatchback, face of 2013 to 2017)

The small car that Hanoi's own street photographs show most often beside the VinFasts. Built from published sizes and nine photographs with solved cameras: a silver and a white car in streets of Vietnam, three others elsewhere, all with the same body.
No bought or downloaded model: none under an open licence could be found and opened. [photographs.json](photographs.json) lists the pictures. They are in no repository and no build.

| File | What |
| --- | --- |
| `measure/marks.py` | Corners clicked in the photographs. Cameras and corners solved together: `measured/cameras.json`, `points.json` |
| `measure/traces.py`, `lines.py` | Seams, edges and outlines clicked roughly, pulled onto the real edge and solved in space: `measured/traces.json`, `lines.json` |
| `shape.py` | The large surfaces, by `tools/vehicles/relief.py`: hull all round with the tailgate, the rear bumper, bonnet, windscreen, roof with its spoiler |
| `body.py`, then `trim.py` | Panels, glass, lamps, grille. Then arches, mirrors, the maker's sign, the name, wipers, wheels, underside |
| `export.py`, `measure/look.py`, `specs.json`, `build.sh` | As for the [Limo Green](../vinfast_limo) |

```sh
PYTHON=~/car-env/bin/python ATUM_OCCLUSION=cpu SAMPLES=128 sh recipes/cars/hyundai_grand_i10/build.sh ~/i10-build
```

| | Published | Built | Difference |
| --- | --- | --- | --- |
| Length | 3.765 m | 3.749 m | -16 mm |
| Width without mirrors | 1.660 m | 1.658 m | -2 mm |
| Height | 1.520 m | 1.518 m, the aerial's rod not counted | -2 mm |
| Wheelbase | 2.425 m | 2.425 m, set | 0 |
| Track | 1.479 and 1.493 m | 1.478 and 1.489 m | -1 and -4 mm |
| Tyres | 165/65 R14 | the same | |

## How true it is

- Marks: median miss 1.4 to 3.8 mm in the nine photographs. Lines: mostly 1 to 5 mm, the sill's lower edge up to 10 mm.
- The hull passes its points by 2.4 mm in the median. It could follow them closer, but then doors and tail mirror what each one is off by. Seen in the photographs, 129 traced seams miss by 1.8 mm in the median and by 6 mm in the worst tenth; before the hull was made stiffer it was 1.7 and 5.4.
- **The bonnet's crown** is known from one outline and good to a centimetre or two; the ridge from the pillar to the lamp is known in place, not in height.
- **The roof's middle behind the aerial and the spoiler** are seen very flat. The spoiler's edge is laid on an even bow whose middle the side view and the brake lamp's place put at 1.45 m behind the car's middle, to 2 or 3 cm; the roof falls evenly to it, and the seam before it is laid straight across.
- **The rear bumper** is one smooth skin held by few lines: its upper and lower edge, its seam, the arch and the outline for its widest line. The plate's recess and the scoops round the reflectors have their place from the photographs and their depth, 15 and 10 mm, by eye. Bumper and spoiler are drawn evenly and kept out of the thinning (`held` in `tools/vehicles/pack.py`), which broke the light on them into streaks.
- **By eye:** depth of lamps, handles and recesses, the door's crease and hollow (their places are measured), all colours. The names of the colours are those of Indian dealers' lists; whether Vietnam's were called the same is not checked.
- **The sign** is drawn after the photographs, the name on the tailgate in even strokes.
- **Invented:** underside, wheel wells, what is behind the glass.
- Width over the mirrors is not published; the model's is by eye.

## Surface checks

The doors keep the original protected edge samples as well as the broad areas
that reflect the street. The pressed line tapers in height along its own path.
The ceramic opening rounds at the centre of the windscreen. The outer frame
stays in the survey fit.

The chrome door pulls follow both edges of the traced handles in view a2.
Each closed bar now returns into the cup at both feet, leaving finger space in
the middle. Its outer face rises 13 mm over the fitted panel by eye.

The front arch liner retains a 3 mm radial inset without taper. Preserve
its crown and the closure behind the wing when simplifying the body.
This raised clearance in the dense steering test from 1.5 mm to 10.5 mm
at the standard suspension setting. The radial allowance and the backing
for the recessed rear registration plate are estimates.

The 6.4 mm whip can disappear in the traffic wrap. Keep its two endpoints
in the work file `body.json`. [traffic.py](traffic.py) uses the same tip and
lean for a closed triangular section with the same perimeter. It samples the
traced shade from the close part and extends the base 59 mm under the socket.
That allowance is a modelling estimate. Each distance budget includes the
eight triangles of this part.

See the [common exterior workflow](../../../tools/vehicles/common_cars.md)
for the build settings, estimates and tests on the released meshes.
