# Bent suspension links

Attach a `Wreck` and set `adaptive`, `dynamics6` and `pair_crush` on the free chassis before `take()`. A hit applies work to each nearby wheel according to its distance from the impact. Even with little visible damage to the body, a blow near the axle can bend a suspension arm and shorten the spring. Additional blows retain the bend and can buckle the corner or tear the wheel away.

* `mechanics.bend[key]` gives the permanent horizontal displacement of the arm in local metres. `mechanics.offset(key, car.wreck.wheel(key))` combines the arm with the surrounding metal. On each horizontal axis the larger displacement wins, preventing double counting. This changes the spring ray, contact lever arm, collision stop, visible wheel and hub. The existing alignment model derives toe, camber, grip loss and steering response from this position.
* `mechanics.drop[key]` gives the extra loss of unloaded spring length in metres. It supplements the ordinary wear and flat tyre terms. The load solver determines how far the body actually settles.
* Call `mechanical_state()` and `restore_mechanical(data)` alongside the existing wreck and panel state. Both the last attached pose pending release and each detached wheel can be saved. A released wheel starts at its last visible rim centre with the same orientation. Restore older saves with zero extra link deformation. Call `car.wreck.heal()` to repair.

## Evidence and limits

The pack supplies the pivots and radii. Link travel, the 395 kJ local work scale, the additional spring loss of up to 18% of pivot height and the release thresholds are gameplay estimates. The model uses one ground ray per wheel. It has no separate arms, rack joints or simulation of a tyre catching in the arch. Only the free chassis retains this extra deformation.

Run `godot --headless --fixed-fps 60 --path . --script tests/anka_suspension8.gd`. In the synthetic 175 kJ corner test, the S90 had 135 mm of wheel setback and 30 mm of additional spring loss. Opposite-side impact on the taller Defender gave 145 mm and 32 mm. The test also checks changed yaw, repeat impacts, hub release, repair and saves on either side of detachment.

On a shared four-core Linux host, two headless 120-tick runs with both vehicles driving on a level road after the first corner hit gave median tick intervals of 1.07–1.18 ms with the earlier response and 1.08–1.12 ms with pair response enabled. The runs alternated order at fixed 60 Hz. The ranges overlap. These measurements exclude rendering and the initial impact.
