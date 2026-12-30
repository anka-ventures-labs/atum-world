# A VinFast EC Van (Vietnam, on sale since 2025)

A small electric delivery van of 3.77 m. Built from published sizes and three photographs with solved cameras, nine more looked at: all of one cyan van in a street of Hanoi.
No bought or downloaded model. [photographs.json](photographs.json) lists them. They are in no repository and no build.

| File | What |
| --- | --- |
| `measure/marks.py` | Corners clicked in the photographs. Cameras and corners solved together: `measured/cameras.json`, `points.json` |
| `measure/traces.py`, `lines.py` | Seams, edges and outlines clicked roughly and pulled onto the real edge, then solved in space: `measured/traces.json`, `lines.json` |
| `measure/side.py` | The side as one cross-section drawn along the van, so that lines laid on it from one photograph fall on the same lines in the others |
| `measure/firm.py` | Side, nose, tail and windscreen in a few numbers, and every line laid on them: `measured/laid.json` |
| `shape.py` | These joined round the corners, with flares and folds, the bonnet and the roof |
| `body.py` | Panels, glass, lamps, bumpers, wheels, and the delivery company's bands |
| `export.py`, `measure/look.py`, `specs.json`, `build.sh` | As for the [Limo Green](../vinfast_limo) |

```sh
PYTHON=~/car-env/bin/python ATUM_OCCLUSION=cpu SAMPLES=128 sh recipes/cars/vinfast_ecvan/build.sh ~/ecvan-build
```

[vinfast_ecvan_taxi](../vinfast_ecvan_taxi) makes the cyan one after every new build.

| | Published | Built |
| --- | --- | --- |
| Length | 3.767 m | 3.78 m |
| Width without mirrors | 1.680 m | 1.69 m, 1.71 m over the bumpers and flares |
| Height | 1.790 m | 1.80 m |
| Wheelbase | 2.520 m | 2.520 m, set |
| Tyres | 175/80 R14 | the same |

## How true it is

- **Tail and flank:** the two photographs from behind agree with each other to 2 to 10 mm. Marks: median miss 1 to 4 mm.
- **The front is one photograph of a van that drives past**, blurred, and lies 1 to 2 cm off the other two, at worst 4 cm at the handle and the rear wheel. Nose, lamps, badge, bonnet and front bumper are read from it alone, and their depth is held by the published length.
- **By eye:** how deep the stamped fields are and how high the flares stand, lamps' insides, bumpers' relief, holes in the wheels.
- **Set by hand:** the door's seams stand upright and its window has straight edges, which the photographs allow but do not prove to the centimetre.
- **Nobody photographed** the roof. **Invented:** underside, wheel wells, what is behind the glass. The name on the tail is in plain strokes, not in the maker's letters.
- **Colours:** no van in a colour that is for sale was in the photographs. White, red and black have pigments measured on this maker's other cars.

## Surface checks

The short, steep windscreen uses its own longitudinal bow. Check the front door
and the fixed cargo panel separately. The second check covers the surface under
the delivery van’s side bands. The original bands and trim stay in the variant.

The previous lower door return passed through the front tyre. Near the sill,
the door now follows the back of the opening with an estimated 13 mm allowance.
The greatest change to this seam is 89 mm at the lower corner.
The opening guides themselves move at most 13 mm at the front and 22 mm at
the rear. The arch lip folds in by 1 mm and the bumper return follows the
turning wheel. Build the coloured variant from these same cuts.

When projected back into the images, the median miss of the front arch in
view 0 increases from 0.56 to 0.87 pixels. For the rear arch it changes from
4.90 to 4.64 pixels in view 0, 0.73 to 0.68 in view 7, and 1.65 to 1.69 in
view 11. Check the tyre clearance on the finished van as well as these traces.

See the [common exterior workflow](../../../tools/vehicles/common_cars.md)
for the build settings, estimates and tests on the released meshes.
