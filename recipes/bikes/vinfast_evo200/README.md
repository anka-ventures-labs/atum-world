# A VinFast Evo200

Built from published sizes, four pictures in VinFast's own brochure and three photographs from the street. Everything needed to build it again is here, except the pictures.

```sh
ASSET=~/bike-new PYTHON=~/car-env/bin/python BLENDER=/path/to/blender sh recipes/bikes/vinfast_evo200/build.sh ~/bike-build
~/car-env/bin/python tests/special_fairings.py ~/bike-new --work ~/bike-build
```

The full build writes the sheet and all three traffic meshes. Both light copies match the tread height of the full body. It traces 128 samples per vertex unless `SAMPLES`
is set. Append `fast` to inspect the unlit body without building the distance copies. Use a fresh folder for
this preview. Without `ASSET` the build updates `assets/bikes/vinfast_evo200`.

The build keeps the steering assembly in memory while making the rest of the bike.
This avoids a second pass over the cowl, grips, fork and front wheel.

The 133 mm headlamp is a half ellipsoid with a 24 mm rise. Equal angular intervals keep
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
| [photographs.json](photographs.json) | The pictures: title, maker, licence, page. VinFast's are its own and were only measured |
| `marks.py` | 32 corners in seven pictures, and the cameras that took them: `measured/cameras.json`, `marks.json` |
| `lines.py` | Eleven edges in space, most of them found by the colour of the paint: `measured/lines.json` |
| `kit.py` | Cameras, places from pixels, and `sketch`: the meshes beside a photograph within seconds |
| `body.py` | Painted panels, footboard, belly |
| `head.py` | What turns with the bar: cowl, lamp, dash, grips, mirrors, mudguard, fork, front wheel |
| `rest.py` | Seat, rail, lamps, badges, footrests, motor wheel, arm covers, springs, plate holder, stands |
| `export.py` | Shade, thinning, the file and the sheet. `measured/paints.json` are the colours |
| `check.py` | How far the outline is off, in millimetres |

To measure again put the pictures into a folder as left, right, quarter, cover, white, yellow, green `.png`, those of the studio with their cut-outs as `NAME_mask.png`, and name it in `PHOTOS`. `marks.py` has their sizes. `right` is halved.

## What the measuring says

Dark strips behind the joints at the floor, the leg shield and the lower sill close sightlines through the body. Their widths are estimates. The panel edges and the rider's foot positions keep their measured locations.

- Marks miss by 1 mm in the middle in the side views, 1 to 3 mm in the others. The cover picture is put together from several: 5 mm in the middle, up to 15. It carries one line only, with three others.
- Two side pictures whose lens axis was left free put everything 2.4 degrees out of square with no larger misses. The published length showed it.
- `check.py` compares outlines, so it says nothing about the middle of the flank, the shield's face or the inside of the leg shield. There the soft shoulder of the flank is known to about 1 cm, from where the light turns.
- For the next scooter begin with this folder and `tools/vehicles/twowheel.py`.

## Moving clearances

The exporter recovers the two semiaxes of each tyre crown from the curved tread before thinning it. The fleet uses these measurements to place both tyres on the road as the scooter leans and steers. The full body, the stand and both riders share that adjustment. The light copies keep the fork straight.

`tests/special_fairings.py` checks the measured profile between inner and outer bounds for every wheel rotation. Run `godot --headless --script tests/special_contact.gd -- ASSET` from the repository root to check a built folder on a bend, at the kerb and at the changes of detail.

The rear mudguard and plate holder move with the frame. The 30 mm limit keeps the spinning tyre clear of their lower edges.

The game allows 30 mm of body travel at an axle. This is an estimate for the model, based on the space to the sprung parts and the rolling tread. The fork angle and wheel sizes are unchanged.

The test in `tests/special_fairings.py` samples 13 steering angles through full lock, pitch and heave at their game limits, and the stand at three positions. It checks every triangle against the tyre through a full revolution. A negative gap needs inspection because the envelope fills the tread grooves.
It also looks for daylight through the joint between the footboard and the seat box from both sides.

Add `--dense` for a release check with 25 steering angles, five stand positions and 15 body poses.
