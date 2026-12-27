# Moving vehicle contact

Set `adaptive = true` and `pair_crush = true` on **both** free chassis before `take()`. Each needs a Car wearing a Wreck, a common physics world and reciprocal collision masks. Use `dynamics6` for loaded tyres and independent axles and optionally `yield_mask` for the fixed-barrier solver. See [suspension](suspension.md) for how the same switch enables bent arms. Leaving the switch off retains the existing rigid response.

## What changes

The two moving lower hulls are swept over a physics tick on their four horizontal separating axes. The first eligible participant temporarily takes only this pair out of Jolt's rigid collision solver. The contact keeps the world normal and both local contact stations. Each tick, their current midpoint receives equal and opposite impulses. The effective mass includes the rotational response of each body about its displaced centre of mass. Motion is integrated in steps no longer than 0.8 ms. Tangential friction is limited to the impulse required to stop local sliding, up to an estimated 28% of the normal impulse.

The two faces act as springs in series. Each uses the A and B coefficients for its struck surface in `wreck.gd`, scaled by the common loaded width. Previous displacement at the station raises its initial force. At force F, the work left in one face is the larger of zero and (F² − A²) / (2 B). Solving for the common force from the sum gives the work assigned to each car. A softer panel can take most of the damage. Two fresh faces with equal coefficients share work equally even if the vehicles have different masses. Each increment updates the deformation grid and collision skin. A speed fraction of 0.14 is reserved for rebound, an estimate. Friction, wheels, subsequent rigid contact and detached parts also affect the final motion.

Each chassis emits one `collision(at, speed, energy)` at the end of loading with its own plastic work in joules. Use one report for a shared sound. Read `shell.pair` for the last compliant strike.

| Reading | Meaning |
| --- | --- |
| `active`, `hits`, `peer_id` | In progress, cumulative starts, other chassis instance ID |
| `point`, `normal`, `local_point`, `face` | Shared world contact, inward world normal for this body, station in body space and Wreck face |
| `incoming`, `elapsed`, `ticks` | Initial closing speed in m/s, integrated loading time in seconds, sampled ticks |
| `applied`, `impulse` | Normal impulse magnitude and full world impulse vector including friction in N·s |
| `work`, `other_work` | Work assigned to this car and the other car in joules |

Only settled vehicle damage should be saved. These readings and temporary contact exceptions are transient. Retirement, freezing a participant or removing a collision mask aborts the pair. A continued manifold after handoff cannot repeatedly claim the original work. A subsequent collision after separation and the rebound window can damage the car again.

## Scope and cost

The existing Godot/Jolt solver retains the suspension, other bodies and final rigid contact. Its normal contact report arrives after rigid resolution, which is too late to spread that same impulse through several steps. The optional sweep uses original lower boxes for detection and the existing damage grid for local resistance. It approximates intrusion at a prior dent. It assumes upright, roughly parallel or perpendicular cars with an end participating, an overlap of at least 13 cm and at least 4 m/s normal closing speed. Screening is limited to 8 m centre distance and a 38 cm height difference. The local candidate scan is quadratic across the opted-in nearby cars. Each chassis can be in one compliant pair at a time. Other simultaneous contacts, very oblique approaches, roof contacts and initial overlaps stay rigid. The load stops after 125 ms or at estimated travel limits, half a hull half-length at the ends and 80% of the half-width at the sides. Jolt handles any remaining approach. These estimates are for play.

Run `godot --headless --fixed-fps 60 --path . --script tests/anka_pairs8.gd`. This compares crossing direction and creation order, head-on, rear, repeat, disabled and interrupted contacts. A three-car queue also checks that the middle car releases its first partner and transfers momentum to the third car. In the gravity-free crossing test the two bodies absorbed 35.57 and 90.89 kJ in their metal over three deformation updates. Mirroring changed each result by less than 0.2 J. The second rear-end strike increased existing peak nose crush from 22 to 40 cm.

Append `-- timing` for four alternating runs per setting. On a shared four-core Linux worker, eight callback intervals around the crossing took 25–88 ms total with the switch off and 56–103 ms on. The slowest individual interval in the revised runs ranged from 14 to 44 ms. Concurrent jobs affected both settings. These are headless wall times including scheduling, vehicle damage and physics, excluding rendering. The additional grid and hull updates can exceed a 60 fps frame budget.
