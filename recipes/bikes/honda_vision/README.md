# A Honda Vision (2025, sports version)

Built from published sizes and the turntable of eight large pictures on Honda Viet Nam's page of the model. Everything needed to build it again is here, except the pictures.

```sh
work=$(mktemp -d)
ATUM_OCCLUSION=cpu ASSET="$work/asset" sh recipes/bikes/honda_vision/build.sh "$work" near
python3 tests/special_fairings.py "$work/asset" --work "$work"
```

Use the vehicle Python environment and a C compiler. The fleet selects the CPU tracer in
`recipes/fleet.json`. The near build writes the body and sheet without regenerating
the traffic copies. Omit `near` to build all three meshes, with both light copies at the same
tread height as the body. Both builds trace 128 samples per vertex unless `SAMPLES` is set.
Use `fast` in a fresh folder for an unlit preview. Without `ASSET` the build updates `assets/bikes/honda_vision`.

The near body went from 113,098 to 85,629 triangles. The fan guard keeps the six sides of each
opening and its 6 mm wall. The small bevel inside the grille is gone. Both rims use 72 angular
steps. The red spring uses 12 steps per turn and five across the wire. The seat and its red piping
keep their original settings so the line stays whole. The packer checks the reflected light on the
paint separately from the fit of the dark trim. Check the fitted surfaces with the command above and
the outline with `check.py` and the original pictures.

The build keeps the steering assembly in memory while making the rest of the bike.
This avoids a second pass over the cowl, grips, fork and front wheel.

The headlamp follows the measured front of the cowl. Each half has the same triangles,
with a shared row down the centre. The rear lamp meets the turn indicators on the tail.

The 3 mm metal plate sits against the backing. Its centre is 3 mm inboard of
the measured position, leaving 1 mm to the backing. The picture sits 2 mm
towards the viewer from the plate centre.

`tools/vehicles/special_lamps.py` joins each rolled edge to every sample on its cover.
The full mesh keeps these rows while thinning the fairings according
to the change in reflected light. The test compares the packed and fitted surfaces
and checks the lamp edges for gaps and pinholes. It cannot check the fit to a photograph.

| File | What |
| --- | --- |
| [photographs.json](photographs.json) | The pictures: title, maker, page, file, use. None of them is in this repository |
| [specs.json](specs.json) | Published sizes and where each stands |
| `marks.py` | 22 corners and the round wheels in eight pictures, and the cameras that took them: `measured/cameras.json`, `marks.json` |
| `kit.py`, `trace.py` | Cameras, places from pixels and from pairs of pictures, reliefs, and `sketch`: the meshes beside a picture within seconds |
| `body.py` | Shield, what lies behind it, sills, flanks, the box under the seat, the floor |
| `head.py` | What turns with the bar: cowl, headlamp, dash, grips, mirrors, mudguard, fork, disc brake. `spokes` and `cast_wheel` serve both wheels |
| `rest.py` | Seat, carrier, lamps, flap, engine and its case, exhaust, spring, rests, stands, lettering and stripes, liners |
| `export.py` | Shade, thinning, the file and the sheet. `measured/paints.json` are the colours |
| `check.py` | How far the outline is off in eight pictures: `measured/check.json` |

Rims and drilled discs come from `turned` and `brake_disc` in `tools/vehicles/twowheel.py`, tested on invented shapes in `tests/two_wheels.py`.

## What the measuring says

- **No ready model** with an open licence was found on 24 December 2026. Open catalogues such as Sketchfab could not be reached from where this was made, so one there may have been missed.
- **Cameras.** Each corner is one unknown place on the right and its reflection on the left; tyres are followed as whole ellipses. Corners miss by 1.5 to 3.5 mm in the middle, a pixel is 1 mm.
- **Pairs.** Two pictures from opposite corners look at a left and a right place almost along one line, so t1 with t7 gives no depth. Pairs with t0, t2, t5 or t6 do.
- **The shield is flat.** Rounded as a hood is expected to be, it hit every line of the picture from the right and still lay 45 mm too far back beside the signals. Only the outline from behind and places from pairs showed it. Twelve such places lie on one curve, `drop` in `body.py`.
- **Spokes** were read where the background shows through the wheels, on rings of known size, from both sides.
- `check.py` compares outlines and says nothing about the middle of a panel. How far sill and flank bulge between measured places is known to 5 to 10 mm.

## Moving clearances

The exporter recovers the two semiaxes of each tyre crown from the curved tread before thinning it. The fleet uses these measurements to place both tyres on the road as the scooter leans and steers. The full body, the stand and both riders share that adjustment. Moving light copies use a straight fork. Parked copies keep the same pitch at every distance.

`tests/special_fairings.py` checks the measured profile between inner and outer bounds for every wheel rotation. Run `godot --headless --script tests/special_contact.gd -- ASSET` from the repository root to check a built folder on a bend, at the kerb and at the changes of detail.

The former engine case reached through the rear tyre. The full-width casting now stops 11 mm ahead of the tread, while the belt cover and the fan shroud continue along the two sides. The air filter box is 13 mm shallower on the inside.

The game allows 20 mm of body travel at an axle. This is an estimate for the model, based on the space to the sprung parts and the rolling tread. The fork angle and wheel sizes are unchanged.

The test in `tests/special_fairings.py` samples 13 steering angles through full lock, pitch and heave at their game limits, and the stand at three positions. It checks every triangle against the tyre through a full revolution. A negative gap needs inspection because the envelope fills the tread grooves.

Add `--dense` for a release check with 25 steering angles, five stand positions and 15 body poses.
