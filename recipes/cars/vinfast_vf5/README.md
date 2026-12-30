# A VinFast VF 5 Plus, and its fleet version, the Herio Green

Built from published sizes and photographs, with no bought or downloaded model. The photographs stay outside the repository.

| File | What |
| --- | --- |
| [photographs.json](photographs.json) | Every picture measured or looked at: title, author, licence, page, and what it was used for |
| `names.py` | A short name for each photograph's file. `SCRATCH` names the folder that holds `photos/files/vf5` |
| `marks.py` | The same corners marked in seven pictures of one car, all by one telephone. Solves the cameras and one lens: `measured/cameras.json`, `measured/points.json` |
| `traces.py` | Some 400 lines read off enlarged crops: seams, window edges, lamps, outlines |
| `lines.py` | The seams that two or more pictures show, in space: `measured/lines.json` |
| `sheets.py` | Six smooth sheets (one band round the car, bonnet, windscreen, roof, rear screen, side windows), each from a small table and then settled on the lines |
| `body.py` | Panels cut along the traces, pressed folds, lamps, wheels, mirrors, trim. `CAR=vinfast_herio` makes the fleet version |
| `export.py` | Traced shade, thinning, `body.glb.bin` and `sheet.json`. `recipe.json` beside it holds sizes, paints, plates and credit |
| `cabin_marks.py`, `cabin_lines.py` | Corners and lines in three photographs from inside, and their cameras: `measured/cabin_*.json` |
| `cabin.py` | The inside, then `cabin.glb.bin` and the sheet's `cabin`, by `tools/vehicles/cabin.py`, `seats.py` and `linings.py`. For the VF 5 alone: the Herio takes it over from there |
| `check.py` | How far the finished car is from the traces, in millimetres, view by view. `see.py` draws sheets over a photograph |

From the repository root, build the Plus before the [Herio](../vinfast_herio). With the saved measurements the
two commands below require no photographs. Leave `SAMPLES` unset for 96 exterior samples and 48 for the cabin.

```sh
export PYTHON=~/car-env/bin/python BLENDER=/path/to/blender
export BASE=~/vf-build/assets/cars/vinfast_vf5
ASSET="$BASE" sh recipes/cars/vinfast_vf5/build.sh ~/vf-build/shop/vf5
ASSET=~/vf-build/assets/cars/vinfast_herio sh recipes/cars/vinfast_herio/build.sh ~/vf-build/shop/herio
```

The VF 5 build includes the silhouette check and both traffic meshes. Run `marks.py` and `lines.py` from this
recipe only when changing the marks or traces. For an early look without lighting, run `body.py`, `export.py draft`
and `cabin.py fast` with `WORK` and `ASSET` set to absolute paths.

## Reflections, rain and wheels

The bonnet ridge eases into the pressed sheet. Rows follow the ridge, shoulder and lower door scoop through the
change of slope. The reflections keep the fitted normals there through both reductions. The final reduction
also keeps the samples above each front wheel, where the shoulder rolls into the wing. As an estimate, the clearcoat
matches the VF 7. The shader uses the 3.6 mm door cut.

The glass fit keeps its perimeter and changes heights by at most 4.83 mm to remove a reverse bend near the upper
corners. The rain chart stops 3 mm inside the pillar trim. The blades start higher to stay on the pane even at rest.
Daylight in the cabin and direct sunlight through its openings both use the visible transmission of each pane.

The mirror shells, stalks and wiper blades have separate end faces. The shared tube builder orients those
faces independently of the sides. Use it for the cabin fittings too, including the ends of the column stalks.

The upper corner of each front post met an inward-facing part of the rain gutter. Keep the post's
seven samples and the gutter's four. Bridge them with nine triangles and preserve this join in the
packed body. `body.py` records the two piece numbers for `export.py` on both the VF 5 and the Herio.

The painted cover and black base used to hide about two thirds of each mirror. Keep the glass
and the driver's camera in place. Roll both halves of the case behind the plane of the glass,
using the same deformation on their common edge. The dark backing 2.5 mm behind the glass
is an estimate. The same cover, backing and door assembly serve the Herio.

