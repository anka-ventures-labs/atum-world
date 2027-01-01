# VinFast city bus of VinBus

Builds `assets/cars/vinfast_vinbus` from numbers read off photographs. Six were measured, all are listed in [photographs.json](photographs.json). They stay outside the repository.

```sh
ASSET=~/vinbus-review/vinfast_vinbus sh recipes/cars/vinfast_vinbus/build.sh ~/vinbus-build
python3 tests/special_surfaces.py ~/vinbus-review/vinfast_vinbus
```

Without `ASSET` the build writes the tracked asset. See `tools/vehicles/README.md` for `PYTHON` and `BLENDER`. The build traces shade at 96 samples, then makes both distance copies from the same full model. The final pass matches each tyre’s height on the road to that model.

| File | What it does |
| --- | --- |
| `marks.py` | The same corners in six photographs, and from them where the cameras stood. Writes `measured/`. Run it only after changing a mark |
| `skin.py`, `sheets_common.py` | One large sheet, from the middle of the nose round the right side to the middle of the tail |
| `body.py` | Outlines traced in the photographs, laid on that sheet and cut into panels. Then mirrors, wheels and the inside. `plain` is an optional simpler model |
| `export.py` | Finishes, traced shade, `body.glb.bin` and `sheet.json`. `draft` leaves the shade out |
| `measured/letters.json` | Outlines of the words on black, from Inter Bold by Rasmus Andersson (SIL Open Font License 1.1). VINBUS and GREEN are strokes in `body.py` |
| `specs.json` | What is published, with sources, beside what was measured |

The sheet is the right side. The left is its reflection, with windows where the other has doors. Two photographs were cropped by their maker, so there the middle of the lens
is solved as well (`marks.Cam`). It uses `kit.py` of the VF 5's recipe.

The marks miss by 0.6 to 1.8 pixels in the middle of each picture's list and 7 at worst, at 1920 pixels across. Any error of the number plates' width goes into the whole size.

The window outlines give the visible openings. Glass extends 7 mm behind the frames and 14 mm on the moving doors. The rubber lips stay on the body and turn in towards the recessed leaves. The blue stripe lies over the dark skin, which continues under the raised green panels. These overlaps are modelling allowances.

The test looks for slits through the exported body, including two oblique views of the exit, and checks the reflection as the windscreen turns into each pillar. It swings the three door leaves about their published hinges to check that the seals and backing leave the centre of each opening clear.

Both axles stand 466 mm above the road. `wheels.loaded` eases each tyre from its steel bead to that radius around the whole wheel. Cutting the tread flat at the road would leave a flat spot that rotates with the wheel.

The floor, the driver's step and the partition stop at the wheel wells. Each raised step over a wheel has a lid and three walls. The front inner walls leave 6 mm beyond the planted tyre through 0.60 radians of traffic steering, including the pitch, roll and heave limits in `chassis.gd`. The depth of the wells and the step construction are estimates.

The test samples the front inner walls on the packed model. It also clips fixed faces to the width of each upright tyre and checks whole triangles against the rolling radius plus 3 mm at neutral, half and full lock.

The game allows 35 mm of body travel at each wheel. Run `python3 -m tools.vehicles.arches assets/cars/vinfast_vinbus --lock .60` to check the turning tread at sampled steering and body poses.

The seat shells, rails and mirror arms use `vehicles.shapes.tube(outward=True)`. Their sides and both ends must show from outside. The surface test checks the signed area and normals of the 28 exposed backrest tops on the packed bus.

The driver sits at the original eye point. The two grip centres come from the Rocketbox driving poses. A 200 mm centreline radius and 52° inclination above horizontal put both hands on the rim with room below the forearms. These are game estimates. The column connects the boss to the original foot under the dash. The surface test checks both grips against the packed rim and the seated poses.

The rim and the driver's hands stay still relative to the bus. The sheet's `built_in_wheel` flag keeps the steering wheel included with a seated driver out of the saloon. A separate interior would be needed for a driving view.

The measured short plates sit 16 mm and 52 mm in front of the skin at the centres of their seats. The dark carriers behind them are estimates. The shared plate fitter measures both depths on the bus before tracing the shade.

The dark supports of the two wing mirrors follow the open edges of their cases. The glass
sits 3 mm proud of each face, with 1 mm of its edge let into the support. These are
modelling allowances. The tests check the support through the glass in the exported
model. They also check that the rings of running lights keep their highlights as
their narrow round edges are reduced.

The upper and lower panes beside the driver follow the left side in
`Newone - VinBus 15.jpg` (view `n`). The estimated top edge leaves room for
the upper seal. The horizontal rail remains between the panes. The position
of the left mirror combines the outline in that view with the driver's
sight line through the upper pane. The surface test checks that at least
95% of each mirror is visible from the published eye position.
