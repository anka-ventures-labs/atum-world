# A VinFast Minio Green (Vietnam, on sale since 2025)

A two-door electric car of 3.09 m, small taxi and first car. Built from published sizes and six photographs with solved cameras: one cyan taxi in a street of Hanoi, one black car on a show stand.
No bought or downloaded model. [photographs.json](photographs.json) lists them. They are in no repository and no build.

| File | What |
| --- | --- |
| `measure/marks.py` | Corners clicked in the photographs. Cameras and corners solved together: `measured/cameras.json`, `points.json` |
| `measure/traces.py`, `lines.py`, `firm.py` | Seams, edges and outlines clicked roughly, pulled onto the real edge and solved in space: `measured/traces.json`, `lines.json`. `firm.py` draws again, on simple surfaces, the lines whose depth the photographs do not hold |
| `measure/bow.py` | The nose as one bow, fitted to its outline in four photographs. Prints the numbers in `firm.py` |
| `shape.py` | The large surfaces, by `tools/vehicles/relief.py`: hull all round with the black tail, bonnet, windscreen, roof |
| `body.py`, then `trim.py` | Panels, glass, tail with its lamps. Then the front's black band, bumpers, sills, mirrors, wheels, underside, and the taxi's shapes |
| `export.py`, `measure/look.py`, `specs.json`, `build.sh` | As for the [Limo Green](../vinfast_limo) |

```sh
PYTHON=~/car-env/bin/python ATUM_OCCLUSION=cpu SAMPLES=128 sh recipes/cars/vinfast_minio/build.sh ~/minio-build
```

The cyan taxi is made by [vinfast_minio_taxi](../vinfast_minio_taxi) after every new build.

| | Published | Built |
| --- | --- | --- |
| Length | 3.090 m | 3.090 m, over the lower edges of the bumpers |
| Width without mirrors | 1.496 m | 1.498 m |
| Height | 1.625 m, others up to 1.663 m | 1.623 m with the aerial |
| Wheelbase | 2.065 m | 2.065 m, set |
| Tyres | 155/65 R13 | the same |

## How true it is

Fewer and worse photographs than for the other cars, and it shows.

- Side, windows, rear lamp and tail: seams and edges mostly 1 to 5 mm off in the photographs of the taxi. Marks: median miss 1 to 4 mm.
- The hull passes its points by 2.8 mm in the median. It could follow them closer, but then doors and tail mirror what each one is off by. Seen in the photographs, 52 traced seams miss by 2.6 mm in the median; before the hull was made stiffer it was 2.0. The worst tenth misses by 15 mm, as before.
- **The two side views of the show car do not agree with the rest** at the door's front seam (2.5 cm) and beside the bonnet (up to 9 cm). Why is not known. Both seams follow the taxi's photograph and the head-on one.
- The front is seen whole in one photograph only, taken at 3 m. Its depth is good to 2 or 3 cm.
- A ribbon hid part of the front bumper. The pattern of its slots was read off that photograph, brightened: columns on both sides and the rows below are seen, those behind the ribbon are filled in. Which parts of the nose are black on a coloured car comes from a poster.
- **By eye:** depth of lamps, handles and recesses, the hollow in the door (its place is measured). **Colours:** Jet Black compared with the show car, yellow from that poster, the others from this maker's other cars.
- **Invented:** underside, wheel wells, what is behind the glass. The name on the tail is in plain strokes, not in the maker's letters.

## Fitting the ends

The old 1.546 m width included both mirror arms. The painted shell already spans
1.498 m over its front arches. `export.py` measures the painted panels and fixed
body trim, excluding door-mounted mirror parts. The shell keeps its measured width.

The lower bumper lips took the length to 3.1235 m. [overhang.py](overhang.py)
fits the [published length](specs.json) after fitting panels, arches and trim.
We tried several divisions of the 33.5 mm surplus. The selected fit draws the nose
in 26 mm and the tail in 7.5 mm, with a smooth transition from 1.350 to 1.560 m
from the axle midpoint. It moves the plate and light stations with the panels.
The taxi uses the same fit. The wheel pivots, door hinges and seat stay fixed.

The [checks](../../../tests/common_cars.py) use the saved camera solutions and
11 traces of the front, bonnet, tail and rear bumper in views k3, k5, k6 and g3.
As in the hull fit, omit the first and last three points of each trace. Compare
36 tangent planes per trace with the outermost body vertices in 30 mm strips.
These are checks against the fitting data. The views disagree, particularly g3
at the front. Improving the four-view fit still leaves local errors.

Fit the registration carriers after the overhang correction. At that point
the short rear plate still met the bumper lip. The front and rear plate poses
allow a further 3 mm and 4 mm respectively for the formed bumper and both
plate formats. The carrier dimensions and these allowances are estimates.

See the [common exterior workflow](../../../tools/vehicles/common_cars.md) for
the glass, creases, parked wiper and checks on the assembled taxi.
