# VinFast VF 7 Plus, Vietnam, left-hand drive

The player's car in Hanoi. 4.55 m long, 2.12 m wide over the mirrors, 1.60 m high to the aerial and 1.58 m to the roof.

```gdscript
car.open("res://assets/cars/vinfast_vf7", {"inside": true, "pigment": "#5a5f66"})     # vehicles/car.gd
```

`sheet.json` holds the finishes, lamps, doors, wheels and the colours VinFast names (`paints`). Vietnam's cars carry no orange markers in the arches.

- **Measured** in 16 photographs with solved cameras: seams, lamps, glass edges, light bars, bumpers, arches, mirrors, wheel face. The outline has a
  3.1 mm median error and an 8.8 mm 90th percentile across 660 samples. The largest miss at
  the rear light is 5 mm. The front bumper corner reaches 18 mm in the wide view.
  A roof search strip also picks up the fin at 32 mm. Measured separately, the roof misses
  by up to 8.3 mm there and the fin by 1.1 pixels on the side photograph. The rear bumper's lower edge is traced from behind and lies 0.29 m over the road in the middle, good to 2 cm. In the cabin the wheel, screen, vents, gear keys, cups and knob are
  placed to about 2 cm. See `recipes/cars/vinfast_vf7`.
- **Published:** wheelbase, width and tyres. Length came out 10 mm over VinFast's 4,545. Its height of 1,635.75 was not found on the car.
- **Read from VinFast's brochure of 2026:** the outline of the glass roof, and most of the colours. The cabin's brown is by eye.
- **How the paint leans** on either side of shoulder, handle line, tail and bonnet: read off what it mirrors in up to six photographs. The step across the tail and the bonnet's ridges are partly estimated.
- **Estimated:** the middle of the bonnet between two measured points, the depth of the lamps and of the diffuser's recesses, the pattern's size on the seats, wiper spindles, the eye.
- **VF 7 benchmark.** A 2.840 m wheelbase and 245/45 R20 tyres set the platform. The estimated track is 1.604 m. The front liners account for 0.73 rad at the inside wheel and body motion. The estimated working travel at an axle end is 55 mm. The roof is a separate pane in a cut frame. The front projector has an estimated reflector, bezel and optic under the clear cover.
- **Rear corner and bonnet.** A shared adjustment derived from the side outline carries through the rear lights, paint and glass. The bonnet uses finer sampling through the creases. Internal depths remain estimates.
- **Windscreen and finish.** The glass follows the adjusted roof rail. The packed bonnet misses its side trace by up to 7.5 mm. Clear coat and window tint are estimated from photographs. Cabin daylight uses the same glass settings.
- **Door and wing reflections.** The surfaces above the handles have up to 1.7 mm of estimated extra crown on the front doors. The bonnet and wing share a fitted section. A new glass bow keeps the same windscreen edges. See the [packed measurements and limitations](../../../recipes/cars/vinfast_vf7/README.md#vf-7-surface-continuity-relative-to-cd797da).
- **Glass curvature.** The panoramic roof follows the measured outline with a gentle estimated crown. The model uses fitted sections for the glass and an estimated seal between the rail and front pillar.
- **Rain and wipers.** The rain grid stops 1 mm inside each pillar edge. All 429 grid points and 10,530 blade samples land on the packed windscreen. The blades deviate from the glass by at most 0.32 mm in the rig test.
- **Estimated or invented:** undertray and liner sections, brakes, tread, door jambs, boot, belts, the back seat's and the linings' exact shapes.
- **Known faults:** The side trace of the windscreen now misses by up to 8.9 mm. Cameras still disagree on the upper edge. A thin step shows where bonnet and wing meet on the shoulder.
- **Missing:** the port behind the charge flap, the small air deflectors ahead of the wheels. Front doors open, rear doors and tailgate do not.
- Light copies for the distance: `mid.glb.bin` 11,998 triangles, `far.glb.bin` 2,498.
