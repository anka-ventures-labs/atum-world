# VinFast VF 8 Plus, first generation (2022 to 2025)

The outside of the car that is met all over Hanoi, measured from nine photographs and six pictures of VinFast's own emergency response guide. No
bought or downloaded model. The second generation of 2026 is another car, 11 cm shorter between the axles: its pictures were left out. So were the show
cars of June 2022 in the United States, except for a look at details.

| File | What |
| --- | --- |
| [photographs.json](photographs.json) | Which pictures were measured, which only looked at, which left out and why. None of them is in the repository or a build |
| [measured/](measured) | `marks.json` corners marked in the pictures, `cameras.json` and `points.json` the solved cameras and corners, `traces.json` lines read off the pictures, `lines.json` those lines in space, `paints.json` colours, `wheel.json` the wheel's bright faces, `cabin.json` marks and cameras of the inside |
| `measure/` | `marks0.py`, `ba.py`: marks and cameras. `traces.py`, `lines.py`: lines. `outline.py`: the finished car against VinFast's drawings. `cabcam.py`: the inside photographs. `rimtrace.py`: the wheel's pattern |
| `sheets.py`, `body.py`, `export.py` | The large surfaces; panels, glass, lamps, trim and wheels; traced shade and the files the game reads |
| `cabin.py` | Dash, screen, vents, wheel, console and doors, with the seats and linings of `tools/vehicles` |
| `glance.py`, `look.py` | A quick look without a graphics program, and `tools/vehicles/look.py` for cropped pictures |

```sh
PYTHON=~/car-env/bin/python BLENDER=/path/to/blender sh recipes/cars/vinfast_vf8/build.sh ~/vf8-build
```

The exporter checks `recipe.json` without changing this source tree. If the metadata or paint order changed, review `WORK/recipe.json.new` before updating the recipe.

The scripts in `measure/` run from inside that folder, in the order `marks0`, `ba`, `traces`, `lines`; the pictures themselves are needed only to read new marks and for `outline.py`.

`ba.py` differs from `photos.solve` in two things: the lens axis may lie off the middle of a cropped picture, and a drawing without perspective is a camera 600 m away.
`sheets.Net` is a skin over measured lines that runs round a corner and keeps folds; a second car with folded ends would move it to `tools/vehicles`.
Its rails are fair curves with few knots, or every click that wanders shows as a dent. `sheets.Field` is the flank as a height over the side view, stiff along the car, with one soft
hinge along the belt line. Stripes mirrored in the sheets (`recipes/cars/vinfast_vf7/zeb.py`) showed what to change.

## Reflections, rain and wheels

Rows follow the bonnet's pair of raised lines and the two folds down the doors. They fan out to 32 mm on either side
before the usual grid takes over. This keeps the light from breaking up near the folds without filling the whole body
with those small triangles. The 3.8 mm gap follows the door cut. The VF 7 clearcoat is an estimate for this car.

The measured ridge and shelf under each headlamp carry ten rows of points on either side. Open the grid to
10.5 mm between those bends. Keep the normals through both reductions in the band of paint below the lamps.
The test in `tests/vf_series.py` checks the reflection from 42 degrees across the bumper.

Carry the outside samples above each front wheel through both reductions. In the right wing,
leaving a long triangle across the shallow turn produced a 0.15 degree reflection kink near
936 mm off the ground. The test samples this shoulder and the corresponding left one in 2 mm
steps. The painted sheet carries this curve across the wing.

The black covers on the B and C pillars follow the window curvature. Keep the outward samples
on both halves of the B pillar and at the quarter glass through both reductions. Long triangles
running back into the door cut had pulled the reflected light into sharp wedges. The side check
uses a 2 mm grid along the sloping cuts between the measured belt and roof marks.

The windscreen's side profile, taken alone, dipped in and out. Keep the fitted edges and give the central glass a
slight crown, moving the interior in height by at most 14.46 mm. Its 41 by 17 rain chart leaves 4 mm at each
pillar. The estimated transmission of the roof, side panes and screens also sets the cabin light and sun openings.

The mirror shells, arms and the blades follow their existing centre lines. Each end cap faces out
independently of the tube wall. This also applies to the stalks and the controls inside.

About half of each mirror was behind the housing. Use the existing bezel as the seat for the
glass. Roll both halves of the cover behind the optical plane, preserving their common edge.
Recover the original centres of the ten-point indicator sections and fit the strip to the
outside of the new cover. The depth of this return is estimated. The driver's camera stays put.

The tyres keep their full circular section through every rotation. The 4 mm of suspension preload at the hubs is
intentional. Follow the open edge of each arch when making its lip. Closing that path used to leave a bar of
cladding across the tyre below the hub. The return under the sill now ends at the sill itself. The inner
lining and floor allow for the 245 mm front tyre turning at the 0.60 radian traffic stop.
At the rear, an estimated 4 mm wall follows the last 86 mm of the sill up to the wheel well.
Without this return, daylight showed through the trim at a shallow angle.
The front tyre nearly touched the underside of the bumper while turning with the suspension
compressed. Ease the inner ends of the two bumper returns by up to 12 mm before the first
reduction. Leave the visible outlines alone.

The front and rear plates had about 14 and 34 mm of empty space behind their centres. Add dark
backings fitted to those recesses before tracing shade. Their outline is an estimate. The bumpers
still set the length, and the original plate positions and rearward tilt remain in the sheet.

Leave `SAMPLES` unset for 96 exterior and 48 cabin samples. `ASSET` may name an absolute output
folder for the body, cabin and both traffic meshes.

## How true it is

- **Published:** length 4.750, width 1.934, height 1.667, wheelbase 2.950 m
  ([VinFast's data sheet of 2022](https://shop.vinfastauto.com/on/demandware.static/-/Sites-app_vinfast_vn-Library/default/dw8555d004/raisinghands/documents/220922_VF%208%20TSKT_VI.pdf), read through a
  search extract), tyres 245/45 R20 ([Thanh Nien](https://thanhnien.vn/khac-biet-do-hoan-thien-vinfast-vf8-dau-tien-den-tay-khach-viet-1851498741.htm)). Only the wheelbase and the tyres went into the measuring.
- **Measured:** 112 corners in 15 pictures, median miss 2 to 5 mm in each. 30 lines in space, most of them 2 to 7 mm from their traces.
- **Checked:** see the numbers of `outline.py` in the asset's README.
- **Weak:** the lower edge of the nose, how far the lamps' glass stands out, the height of the folds in doors and bonnet (their places are traced, their height is judged), the belt line's ends.
- **Estimated:** the track (1.660 m), paint colours beside a white number plate under daylight, what the lamps look like inside.
- **Cabin, measured:** 49 marks in six inside photographs, tied to the body by one from outside that shows screen and wheel through the windscreen. Most miss by 1 to 8 pixels,
  a few by 20 to 37, about a centimetre. The body's pillars and belt line fall on those in the photographs within 3 to 4 cm. The seats stand where two photographs show them, 5 cm further back.
- **Cabin, by eye:** the doors' linings, the console's inside, every colour. **Invented:** floor, pillars, headliner, boot, the back seat's exact shape.
- **Wheels:** traced in one photograph taken face on, turned onto itself five times so that reflections cancel.
- **Invented:** the underside, wheel wells, brake discs and calipers, where the wipers rest. The tyres carry their size alone. Roof rails and side steps of VinFast's pictures are extras that the cars seen in Hanoi do not wear.
