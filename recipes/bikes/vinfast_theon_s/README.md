# A VinFast Theon S (2022)

Built from published sizes, the four line drawings in VinFast's owner's manual, its flyer and brochure, and seven photographs of a real one. Everything needed to build it again is here, except the pictures.

```sh
work=$(mktemp -d)
ATUM_OCCLUSION=cpu ASSET="$work/asset" sh recipes/bikes/vinfast_theon_s/build.sh "$work" near
python3 tests/special_fairings.py "$work/asset" --work "$work"
```

Use the vehicle Python environment and a C compiler. The fleet selects the CPU tracer in
`recipes/fleet.json`. The near build writes the body and sheet without regenerating
the traffic copies. Omit `near` to build all three meshes, with both light copies at the same
tread height as the body. Both builds trace 128 samples per vertex unless `SAMPLES` is set.
Use `fast` in a fresh folder for an unlit preview. Without `ASSET` the build updates `assets/bikes/vinfast_theon_s`.

The near body went from 100,208 to 82,648 triangles. Both rims use 72 angular steps. Rear springs
use 12 steps per turn and the stand springs use seven. The chain still has its band and individual
marks. The gloss centre and moving cowl retain their tighter control of reflected light. The packer
checks the reflected light on the paint separately from the fit of the dark trim. Check the fitted
surfaces with the command above and the outline with `check.py` and the original pictures.

The build keeps the steering assembly in memory while making the rest of the bike.
This avoids a second pass over the cowl, grips, fork and front wheel.

The lamp cluster is fixed to the frame. The covers follow the thin running lights, circular
projectors, turn indicators and curved tail panel, including their inward corners.

`tools/vehicles/special_lamps.py` joins each rolled edge to every sample on its cover.
The full mesh keeps these rows while thinning the fairings and the gloss-black centre panel according
to the change in reflected light. The test compares the packed and fitted surfaces
and checks the lamp edges for gaps and pinholes. It cannot check the fit to a photograph.

| File | What |
| --- | --- |
| [photographs.json](photographs.json) | The pictures: title, maker, licence, page, which model. None of them is in this repository |
| [specs.json](specs.json) | Published sizes and where each stands |
| `marks.py` | The drawings as cameras, 20 corners, and the cameras of eleven pictures: `measured/cameras.json`, `marks.json` |
| `trace.py`, `lines.py` | Edges followed in the drawings and in one photograph, and put together in space: `measured/lines.json`. They showed how wide the flank and the long cover are; `body.py` has the lines as numbers |
| `kit.py` | Cameras, places from pixels, reliefs pressed into a sheet, and `sketch`: the meshes beside a picture within seconds |
| `body.py` | Painted panels, the long covers, the gloss black middle with its strips of light, the mouldings and the footboard |
| `head.py` | What turns with the bar: cowl, small screen, dash, grips, mirrors, mudguard, fork, front wheel. `cast_wheel` and `brake_disc` serve both wheels |
| `rest.py` | Seat, carrier, lamps, lettering, footrests, chain, arm, springs, hugger, fender, stands, liners |
| `export.py` | Shade, thinning, the file and the sheet. `measured/paints.json` are the colours |
| `check.py` | How far the outline is off, in millimetres: `measured/check.json` |

To measure again put the pictures into a folder under the names in `photographs.json` and name it in `PHOTOS`. The drawings are pages 17 to 20 of the manual, drawn without letters and pointers at 16 pixels a point, both
from the side turned level, and cut as `DRAWN` in `marks.py` says. The build itself needs no picture.

## What the measuring says

- **Which one.** The photographs show the Theon of 2021. The manual of the S draws the same frame, panels and wheels; the S has a green letter more and, by the brochure, the same paints. Its drawing has two lines of lettering fewer to compare, so small differences would not show.
- **The side drawings carry the measure.** They lie 0.99 degrees off level. At 1350 mm between the axles the tyres are 279 and 296 mm, where 100/80-16 and 120/80-16 say 283 and 299; the model has what is drawn. Width over the grips 690, as published; top of the screen 1145 (published 1150).
- Corners miss by 1 to 5 mm in the middle in each picture. A marked corner can be wrong by itself: three single ones lie 10 to 35 mm out and were outvoted.
- The picture straight from behind has only corners near the middle, and slipped 20 degrees aside when it was solved with the others. Solved last, from places right and left at one height, it stands straight and gives the widths of flank, carrier, covers and springs.
- `check.py` compares outlines, closes slits narrower than 1.7 cm in both (on the left 3 mm), and says nothing about the middle of a panel. How far flank and shield bulge between their lines is known to about 5 mm.

## Moving clearances

The exporter recovers the two semiaxes of each tyre crown from the curved tread before thinning it. The fleet uses these measurements to place both tyres on the road as the scooter leans and steers. The full body, the stand and both riders share that adjustment. The light copies keep the fork straight.

`tests/special_fairings.py` checks the measured profile between inner and outer bounds for every wheel rotation. Run `godot --headless --script tests/special_contact.gd -- ASSET` from the repository root to check a built folder on a bend, at the kerb and at the changes of detail.

The crossbar on the centre stand sat inside the rolling tread. It now meets the same legs 25 mm farther forward. The inner mudguard keeps its original edges and has 3 mm more crown.

The game allows 20 mm of body travel at an axle. This is an estimate for the model, based on the space to the sprung parts and the rolling tread. The fork angle and wheel sizes are unchanged.

The test in `tests/special_fairings.py` samples 13 steering angles through full lock, pitch and heave at their game limits, and the stand at three positions. It checks every triangle against the tyre through a full revolution. A negative gap needs inspection because the envelope fills the tread grooves.

Add `--dense` for a release check with 25 steering angles, five stand positions and 15 body poses.
