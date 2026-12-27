# A VinFast VF 7 Plus, Vietnam, left-hand drive

Built from 16 photographs with solved cameras, VinFast's published sizes and its brochure of 10 April 2026. Pictures stay outside git.
`photographs.json` lists them with makers, licences and pages.

| File | What |
| --- | --- |
| `measured/marks.json`, `cameras.json`, `points.json` | The same corners marked in the photographs, each camera, each corner in space |
| `measured/traces.json`, `lines3.json`, `outlines.json` | Seams, lamps and glass edges as traced, the same in space, outlines against the background |
| `measured/cabin.json`, `paints.json` | Two inside cameras and what they fix; colours |
| `measure/` | The scripts that made these: marks (`mont.py`, `fixd.py`), cameras (`ba.py`), traces (`trace.py`, `t_*.py`), lines (`space.py`), the cabin's cameras (`cabcam.py`), the leans (`leans.py`) |
| `band.py`, `skins.py`, `flatmap.py` | The large sheets: wall round the car, bonnet, windscreen, roof, side glass; creases, from `measured/leans.json` |
| `body.py` | Panels, lamps, glass, trim, wheels |
| `dash.py`, `steering.py`, `seats.py`, `tub.py`, `lines_cab.py` | The cabin, hung on the body's glass lines |
| `layout.json`, `pipeline.json` | Running gear, proportion stations, stage inputs and budgets |
| `export.py`, `cabexport.py`, `build.sh` | Traced light, the GLB files, the sheet. `fast` skips lighting |
| `check.py`, `quick.py`, `quickcab.py`, `looks.py` | Outline misses in millimetres; pictures beside the photographs, with and without the engine |

`ras.c` is what `quick.py` draws with: `cc -O2 -shared -fPIC -o ras.so ras.c -lm`. Scripts look for the photographs in the folder named at the head of `crop.py`.

## Rebuild and inspect

Use the [shared vehicle workflow](../../../tools/vehicles/PIPELINE.md) from the root. Keep WORK private
and use the same folder for successive builds. The full build needs Blender Cycles, a C compiler and the
cabin fabric scans from `assets/cars/model_y/scans`. The following commands never install into the game.

```sh
recipe=recipes/cars/vinfast_vf7
work=/tmp/vf7
python3 -m tools.vehicles.build "$recipe" "$work" layout
python3 -m tools.vehicles.build "$recipe" "$work" preview
SAMPLES=32 python3 -m tools.vehicles.build "$recipe" "$work" release
python3 tests/vf7.py "$work/release/vinfast_vf7"
```

Open `/tmp/vf7/layout/vinfast_vf7/index.html` for an offline proportion study. The profile uses a nominal
1.60 m envelope. The running gear and steering limit also drive production. The detailed panels use
the underlying measurements, independent of the rough station heights. The driver checks the raw
outline before lighting and tests the saved mesh after packing.

The original `sh recipes/cars/vinfast_vf7/build.sh WORK [layout|fast|kept]` wrapper remains available.
With `fast`, WORK/preview is the default. Without a mode, or with `kept`, the wrapper installs into
the repository. Set ASSET to install in an alternate folder. The wrapper now verifies caches in all
modes. Blender defaults are 128 exterior and 112 interior samples. The checked-in car uses SAMPLES=32.
Allow several GB of memory. See the timing notes below.

## From the hubs to the export

1. Start with the published 2.840 m wheelbase and 245/45 R20 tyres. The four hub marks must agree in height and
   station within 5 mm. The 1.604 m track, 358 mm loaded axle height, 440 mm arch radius and rim width are estimates.
2. Form the tray and liners around the wheel envelopes. At an estimated 0.63 radians of inside lock the front
   inner wall allows another 15 mm. The floor and liners represent the visible underside. Hidden structural
   members, suspension kinematics and battery internals are outside the model.
3. Fit the wall, bonnet, glass and roof from the existing measured lines. Cut the roof channel through the
   hatch seam. Round and inset the whole glass opening before mirroring the halves. Sample the seal at most
   15 mm apart before mapping it back to the roof. The black ceramic border and seal widths are estimates.
   A side outline gives the highest point at each station but leaves the height between the rails uncertain.
   Sample that height on the first fit. Fit again with fewer crosswise control points and 18 soft sections
   spaced 80 mm apart. Their parabolic guides fall 10 mm at 400 mm from the centre. This curvature is an
   estimate. The guides share weight with the photo evidence, so the resulting sections vary. Follow both
   fitted edges for the windscreen seal and turn its ends back under the rails beside the A-pillars.
4. Build the front projector as a recess, bezel, reflector and curved optic. Faces and surrounds use traces
   from g4, g5 and far. The g7 wheel casting has five bolt pockets. Internal depths and material response are
   visual estimates. The cabin retains the measured layout and fits to the regenerated glass edges.
