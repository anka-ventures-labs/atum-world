# A Honda Wave Alpha 110 (2024)

Built from published sizes and Honda Viet Nam's own pictures: one large one from the right, a turntable of eight and the catalogue. Everything needed to build it again is here, except the pictures.

```sh
work=$(mktemp -d)
ATUM_OCCLUSION=cpu ASSET="$work/asset" sh recipes/bikes/honda_wave_alpha/build.sh "$work" near
python3 tests/special_fairings.py "$work/asset" --work "$work"
```

Use the vehicle Python environment and a C compiler. The fleet selects the CPU tracer in
`recipes/fleet.json`. The near build writes the body and sheet without regenerating
the traffic copies. Omit `near` to build all three meshes, with both light copies at the same
tread height as the body. Both builds trace 128 samples per vertex unless `SAMPLES` is set.
Use `fast` in a fresh folder for an unlit preview. Without `ASSET` the build updates `assets/bikes/honda_wave_alpha`.

The near body went from 104,670 to 74,615 triangles. Both rims use 80 angular steps. All 36 crossed
spokes per wheel remain, with four sides on the wire and nipple. The two rear springs use 12 steps
per turn and five across the wire. The exporter keeps the points of the flap that bear against the
number plate. The packer checks the reflected light on the paint separately from the fit of the dark
trim. Check the fitted surfaces with the command above and the outline with `check.py` and the
original pictures.

The build keeps the steering assembly in memory while making the rest of the bike.
This avoids a second pass over the cowl, grips, fork and front wheel.

The front lens follows the cowl and bows 6 mm at its centre. The rear cover continues
around the tail with matching samples on both halves. Its dark backing sits behind the
reflectors. A uniform 10 mm inset there would fold over at the shoulder.

`tools/vehicles/special_lamps.py` joins each rolled edge to every sample on its cover.
The full mesh keeps these rows while thinning the fairings according
to the change in reflected light. The test compares the packed and fitted surfaces
and checks the lamp edges for gaps and pinholes. It cannot check the fit to a photograph.

| File | What |
| --- | --- |
| [photographs.json](photographs.json) | The pictures: title, maker, page, file, use. None of them is in this repository |
| [specs.json](specs.json) | Published sizes and where each stands |
| `marks.py` | 24 corners and the round wheels in eight pictures, and the cameras that took them: `measured/cameras.json`, `marks.json` |
| `kit.py`, `trace.py` | Cameras, places from pixels and from pairs of pictures, reliefs, and `sketch`: the meshes beside a picture within seconds |
| `body.py` | Shield with its lid, leg covers, tunnel, flanks, the lamp's sheet, box under the seat |
| `head.py` | What turns with the bar: cowl, headlamp, signals, dash, grips, mirrors, mudguard, fork, drum brake. `hub` and `rim_section` serve both wire wheels |
| `rest.py` | Seat, rail, rear lamp, flap, engine, exhaust with its guard, pedals, kick starter, swing arm, chain case, springs, stands, lettering and decals, liners |
| `export.py` | Shade, thinning, the file and the sheet. `measured/paints.json` are the colours |
| `check.py` | How far the outline is off in seven pictures: `measured/check.json` |

Wire spokes, a guard round a pipe and ribbed rubbers are in `tools/vehicles/twowheel.py` (`laced`, `guard`, `ribbed`, `turned`), tested on invented shapes in `tests/two_wheels.py`.

## What the measuring says

- **No ready model.** Searches of 24 December 2026 found a Wave only on paid sites. Honda gives away three models of other motorcycles under terms of its own. Open catalogues such as Sketchfab could not be reached from where this was made, so one there may have been missed.
- **Which one.** The turntable, the catalogue and the colours are of 2024. The large picture is of 2023: the same body and wheels, silver fork legs and springs, mirrors turned otherwise. The model has the black legs and springs of 2024.
- **Cameras.** Each corner is one unknown place on the right and its reflection on the left. Rims and tyres are followed as whole ellipses, both axle nuts lie on known axles. Corners miss by 2 to 3 mm in the middle; one pixel of the turntable is 2.7 mm.
- A rounded nose or the seat's nose has no corner: each picture shows another place of it as its outline. Taken for corners they were 50 to 70 mm out and were left out.
- `check.py` compares outlines and says nothing about the middle of a panel. How far shield and flank bulge between measured lines is known to 5 to 10 mm.

## Moving clearances

The exporter recovers the two semiaxes of each tyre crown from the curved tread before thinning it. The fleet uses these measurements to place both tyres on the road as the scooter leans and steers. The full body, the stand and both riders share that adjustment. Moving light copies use a straight fork. Parked copies keep the same pitch at every distance.

`tests/special_fairings.py` checks the measured profile between inner and outer bounds for every wheel rotation. Run `godot --headless --script tests/special_contact.gd -- ASSET` from the repository root to check a built folder on a bend, at the kerb and at the changes of detail.

The folded centre stand met the rear tyre as the frame pitched forward. Its crossbar now sits nearer the hinge, a quarter of the way down the same legs. The inner mudguard has 8 mm more room around the tread.

The game allows 20 mm of body travel at an axle. This is an estimate for the model, based on the space to the sprung parts and the rolling tread. The fork angle and wheel sizes are unchanged.

The test in `tests/special_fairings.py` samples 13 steering angles through full lock, pitch and heave at their game limits, and the stand at three positions. It checks every triangle against the tyre through a full revolution. A negative gap needs inspection because the envelope fills the tread grooves.

Add `--dense` for a release check with 25 steering angles, five stand positions and 15 body poses.
