# A VinFast VF 6 Plus, as sold in Vietnam

Built from published sizes and photographs, with no bought or downloaded model. The photographs stay outside the repository.

| File | What |
| --- | --- |
| [photographs.json](photographs.json) | Every picture measured or looked at: author, licence, page, use. The show cars of 2022 were rejected |
| `measure/marks.py` | 60 corners marked by eye in 13 photographs, as clicks in enlarged pieces |
| `measure/ba.py`, `measure/centred.py` | Cameras and marks together. A cropped photograph may have its lens axis beside its middle; the copies then get borders until it is in the middle |
| `measure/lines.py` | 41 seams, edges and folds: clicks pulled onto the edge beside them, then solved in space |
| [measured/](measured) | What came out: `centred.json` (cameras), `points.json`, `lines.json` |
| `traces.py` | Outlines read in one photograph each and laid on the finished skins: lamps, badges, grille, handles, window pillars |
| `skins.py` | The wall round the car as one surface: every measured place as its distance from the car's spine, the pressings of tail and nose as profiles, low polynomials and a thin plate for what they miss |
| `tops.py` | Windscreen with roof and pillars as one sheet, side glass, tail glass, bonnet |
| `body.py` | Panels, gaps, relief, lamps, trim, mirrors, wheels. `FAR=1` draws the copy for traffic from the same outlines |
| [CPU sampler](../../../tools/vehicles/occlude_cpu.py) | The original VF 6 ray sampler, now shared. `shade.py` remains an entry point for older work folders |
| `export.py`, `check.py` | The files the game reads; how far the outline is from the photographs' |

```sh
PYTHON=~/car-env/bin/python sh recipes/cars/vinfast_vf6/build.sh ~/vf6-build           # writes ~/vf6-build/asset
PYTHON=~/car-env/bin/python sh recipes/cars/vinfast_vf6/build.sh ~/vf6-build measure ~/vf6-photographs      # cameras and lines again, 10 minutes more
```

## Reflections and lighting

The VF 6 uses 64 samples with the C sampler by default. Set `BLENDER` for Cycles or set `ATUM_OCCLUSION=cpu`
to request the C sampler explicitly. Both traffic meshes go to `ASSET` alongside the body. Each finish keeps the original
sampling sequence. Rays start 0.04 mm above each surface to avoid skipping thin linings.
One tree now serves every finish of the same isolated wheel or body.

The glass and roof share a continuous sheet. The centre tangent is square across the car. The lower glass has a
slight crown, with at most 9.53 mm of correction in height. The same 77 silhouette checks give a 7.3 mm median
miss. The bonnet, both doors and the upper glass keep their normals through reduction. Hold the paint
samples above the front wheels all the way to the door, and on both rear shoulders up to the lamps.
At 2 mm intervals, the largest lengthwise deviation of a reflected ray from its neighbours is 0.08°
above the right front wheel and 0.64° on the rear shoulders. The left front wing has a charge flap
across that test patch. The VF 7 clearcoat is an estimate. The gap shader uses the 4 mm door cut.

The black quarter behind the rear door used to be two overlapping skins. One crossed the rear pane
and ended in a false vertical edge. `tops.quarter_sheet` follows the same crown and sloping door cut
as the side glass, then eases into the shallower bow under the fin. Keep the 1.5 mm recess on both
sides of the joint and tuck the new edge 2.5 mm under the bright strip. The two 1 mm rolled
edges overlapped when cut on the same line, casting triangular shadows up to 13 mm across.
Draw each side back 1.85 mm from that line for an estimated 2.1 mm gap between the rolls.
A dark seal sits 6 mm behind the polished faces. Keep the returns and the seal through both
reduction passes. The reflection check follows both sides of the diagonal in 2 mm steps.

The end faces of the mirror, its indicator and the wipers now face out, including after mirroring.
The wipers are still approximate.

The side mirrors originally showed mostly the case. Turn the front of the glass towards the rear
of the car and roll both mouldings behind its optical plane. A dark cup supports the glass 2.5 mm
behind its face. Follow the outside of the two mouldings with the indicator strip so it cannot
disappear between them. The original indicator floated clear of the case. Keeping the strip
against the case shortened its side view, so the end now wraps another 16 mm around the tip.
The 12 mm high profile stands 5.25 mm proud of the cover at the centre of a section. The
profile, the shape of the cup and the overlap of the mouldings are estimates. In
`tests/vf_series.py`, `mirror_signals` checks apparent area and the distance back to the
housing at 0°, 35° and 90°. The median distance at those angles is now 6.0 to 6.4 mm,
down from 32 to 39 mm. Even side on, about 930 mm² of each indicator is visible.
Body width excludes the mirrors and stays at 1.847 m.