`mirror_sight` in `tests/vf_series.py` looks through the assembled cabin from the driver's eye on the
sheet. `vf_series_mirror.driver_view` measures the clear fraction of each mirror along that line of
sight, through the side glass. The test checks both cars. A second check looks straight at the
backing from the mirror's own axis. Both sample the finished mesh at a pitch of 1 mm.

The 17 inch Plus tyre and the 16 inch taxi tyre keep their different bead diameters and tread profiles. Fit both
radially to the shared 322 mm roll radius before placing the wheels. Cutting the bottom flat made the Plus rise and
drop when the wheel turned, and the taxi tyre used to stop short of the road.

Both cars share the floor and the lining behind the front wheel. Size these for the wider 205 mm tyre
turning at the 0.60 radian traffic stop. `wheels.well_wall` allows for the extra angle of the inside wheel
and for the movement of the body on its springs.

The exterior gets a 4 mm return behind each sill. Its estimated height follows the rise of the sill
to the rear. Keep all 72 triangles so the narrow return still meets the floor at both wheel wells.

Both cars also share the plate seats. The nose lay about 12 mm behind the middle of the front plate.
Fit a dark backing here before tracing shade. The plate itself can still be changed in the game, so
keep the backing narrower and lower than either plate format. Its outline and depth are estimates.
Protect the paint around the backing before tracing and again when packing. Taking the first set of
samples away left a few long triangles that carried the dark shadow out into the exposed paint.

## How true it is

- **Published** ([VinFast's brochure](https://shop.vinfastauto.com/on/demandware.static/-/Sites-app_vinfast_vn-Library/default/dw4bdc1518/raisinghands/documents/VF5Brochure.pdf)):
  3.967 x 1.723 x 1.578 m, wheelbase 2.514 m, tyres 205/55 R17 (press). Only the wheelbase was given to the solver. The width came out 21 mm too large and is taken from the
  brochure (`narrow` in `sheets.py`); length and height came out of the photographs: see the numbers in `assets/cars/vinfast_vf5/README.md`.
- **Measured:** seven cameras, median miss 0.8 to 1.4 pixels of a 1920 pixel picture, about 3 mm. Door, bonnet, tailgate and bumper seams, wheel arches, window edges, lamps and
  the tail's strip in space, mostly 1 to 3 pixels off in the pictures that show them; a few ends more. Spoke pattern from a rectified photograph.
- **Read from one direction only, so some 10 to 20 mm uncertain in depth:** the middle of the nose, the grille's depth, the spoiler's middle, the skid plates.
- **By eye:** how far folds stand out, the relief under the headlamps, the inside of the lamps, door handles' depth, the mirrors' rounding, tyre tread.
- **Invented:** underside, wheel wells, brakes, the Herio's roof sign without words.
- **Missing:** the woven pattern of the rear bumper's strip, tyre lettering, the sticker on the glass.

## The cabin

- **Measured** in three photographs of three cars, one of them for driving on the left and turned over: the edges of the dash's top, the bright strip, the vents' knobs, the tablet, the keys, the
  driver's screen, the wheel's middle, the turning knob, the inside mirror. The marks miss by 1.3 to 2.5 pixels in the middle of each picture's list. The scale hangs on the windscreen's lower
  corners and on the wheel, taken to be 37.2 cm across, so a place in the dash may be 1 to 2 cm off.
- **By eye:** the relief of wheel and dash, the console's sides, the door (seen in one photograph), all colours.
- **Guessed:** back doors, bench, boot, floor, pedals, belts, linings, what lies under the dash. The seats are the shared ones, made narrower, with the photographs' stitches but not their exact cut.
- **Missing:** the words on keys, the light switch beside the wheel, the port in the console, the reading lamps' real shape.

Paint colours come from the colour chart in VinFast's brochure; Vinfast Blue, Jet Black and Sunset Orange from photographs, and Jet Black by eye. None is a laboratory value.

The sheets are kept stiff on purpose (`STIFF`, `OWN` in `sheets.py`). Folds are pressed on top (`FOLDS` in `body.py`), and the rear bumper is one skin with its relief in one function (`stern`). Softer sheets met the traces to 0.5 mm instead of 2 and made reflections in dark paint swim.
