# A VinFast Vento S (2022)

Built from published sizes, the four line drawings in VinFast's owner's manual, the brochure of the Vento, and photographs of a real one. Everything needed to build it again is here, except the pictures.

```sh
work=$(mktemp -d)
ATUM_OCCLUSION=cpu ASSET="$work/asset" sh recipes/bikes/vinfast_vento_s/build.sh "$work" near
python3 tests/special_fairings.py "$work/asset" --work "$work"
```

Use the vehicle Python environment and a C compiler. The fleet selects the CPU tracer in
`recipes/fleet.json`. The near build writes the body and sheet without regenerating
the traffic copies. Omit `near` to build all three meshes, with both light copies at the same
tread height as the body. Both builds trace 128 samples per vertex unless `SAMPLES` is set.
Use `fast` in a fresh folder for an unlit preview. Without `ASSET` the build updates `assets/bikes/vinfast_vento_s`.

The near body went from 97,211 to 74,398 triangles. Both rims use 72 angular steps. Rear springs use
12 steps per turn and the stand springs use seven. The two painted pieces of the handlebar keep
their separate finishes and the sill keeps its own thinning setting. The packer checks the reflected
light on the paint separately from the fit of the dark trim. Check the fitted surfaces with the
command above and the outline with `check.py` and the original pictures.

The build keeps the steering assembly in memory while making the rest of the bike.
This avoids a second pass over the cowl, grips, fork and front wheel.

The front lens follows the five-sided frame and bows 10.5 mm at its centre. The tail uses
matching grids for the clear cover and the dark inner panel. Each grid continues around
the sides with the same samples at its edge.

The rear reflector sits 2 mm higher and 1.5 mm farther forward on its bracket.
Its lower lip used to overlap the picture on the 190 × 140 mm plate.

`tools/vehicles/special_lamps.py` joins each rolled edge to every sample on its cover.
The full mesh keeps these rows while thinning the fairings and the second painted sill according
to the change in reflected light. The test compares the packed and fitted surfaces
and checks the lamp edges for gaps and pinholes. It cannot check the fit to a photograph.

| File | What |
| --- | --- |
| [photographs.json](photographs.json) | The pictures: title, maker, licence, page, which model. None of them is in this repository |
| [specs.json](specs.json) | Published sizes and where each stands |
| `marks.py` | The drawings as cameras, 17 corners, the rims as ellipses, and the cameras of four pictures: `measured/cameras.json`, `marks.json` |
| `trace.py` | Follows drawn lines and edges of photographs. Used here to look, not by the build |
| `kit.py` | Cameras, places from pixels, reliefs pressed into a sheet, and `sketch`: the meshes beside a picture within seconds |
| `body.py` | Shield, sills, flanks, the plastic tail, box with its ribs, inside of the shield, footboard |
| `head.py` | What turns with the bar: cowl, five-sided headlamp, dash, grips, mirrors, mudguard, fork, front wheel |
| `rest.py` | Seat, handles, lamps, lettering, footrests, motor and arm, springs, flap, stands, liners |
| `export.py` | Shade, thinning, the file and the sheet. `measured/paints.json` are the colours |
| `check.py` | How far the outline is off, in millimetres: `measured/check.json` |

To measure again put the pictures into a folder under the names in `photographs.json` and name it in `PHOTOS`. The drawings are pages 16 to 19 of the manual, drawn without letters and pointers at 16 pixels a point, both
from the side turned level, and cut as `DRAWN` in `marks.py` says. The build itself needs no picture.

## What the measuring says

- **Which one.** The photographs and the brochure show the Vento of 2021. The manual of the S draws the same frame, panels and wheels. Published sizes differ by 1 mm in width and 1 cm in clearance.
- **The side drawings carry the measure.** They lie 0.67 and 0.95 degrees off level. At 1329 mm between the axles the tyres are 232.0 to 232.7 and 235.6 to 236.4 mm; 90/90-12 and 120/70-12 say 233.4 and 236.4. The drawn length is 1862 to 1863 mm, as published.
- Each side of the scooter is in one large photograph only. Few of its corners have a known distance from the middle, so the rims help: their size, and their width from the tyres', say where the camera stood.
  A first try with the drawn outermost circle taken for single marks was 20 to 30 mm out: what counts is where the ellipse as a whole ends.
- How round the shield is seen from above follows from its lamps, which two drawings show: x and z of their upper edge.
- `check.py` compares outlines and closes slits narrower than 2.3 cm in both. It says nothing about the middle of a panel. How far flank and sill bulge is known to 5 to 10 mm, from one photograph on each side.

## Moving clearances

The exporter recovers the two semiaxes of each tyre crown from the curved tread before thinning it. The fleet uses these measurements to place both tyres on the road as the scooter leans and steers. The full body, the stand and both riders share that adjustment. The light copies keep the fork straight.

`tests/special_fairings.py` checks the measured profile between inner and outer bounds for every wheel rotation. Run `godot --headless --script tests/special_contact.gd -- ASSET` from the repository root to check a built folder on a bend, at the kerb and at the changes of detail.

The rear tyre was cutting through the centre of two solid shapes. The arm bracket now has two cheeks and a web ahead of the tyre. The box under the seat has a circular recess between the original side profiles. The rear mudguard keeps its original edges and has 5 mm more crown.

The game allows 20 mm of body travel at an axle. This is an estimate for the model, based on the space to the sprung parts and the rolling tread. The fork angle and wheel sizes are unchanged.

The test in `tests/special_fairings.py` samples 13 steering angles through full lock, pitch and heave at their game limits, and the stand at three positions. It checks every triangle against the tyre through a full revolution. A negative gap needs inspection because the envelope fills the tread grooves.

Add `--dense` for a release check with 25 steering angles, five stand positions and 15 body poses.
