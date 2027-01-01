# A Tesla Model Y Performance (2025)

Built from published sizes and 43 photographs, with no bought or downloaded model.
Everything needed to build it again is here, except the photographs.

| File | What |
| --- | --- |
| [photographs.json](photographs.json) | The pictures measured: title, author, licence, page. They stay outside the repository and are in no build. |
| [measured/](measured) | What was read from them: camera positions (`joint.json`), body lines (`curves.json`, `tracked.json`, `corner.json`, `window.json`), matched points, outlines, and cabin lines |
| `mirror.py`, `details.py` | The door mirror carved from its outlines; every body panel, gap, lamp, wheel and glass |
| `cabin.py`, `tub.py`, `seats.py` | Dash, doors, steering wheel, headliner; floor and boot; seats |
| `export.py`, `cabexport.py` | Traced light, thinning, and the files the game reads |
| [build.sh](build.sh) | Runs them in order in a folder of your choice |

```sh
PYTHON=~/car-env/bin/python BLENDER=/path/to/Blender ASSET=~/car-new sh recipes/cars/model_y/build.sh ~/car-build
~/car-env/bin/python tests/special_surfaces.py ~/car-new
~/car-env/bin/python -m tools.vehicles.arches ~/car-new --lock .62
```

The build seeds a new destination with the tracked exterior finishes in `sheet.json` and the five cabin fabric
scans. It leaves existing scans and exterior finishes in place. Add `mesh` to stop before tracing light,
or set `SAMPLES` for a shorter lighting study.
The full build uses 192 ambient occlusion samples and 112 daylight samples by default. The packages are listed
in `tools/vehicles/README.md`. This build also needs OpenCV. Without `ASSET` it updates `assets/cars/model_y`.

The game reads `body.glb.bin`, `cabin.glb.bin`, the `mid` and `far` traffic meshes and `sheet.json`.
Both traffic meshes keep the tread height of the full body, including its slight preload.
The bonnet and doors retain their fitted broad-panel vertices. A shared tangent at the centre of each mirrored
glass surface removes the reflection seam. Both the cabin bake and the runtime openings read the glass
transmission from the exterior finishes.

The mirror check places both front seats as the game does, then looks out through the
closed doors from the cabin eye point. At least 95% of each mirror must remain in view.

The steering rim, door pulls and other swept trim use `vehicles.shapes.tube(outward=True)` through
`geo.py`. This preserves the measured vertices while making the side faces and end caps face outwards.
The test isolates the steering rim in the packed cabin and checks its signed volume and normals.

The test samples reflection direction on the packed bonnet, both pairs of doors, windscreen and roof. It
also checks all seven cabin openings against their exterior finishes and looks for light leaks along
the glazing. It leaves the handles, intentional folds and edges to visual review.

The dark bond behind the ceramic borders overlaps the windscreen by 9 mm and the roof and rear screen
by 6 mm. Channels back the side seals. A scuttle under the bonnet closes the lower windscreen joint.
These hidden overlaps are modelling allowances.

The original wheel rig allows a uniform 4 mm of tyre preload.
The liners follow 96 radial sections of the measured trim on each arch. The hidden return overlaps
22 mm of the 30 mm moulding to close the opening above the wheel. Its depth is an estimate.
The front floor and liner leave room for the planted tyre through 0.62 radians of player steering,
including the pitch, roll and heave limits in `chassis.gd`. The 10 mm inner return and 6 mm
clearance are estimates. The test samples this inner wall and checks fixed faces against the
upright rolling cylinders at neutral, half and full lock. The game allows 40 mm of body travel
at each wheel. The arch test checks the full turn of the tread at sampled steering and body poses.

The rear number plate rests on the original dark trim. Its fitted seat moves 13 mm inwards
and tips by 0.065 radians, measured from the packed recess. With either width of plate
the overlap lies inside the metal, leaving the printed face clear.

## How true it is

- Length, width, height, wheelbase and tyre sizes are Tesla's figures.
  Wanderlust's `tests/coachwork.gd` holds the finished model to them. Ground clearance is not checked.
- The body lines agree with the photographs to about 3 mm where several cross, and 10 mm
  where one does.
- The cabin is within about 1 cm at the front and less certain behind the front seats.
- Invented or approximate: tyre side text, the underside, the lower half of the console,
  door jambs, and the space under the boot floor. The rear touchscreen and vents are missing.

## For the next car

These scripts are this car's own. `tools/vehicles` holds the general steps in
a cleaner form, and the PLAYBOOK explains the order. `export.py`, `cabexport.py` and
`mirror.py` already use them. The older `panels.py`, `geo.py` and `upholster.py` here are the
drafts the engine modules came from; start a new car from the engine, not from them.
