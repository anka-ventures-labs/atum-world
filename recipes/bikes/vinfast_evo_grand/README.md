# A VinFast Evo Grand (2025)

Built from published sizes, the four line drawings in VinFast's owner's manual, its advertising pictures, and photographs of the real one. Everything needed to build it again is here, except the pictures.

```sh
work=$(mktemp -d)
ATUM_OCCLUSION=cpu ASSET="$work/asset" sh recipes/bikes/vinfast_evo_grand/build.sh "$work" near
python3 tests/special_fairings.py "$work/asset" --work "$work"
```

Use the vehicle Python environment and a C compiler. The fleet selects the CPU tracer in
`recipes/fleet.json`. The near build writes the body and sheet without regenerating
the traffic copies. Omit `near` to build all three meshes, with both light copies at the same
tread height as the body. Both builds trace 128 samples per vertex unless `SAMPLES` is set.
Use `fast` in a fresh folder for an unlit preview. Without `ASSET` the build updates `assets/bikes/vinfast_evo_grand`.

The near body went from 90,125 to 74,215 triangles. Both rims use 72 angular steps. The rear coils
use 12 steps per turn and the stand springs use seven. The plate holder has a 0.6 mm error setting.
The round mirror housings and the brake levers keep their finer settings, as their edges are close
to the rider. The packer checks the reflected light on the paint separately from the fit of the dark
trim. Check the fitted surfaces with the command above and the outline with `check.py` and the
original pictures.

The build keeps the steering assembly in memory while making the rest of the bike.
This avoids a second pass over the cowl, grips, fork and front wheel.

The 125.2 mm headlamp is a half ellipsoid with a 28.5 mm rise. Equal angular intervals keep
the rows close together near the rim. A single vertex closes the centre.

The 3 mm metal plate sits against the backing. Its centre is 3 mm inboard of
the measured position, leaving 1 mm to the backing. The picture sits 2 mm
towards the viewer from the plate centre.

`tools/vehicles/special_lamps.py` joins each rolled edge to every sample on its cover.
The full mesh keeps these rows while thinning the fairings according
to the change in reflected light. The test compares the packed and fitted surfaces
and checks the lamp edges for gaps and pinholes. It cannot check the fit to a photograph.

| File | What |
| --- | --- |
| [photographs.json](photographs.json) | The pictures: title, maker, licence, page. None of them is in this repository |
| [specs.json](specs.json) | Published sizes and where each stands |
| `marks.py` | The drawings as cameras, 18 corners, and the cameras of five pictures: `measured/cameras.json`, `marks.json` |
| `trace.py` | Follows a drawn line, or the strongest edge of a photograph, between named places, and puts such traces together in space |
| `lines.py` | Nine edges: height and place along the scooter from the side drawing, distance from the middle from photographs: `measured/lines.json` |
| `kit.py` | Cameras, places from pixels, reliefs pressed into a sheet, and `sketch`: the meshes beside a picture within seconds |
| `body.py` | Painted panels, the black ones under them, the dark mouldings and the footboard |
| `head.py` | What turns with the bar: cowl, lamp, dash, grips, mirrors, mudguard, fork, front wheel |
| `rest.py` | Seat, rail, lamps, lettering, footrests, motor wheel, arm covers, springs, flap, stands, liners |
| `export.py` | Shade, thinning, the file and the sheet. `measured/paints.json` are the colours, `measured/logo.json` the outlines of the lettering |
| `check.py` | How far the outline is off, in millimetres: `measured/check.json` |

To measure again put the pictures into a folder under the names in `photographs.json` and name it in `PHOTOS`. The drawings are pages 16 to 18 of the manual, drawn without letters and pointers at 16 pixels a point, both
from the side turned level, and cut as `DRAWN` in `marks.py` says. The build itself needs no picture.

## What the measuring says

- **The side drawings carry the measure.** Both lie 1.18 degrees off level. Turned back and set to 1295 mm between the axles, the tyres are 233.3 and 233.7 mm in them, where 90/90-12 says 233.4. Cowl 1.129 (published 1.133), seat 0.765 to 0.778 (0.770).
  They are 1.836 long where 1.856 is published: they have no number plate.
- The drawing from the front has another scale, 6.47 mm a point, from heights that the side shows too. The grips then are 679 mm wide, between the 675 and 683 that VinFast prints.
- The one from the rider's place looks down by some 19 degrees. It was used for widths, and its places were put back onto the cowl along that sight.
- Corners miss by 2 mm in the middle in every picture. The picture from behind has few that the others share. With its lens axis free it was 15 mm out at the tail; held in the middle it agrees to 4 mm.
- How round the shield is seen from above follows from the front edge of its lamps, which both drawings show: a parabola, to within a few percent all along the edge.
- `check.py` compares outlines. It says nothing about the middle of a panel. How far the flank bulges is known to about 5 mm, from two silhouettes.

## Moving clearances

The exporter recovers the two semiaxes of each tyre crown from the curved tread before thinning it. The fleet uses these measurements to place both tyres on the road as the scooter leans and steers. The full body, the stand and both riders share that adjustment. The light copies keep the fork straight.

`tests/special_fairings.py` checks the measured profile between inner and outer bounds for every wheel rotation. Run `godot --headless --script tests/special_contact.gd -- ASSET` from the repository root to check a built folder on a bend, at the kerb and at the changes of detail.

The plate holder rides with the frame. Its lower edge sets the travel limit. The footboard and the box under the seat have dark strips behind their joints to keep daylight out.

The game allows 25 mm of body travel at an axle. This is an estimate for the model, based on the space to the sprung parts and the rolling tread. The fork angle and wheel sizes are unchanged.

The test in `tests/special_fairings.py` samples 13 steering angles through full lock, pitch and heave at their game limits, and the stand at three positions. It checks every triangle against the tyre through a full revolution. A negative gap needs inspection because the envelope fills the tread grooves.
It also looks for daylight through the joint between the footboard and the seat box from both sides.

Add `--dense` for a release check with 25 steering angles, five stand positions and 15 body poses.