The triangular recess under each rear lamp used to turn sharply where the nearest side of the outline changed.
The new fit keeps the outline and peak depth. On the 3 mm press grid, a thin plate smooths the estimated
depth over 12 mm, clamped at the rim. In a 35 degree rear view the largest deviation of a reflected ray
from its neighbours 2 mm above and below falls from 3.88 to 1.74 degrees in the upper recess. Across the
same patch it falls from 5.3 to 0.70 degrees. The test uses the packed triangles.

The floor and the lining behind the front wheel follow the limit from `wheels.well_wall`. At the 0.60 radian
traffic stop the packed tyres leave about 15 mm between the conservative inboard limit and the inner
walls sampled every 5 mm. This checks the inner walls only. Tuck the outer end of the liner behind the
moulding throughout the arch. Its former edge showed through the front corners as dark triangles.
The close test probes both corners on a 2 mm grid.

The rear plate stood nearly 25 mm off the middle of its recess. The dark backing now reaches
into the gate and seats the metal. Its outline is estimated. Keep the original plate positions.
The 330 × 165 mm faces and the longer 520 × 110 mm front clear the body. The metal back sits about
1 mm ahead of the rear mount and 1.4 mm ahead of the front mount at the centre.

## How true it is

- **Published:** 4.241 x 1.834 x 1.580 m, wheelbase 2.730 m, tyres 235/45 R19 ([bonbanh.com](https://bonbanh.com/so-sanh-xe-vinfast-vf7-plus-2026-18404,vinfast-vf6-plus-2026-18401), Vietnam).
  European lists say 4.238 x 1.820 x 1.594 m. Only the wheelbase and the tyre were given to the solver.
- **Not used, so a check:** the car came out 4.256 x 1.847 x 1.596 m. Its aerial ends at 1.596 m.
- **Cameras:** 13, median miss of a mark 3.0 mm, root mean square 4.3 mm. Six are Autocar India's pictures of the car for India, which has the same body but rails on the roof and
  other wheels; those were left out. The others show the car of Europe, Hanoi and Hung Yen, with the Plus's wheels and no rails.
- **Lines:** 1 to 5 pixels off in the pictures that show them. Lines that run level are sure in height and unsure in depth, because every photograph was taken from
  about 1.2 to 1.6 m: their depth rests on marks and on the outline seen from the side.
- **Outline of the finished car** against 77 places on the outline in six photographs has a median error of 7.3 mm with 90 % within 17.3 mm.
- **The tail's depth** comes from its outline in the side view, 33 places from the glass to the bumper. The sight line touches the corner there, not the middle. The first build took it for the middle: it was hollow under
  the glass, 6 cm too far back between middle and corner, and up to 5 cm too thin below the lamps. Checked against clicks that the solver never had: the gap beside the gate 2.5 mm off in the middle from behind and
  3.3 from the rear quarter, at most 8 and 11; the outline from the rear quarter 7.6, at most 21. That last one is no better than before.
- **Unsettled:** the side view wants the lower corners 1 to 3 cm further back than the marks that the views from behind share. The wall lies between the two.
- **One photograph only:** what `traces.py` lists. Good to some 3 mm across and as good as the skin in depth.
- **By eye:** depth of the lamps and of the relief round them, the bow of the tail between its middle and its corner under the glass, the folds of the bonnet, handles, mirrors' rounding, the profile of the tail between its marks.
- **Invented:** underside, wheel wells, brakes, tread, the middle of the doors between two gaps (straight with 6 mm of belly).
- **Worst:** places on the outline of the tail are up to 17 mm off, its lowest one 32, on the bonnet's and the front pillar's up to 25, on the screen's upper end 28.
- **Missing:** wipers' shape, tyre lettering, camera on the gate, sensors in the side, words on the glass, the two-colour roofs that VinFast offers.
- **Colours** are read from VinFast's own pictures of each colour and from photographs in daylight, and shared with the VF 7 where the name is the same. Not laboratory values.

## For the next car

`skins.py` is the quick way to a wall: no table of sections, only lines, marks and two profiles. What it cost to learn, seen only in dark paint:

- A spline sheet with close knots ripples beside every fold. `Wall` keeps the distance from the spine on a grid of 4 by 2.5 mm instead, evened over 5 cm along the car.
- A thin plate follows every error of a line, and a door shows it as a wave. Fit a low polynomial first and hold the lines loosely.
- An upper edge with corners prints them onto the skin below if the skin's shape is given from that edge. Use the edge smoothed over 8 cm.
- Where a round corner in plan starts, the flank must go on straight for a while, or the horizon in the paint has a jolt.
- Two measured edges that run past each other at a corner make the edge jump, and everything cut along it frays. End each where they meet.
- Thinning a car to 6,000 triangles tears narrow panels. `panels.bare` with the same outlines does not.
- `pack.write` gives corners new directions where thinning has bent them. On surfaces bent all over, name the finish in `rounded`, raise its `turn`, and give hidden
  boards a finish of their own, so that only what is seen spends triangles.