5. Check the export. The roof test samples 11,390 points 10 mm apart and checks the backing within 30 mm and cabin trim within 60 mm.
   Compare the glass centre to the height 400 mm either side at 134 stations. Check both upper windscreen
   corners with the doors shut and cabin absent, every 1 mm across and 2 mm along the car. Also check the
   four outer sidewalls point away from the hubs before evaluating the appearance of the rubber.
   The head-on projector test samples every 2 mm and requires more than 80% of each beam to be visible.
   `godot --headless --path . --script tests/vf7.gd` also checks the running car at 13 steering inputs.
   It measures actual tyre vertices against the inner walls at normal ride height. The box swept in step 2
   includes the empty space at the rounded shoulder, so its prediction is conservative.
   The shoulder check compares neighbouring heights in 51 cross sections a side at 1 mm spacing across
   the bonnet and wing. A stiffer early fit left a visible dark step of 35 mm. Keep it below 15 mm.
   The packed version measures 9.9 and 9.5 mm. The previous benchmark measured 8.4 and 9.5 mm.
   Thin creases and panel boundaries are included. A reflected stripe is still worth checking.
6. The first prototype went to 3,097 triangles in the distance. Its middle copy stayed byte-identical
   when `--far-limit .00065` brought its far copy down to 2,499. This recipe keeps that limit. Individual facets
   move slightly more at the far distance. Keep checking coverage of both lamps at each distance.
   Repeat the roof, lamp, front, side and rear views in the place before changing another model.

## How true it is

- **Cameras.** A mark misses by 1 to 3.5 pixels in the middle in most photographs of 3,840, about 1 to 4 mm on the car; 5 in `blue`, a wide lens close by. One
  green car was left out: its lens would not solve.
- **Finished outline** against the photo traces (`check.py`). The packed model has a median error of
  3.9 mm and a 90th percentile of 16.8 mm, previously 4.7 and 21.3 mm on `3a81317`. Small differences
  are within the uncertainty of the photographs. The aggregate uses 660 samples on 22 of 23 traces in
  five pictures. It excludes the unreliable roof edge in `far`. The median still exceeds 15 mm at the front
  bumper corner in `far`, with a 39 mm peak. The worst points beside the rear lamp and rear screen
  in `g7` measure 13 mm and 7 mm, down from 49 mm and 37 mm. One point at the aerial misses by 36 mm.
- **A lesson about one camera.** The top of the screen stood 62 mm off. No Hanoi photograph was wrong: a guessed middle of its upper edge stood 4 cm too high, and the
  straight-ahead picture `far` seemed to agree. Its camera was solved on marks at the nose alone, so it is not to be trusted 1.6 m further back.
- **Lower edge of the rear bumper.** It stood 4 cm too high in the middle and 3 at 0.7 m, since its section had been drawn between two marks and not traced, and from a chase camera one saw road below the car where there is none.
  Traced in `g8`, `g9` and `rear`, with their cameras put on the tyres' feet as well, it lies 0.286 m over the road in the middle, 0.279 at 0.30 m, 0.271 at 0.55 and 0.264 at 0.70. The three meet within 6 mm; the height over the road is good to 2 cm,
  as the feet miss the ground by up to 28 mm in opposite directions. The model now lies within 7 mm of the edge in `g9` and within 8 in `g8`, but for its far end, 12. The seam between black and grey is within 10 mm in both.
- **Not known:** which part VinFast's ground clearance of 190 mm means. The flat floor is at 215.
- **Reflections** (`zeb.py`, `shine.py`): sheets of low order, creases added on top. See "Calm reflections" in `tools/vehicles/README.md`.
- **Length** 4,555 mm, published 4,545. **Width** 1,890 between the arches, held to the published figure. **Height**: roof 1.58 m, aerial 1.59. VinFast gives 1,635.75
  for Vietnam and 1,596 for India. The photographs agree with the second.
- **Cabin.** The wheel, screen, vents, gear keys, cups, knob and brake pedal are placed from two photographs that share 19 marks. Two outside photographs tie
  them to the body through the windscreen. About 2 cm. Armrest and door linings miss by more: their marks did not solve.
- **How the paint leans** (`measure/leans.py`, degrees from upright, read off what the paint mirrors in up to six photographs, front end to rear):

  | Crease | Above | Below | What each photograph says alone |
  | --- | --- | --- | --- |
  | Shoulder, front door to lamp | 21 22 31 36 44 49 48 50 54 | 9 8 10 10 11 12 13 14 24 | Above within 3 to 8 of each other. Below within 10, but `rear` and `g8` say 20 to 37 on the rear door |
  | The same line across the tail | 67 62 61 | 73 77 75 | That it breaks there is sharp in all three. Together they say flatter below. Alone two say the opposite or nothing: an estimate |
  | Handle line, wing to rear door | 20 18 14 10 14 14 | 9 6 4 4 4 6 | Within 6 to 16 |
  | Corner between lamp and plate, bent the other way, over 5 cm | -24 -21 -15 | 1 0 5 | Within 3 above, 11 below |
  | Bonnet's ridges, sideways | 20 | -9 | Outside 23 to 33, inside -10 to -40, under trees and lamps. Taken softer than that, since the outline leaves no room for more |

  Before, the shoulder leaned as much but went over into the door within 10 cm and not at a line, one crease was drawn where there are two, and the tail had none.
  Under each photograph's own light (`lean.apart`, logarithm of brightness) the shoulder came nearer in 9 of 12 photographs, by 0.05 at best (`rear`, 0.85 to 0.80), and went 0.02 the other way in `far`.
  The tail came nearer in the three from behind, by 0.01 each, the bonnet in six of eleven. The gain is in the sharp lines, not in the mean.
- **Estimated:** the bonnet between its measured points, lamp depth, how deep the diffuser's recesses go, the size of the seats' diamonds, wiper spindles, the height of the driver's eye.
- **Invented:** underside, wheel wells, brakes, tyre tread, seat shapes behind the front, door jambs, boot, headliner details, belts.
- **Missing:** the small air deflectors ahead of the wheels, washer jets, the door's inner edge, the charge port behind its flap.

### Exporting the glass and paint

Use the fitted surface directions when reducing paint and roof glass. For the roof only, use a
22 µm reduction setting and a turn weight of 0.56. The glass has 10,545 triangles. The first export of
the refitted pane kept 2,298. On the central 800 by 1,140 mm of that pane the largest sampled change
in reflected direction fell from 0.73° to 0.11°. This compares exports to the fitted surface at the
same points. The reduction setting does not guarantee a maximum error.

On the painted shell the turn weight goes from 0.14 to 0.28. Both finishes preserve smooth normals on
very narrow triangles. To check reflections, cast parallel rays down on the detailed cut bonnet and the
packed paint, spaced every 2 mm at cell centres over |X| < 580 mm and −2020 < Z < −1340 mm.
Interpolate and normalise the normals and compare the angles between the two reflections of the upward
unit vector. On 197,200 points, the 95th percentile went from 0.77° to 0.23°. The maximum fell from
3.89° to 0.96°. These are comparisons to the corresponding fitted surfaces before export.
They do not measure agreement with the original vehicle.
The four outer tyre sidewalls now face outwards before baking. Their material is unchanged.

### Rear quarter and bonnet

The `g7` side view shows the tail and black blade standing too far back. Use the signed error to
estimate a smooth displacement along Z. Carry the fitted section through the paint, glass, lamp
covers, trim and cabin lines. Keep the hubs fixed. Transform normals with the inverse transpose
of the local deformation. The correction is largest at the lamp and fades towards the centre.
The other outlines help check for regressions. This is a fit to the survey, without a separate holdout.

Smooth only the estimated crest height on a 1 mm grid with a 6 mm Gaussian, then sample the
bonnet at 9 mm. Preserve vertices where the ridges flatten out, at 250–648 mm from centre,
−2.03 to −1.27 m along Z and over 820 mm high. Holding the full strip across the centre
raised the body to 352,575 triangles. Protecting the 160–648 mm strip also exceeded the
345,000 limit at 346,805, including seams. Keeping only the outer 392–648 mm let a kink
through on the inner slope. Check both directions in the middle 758 mm, and along both ridges.
For each 2 mm step compare the reflection with the normalised mean of its neighbours.
The largest bend along the ridges went from 1.126° to 0.254°. Keep it under 0.30°.

### Packed geometry relative to `3a81317`

| Mesh | Previous triangles | Current triangles | Previous bytes | Current bytes |
| --- | ---: | ---: | ---: | ---: |
| Body | 329,666 | 343,597 | 12,581,736 | 12,914,276 |
| Cabin | 185,223 | 185,046 | 4,704,168 | 4,698,744 |
| Mid | 11,999 | 11,996 | 570,120 | 568,080 |
| Far | 2,498 | 2,496 | 171,980 | 172,568 |

On a shared four-core Linux runner, the layout took 0.01–0.10 s once Python dependencies were
loaded. The final unlit preview took 128 s from an empty workspace and 0.65 s on a repeat inside
the driver. In an earlier iteration, repacking the bonnet after the surface, body and outline stages
passed took 105 s including the cabin and checks. That unchanged preview took 1.5 s including startup.

The initial 32-sample release spent about 25 minutes fitting, baking and assembling the first version.
After the final bonnet adjustment, a release reusing the geometry and three verified lighting passes took
301.0 s including traffic copies and checks. A repeat with all stages reusable took
0.9 s inside the driver. This is an incremental measurement. A clean build also pays for
the lighting. Use the report from your machine to decide which stage to optimise.

File size and triangle counts do not predict frame time. Check on target hardware before applying
these settings to another model.
