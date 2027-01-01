# One person, from the street to the driver's seat

Plan for [row 12](../BACKLOG.md#people) on Godot 4.7.2. Land the engine first. Keep shipping each place on
its tested pin. Start with one visitor, then switch Novino, then Veil. Rows 14, 15 and 18 can build
against the same small interfaces.

## What survives the comparison

Paths below use A for Atum World at `fb03f328` (under `addons/anka_world/` unless prefixed by `tests/` or
`tools/` or `assets/`), N for Novino at `6d14387a` (under `game/place/` except `tests/` and explicit `game/addons/`
paths), V for Veil at `7e5557ae` (from its root). A suffix after a colon gives source lines at that
revision.

* Keep A `people/actor.gd:147–173,398–424,479–704,920–957` as the working core. It already plays a
  library, extracts travel, boards, carries and solves contacts after animation. Keep its model space.
  Wrap it once, then separate the binding from the decisions. Its hard-coded Hips path (702–703), unturned
  rests (11–13) and unconditional twist joints (1752–1766) rule out putting an arbitrary imported skeleton
  straight into setup.
* A `people/player.gd:53–130,170–218` solves the close view and transfer, tied to one GLB layout. Keep the
  entry points. Retire its second pose loop.
* N `actor.gd:3–7,69–99,224–274` already gets the outside frame and distance right. Take the gait and
  contact rules. Avoid the nested controller that N `wardrobe.gd:356–371` has to stop, including a child
  named Contacts.
* V `people/person.gd:2,819–840,1927–1979,2008–2038` already turns the figure inside. Take its moving
  targets and timed performances. A branch that bypasses the normal clip stack for combat becomes an
  explicit pose source. Wardrobe, combat decisions and scene direction stay outside.
* Keep the light crowd path. A hundred people in the distance must not become a hundred scene trees just
  to give the closest one a hand target.

## Native first

Use the [Godot
retargeter](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/retargeting_3d_skeletons.html)
in the build. Supply BoneMap and SkeletonProfileHumanoid, check parent order, rest axes and motion scale,
and save a library at a stable relative path. This replaces per-person track rewriting (A
`reacting/body.gd:115–129`, N `actor.gd:103–120`) for converted packs. Keep the reader for old paths. A
map alone cannot fix rest rotations. Use
[RetargetModifier3D](https://docs.godotengine.org/en/stable/classes/class_retargetmodifier3d.html) for
checking a source and target side by side. Ship one live skeleton.

Use AnimationPlayer for clips, fades, seeking and root motion. Only where an upper mask or synced gait
blend earns its cost use
[AnimationTree](https://docs.godotengine.org/en/stable/classes/class_animationtree.html) with a filtered
OneShot or Blend2 and shared phase. It alone advances playback when active. Replace the track loops in V
`people/person.gd:2028–2032,2041–2065` and fixed upper-body mixing in A `people/player.gd:327–372` after
matching the held frame, blend edges and interrupted return. Keep the door clock. Store blend parameters
per instance, never in shared clip resources.

Use ordered
[SkeletonModifier3D](https://docs.godotengine.org/en/stable/classes/class_skeletonmodifier3d.html)
children as A `people/actor.gd:140–145` does. Remove the second post-clip loop in N `actor.gd:224–247` and
the extra final pass in N `fighter_host.gd:598–600` as their work joins this order.

1. Try [TwoBoneIK3D](https://docs.godotengine.org/en/stable/classes/class_twoboneik3d.html) with measured
   poles and end orientation first. Replace the triangle maths in A `walking/plant.gd:68–91`,
   `people/player.gd:469–502` and `gestures/serving.gd:86` on the new path. Keep target selection, reach
   clamping, ankle roll, palm offset and wrist limits. Compare bent, straight, crossed and unreachable
   targets on both rests before deleting a solve. The pole controls twist. It need not reproduce the
   measured hinge and skin weights in A `people/actor.gd:1234–1266,1752–1766`. Try
   [BoneTwistDisperser3D](https://docs.godotengine.org/en/stable/classes/class_bonetwistdisperser3d.html)
   on actual parent chains. Keep one specialised correction for unmatched branches or a failing hinge,
   with a failing example beside it. [CCDIK3D, FABRIK3D and
   JacobianIK3D](https://docs.godotengine.org/en/stable/classes/class_iterateik3d.html) iterate for longer
   chains. No such requirement for a knee or elbow.
2. Try [LookAtModifier3D](https://docs.godotengine.org/en/stable/classes/class_lookatmodifier3d.html) neck
   before head, configured forward axis, angular limits and damping. Delete duplicated target-angle code
   (A `people/actor.gd:1676–1708`, N `actor.gd:384–392`, V `people/person.gd:2118–2151`) where it matches.
   Keep glances, blinks, nods, rear-target easing and the sip constraint.
3. Keep
   [PhysicalBoneSimulator3D](https://docs.godotengine.org/en/stable/classes/class_physicalbonesimulator3d.html)
   and the existing [godot-active-ragdoll](https://github.com/DanilKhmyrov/godot-active-ragdoll) (MIT,
   pinned 09c62fd, A `reacting/README.md:10–14`). It supplies balance, impacts and recovery. Remove the
   duplicate fall simulation in V `people/tumble.gd:63`, `people/person.gd:613–647` only on proven Jolt
   profiles. Keep clip falls elsewhere. Leave the vendor tree untouched.

Also considered [ozz-animation](https://github.com/guillaumeblanc/ozz-animation)
([MIT](https://github.com/guillaumeblanc/ozz-animation/blob/master/LICENSE.md)). Its offline compression
and runtime sampling would add a C++/WebAssembly integration and another clip format. First measure Godot
libraries and the existing crowd atlas. No new runtime dependency or motion download.

## Public contract

Call the new factory `People.spawn(look) -> Person`, returning null on a bad required binding. `Person` is
a Node3D in `people/controller.gd`. `bind(figure) -> bool` takes a prepared figure and replaces it only on
success. A host with a CharacterBody3D attaches Person at identity under that body. A stage can use Person
itself. The host writes this transform. No animator track may target it. One world frame, metres, Y up,
forward −Z, right +X, radians, seconds. The origin on foot is ground between the soles.

| Call or value | Meaning |
| --- | --- |
| `step(dt, frame)` | Once per tick after external movement, or with sweep below. Frame has tick, world velocity, ground callable (world point to Y or NAN), air, lift, load, optional phase and detail. Read actual displacement for stride. |
| `reset(at, phase=0)`, `snap()` | Host places or teleports the owner, passes the resulting world frame, clears anchors, lag and pending travel. Snap resolves a cut without advancing the action clock. |
| `play(id, fade, rate)`, `pose_at(id, share)`, `went()` | Start a clip, hold a sample in [0,1], read local travel for the last tick. Expose `stride(id)`, `speed_of(id)`, `phase()` and `playing()`. |
| `gesture(id, seconds) -> bool`, `rest()`, `look(world_or_null)`, `mood(id, seconds, weight)`, `say(line, time)` | Independent requests. Unknown gesture leaves the current one alone. A timed line samples named mouth weights, brow and nod. |
| `sit(anchor, local)`, `stand_point(anchor, local, id)`, `board(anchor, local, share, id)`, `rise()`, `ride_from(provider)` | Seat surface under hips. Provider sampled once after suspension returns a world pelvis frame, left/right palm and sole frames, bend directions, lean, weight and optional upper clip. Explicitly distinguish pelvis from cushion. Empty releases. |
| `reach(side, node, grip, radius)`, `carry`, `pick_up`, `sip`, `put_down`, `drop` | Retain A actor arguments (551–649). Left and Right are anatomical. Grip is object-local, placement is world space. Objects remain host-owned. |
| `react(blow)`, `perform(sample)`, `change(look)` | Forward one blow, install or clear one limited pose callback, or redress atomically. Callback receives time, mapped pose and writable joint mask, never movement authority. |
| `forward()`, `socket(id) -> Transform3D`, `has_socket(id)`, `materials()` | Logical world heading and last completed world poses for eyes, mouth, hips, palms, soles and held items. Absent sockets have no valid sample. Camera uses measured eye offset until first sample. |

For root-motion clips supply `frame.sweep(delta) -> Transform3D`. It moves the owner synchronously and
returns the accepted world frame. A missing callback means external movement. Defer one-shot completion
until the last delta is consumed. Apply a sampled action in place when no mover accepts it. Expose
`request_landing(at) -> bool` on the host for seat exits.

Keep the game clock for `say`. A line is a sequence of timed weights. Sample deterministic blends from a
time or a seek, return neutral at end, and let a supplied audio envelope replace the synthetic jaw. Reuse
`staging/cinema.gd:106–113,196–226,337–349,442–463` for eyes, marks, hurry and final transforms. Factories
must give Cinema owned nodes. A temporary double stands in for a live actor. On placed, restore the
original at the returned frame. Abort restores its entry pose and visibility.

Emit `posed(tick)` after sockets are cached, `dressed` after rebinding, `finished(id)` once on success or
`cancelled(id)` once on interruption, and forward `fell`, `stood_up`, `died` once. Queue action results
after solving so listeners can start another action. Track requests by generation. Freeing a target,
changing seat, skip, cut or reset cannot complete an old request twice. Translate to legacy “stopped”
results (A `people/actor.gd:31–36,237–240`). Keep fight `act(id) -> seconds`, `pose(id)`,
`look_at_point(p)` in a thin adapter (A `fighting/README.md:24–33`). A gesture's bool is a different
result (N `actor.gd:128–133`, V `people/person.gd:95,309–315,506–513`).

### One frame and one mover

1. At a physics boundary choose one owner. Walker or fight host resolves collision, vehicle or mount
   supplies the final frame, Cinema places its own cast, or reacting takes the body through recovery. Stop
   the old mover first. On release transfer frame, velocity and phase, then reset anchors. Disable A actor
   `walks` and route **all** its exit corrections (246–292, 531–540) to the host as proposed landings. A
   blocked exit stays seated.
2. Advance one mixer manually. Retargeting is already baked. Extract root travel once, including the final
   partial clip. In driven mode consume none. For clip travel, split step at sampling so the mover can
   sweep and commit the requested delta before contacts. Use actual travel after the sweep. Never apply it
   again from a signal, held pose, seek, loop wrap or cut.
3. Apply bearing, gesture trunk and seated or boarding pelvis before knees. Compute supports, lower hips,
   solve each foot once. Seat targets override gait, air releases plants. Reuse the prior cushion depth,
   then measure cloth for next time (A `people/actor.gd:1057–1081`). Release a plant on lost
   support. Use root height for missing ground. Store moving plants relative to their support.
4. Sample the gesture and performance masks, free-arm pose and torso reach. Apply bounded look, nod and
   sip head motion before solving hands that follow the mouth. Resolve each arm once, then fingers, wrist
   limits and skin twist. Physical override beats action contact, which beats seat grip, which beats idle
   gesture. Explicit release frees a hand for a cup.
5. Layer flinch on unclaimed bones. Capture the target before the simulator, then run its existing guards.
   During a fall suppress plants, grips and gaze. Restore from physical hips, check clearance, blend back
   and reset. The reaction path borrows the mixer, never creates another player or calls `Body.go`
   alongside a walking host (A `reacting/body.gd:68–101,332–374`). In this path move flinch
   from slot zero (84–85) to immediately before target capture. Preserve the final recovery
   correction. Enable Jolt only on normalised, unscaled humanoids with an actual Hips joint
   (71–75,236). Use the recorded fall until a Bip01 profile passes that gate.
6. Use [Skeleton3D](https://docs.godotengine.org/en/stable/classes/class_skeleton3d.html) manual modifier
   mode and one advance per drawn pose. Read final bones in `skeleton_updated`, before temporary
   modifications are restored. Never assume `advance` has flushed deferred work. Publish sockets together,
   then update attachments, shadows and camera. Fixed-step hit windows use timed contact data, never the
   number of renders. Tag samples to reject stale callbacks. Process all simulation beats even if several
   precede one draw.

## The half turn and the callers

Let H be a local rigid yaw of π, no translation. In a neutral pose the old +Z model is at **world root ×
H**. Keep import correction, visual lag, shoe lift and body scale below that pivot. A model already facing
−Z gets identity. Never negate one axis, mirror left/right names or rotate a camera. A legacy absolute
model frame M gives root M × H. A root-local point or direction in the old frame takes H (x and z change
sign). A relative motion D takes **H × D × H⁻¹**, including A `people/actor.gd:398–424`'s last step. Pure
yaw deltas keep their sign. World points, normals and velocities stay put.

At the legacy boundary pass `seat_local × H` into sit, sit_down, drive, board and stand_point. Return
`old_stand_world × H` to the mover. Preserve the seat's roll, pitch and origin. Do the conversion before
the old lateral step-out (A `people/actor.gd:688–696`), including exit via rise. Local wheel, pedal, grip
and door coordinates stay in their object's frame. Forward is `-global_basis.z.normalized()`, yaw towards
d is `atan2(-d.x,-d.z)` after flattening. Keep yaw for a zero vector. Convert through a rotated parent.

**Measured outside the game.** A double-precision script compared `W H D` with `W (H D H⁻¹) H` for yaw 0
through 355° by 5°, pitch .14 rad and bank −.32, 0, .32 rad. D translated (.15, .02, .70) m and turned
by (.08, .13, −.05) rad about X, Y and Z (matrix product Rx Ry Rz, also used for W).
Worst matrix error below 1e−14 in 216 cases. Using D directly missed by 1.432 m. A
second half turn reversed the face in all 216.

Composing the rest transforms in A `assets/people/players/{pf,pm}/rig.glb.bin` put left Toe0
ahead of Foot by +131 and +136 mm along model Z. Left minus right hand X was +424 and +541 mm.
Those signs confirm that H turns both forward and lateral axes correctly on the shipped bodies.

### Search ledger

Searched tracked GDScript at the pins (603 A, 147 N and 299 V excluding vendored engines in games).
Followed factories and aliases through callers, tests and tools. Also checked scene references and bake
axes. Re-run before each pin. Search terms include `people/(actor|player|people)`, `\.person\(`,
`Body.new|load\(BODY\)|Plant|stand_point|\.sit|\.board|\.drive|went\(`,
`basis\.[xz]|atan2|looking_at|look_at|rotation\.y|HALF_TURN|PI|FORWARD|BACK`,
`heading|facing|_world\(|\.seat\s*=|\.perform\s*=`. Counts below are affected call sites or explicitly
labelled families, excluding comments. Counts cover the checked revisions. A dynamic call assembled from
strings still needs the runtime assertions. Check the raw callers again with
`git grep -nE 'people/(actor|people|player)\.gd|\.(person|stand_point|sit_down|_world)\(|HALF_TURN|global_basis\.z' -- '*.gd'`
and follow renamed wrappers. Exclude the game's pinned addon copy.

**A.** One Actor construction (`people/people.gd:290,366`), one library caller
(`people/visitors.gd:149,165`), one opposite-basis assertion (`tests/anka_cast.gd:92`). Remove that
visitor turn only for spawn. Three seat calls in `people/props.gd:139,145,178`. Supply H for the +Z chair
(67–76), `driver() × H` for both driver uses (126–127). Keep the two car placements (142,172). The same
five scripts for actor, player, props, visitors and reactions in N `game/addons/anka_world/` match A byte
for byte (compare `people/actor.gd:2`, `people/player.gd:2–3`, `people/props.gd:139`,
`people/visitors.gd:165`, `reacting/body.gd:360,373`). Replace by pin only.

* Two +Z reaction decisions in `reacting/body.gd:360,373`. Add explicit root convention to the old
  constructor, default legacy. Use −Z on bind. Five old constructions stay legacy until adapted, in
  `tests/anka_reacting.gd:134,630` (heading and body-local checks 197,227,386,397,417,497),
  `tests/anka_blows.gd:166`, `tools/impact/block_run.gd:167` and `tools/weapons/range_people.gd:29`.
  Verify turned get-ups through `reacting/ragdoll/active_ragdoll.gd:1828–1841`, which already includes the
  model offset. One Plant default (+Z, `walking/plant.gd:33–34`, `tests/anka_walking.gd:792`). Pass
  FORWARD for a root, BACK for a +Z figure.
* Five existing inner turns in `people/player.gd:192,195,229,358,410` move to the binding. Keep all five
  −Z Player users unchanged (`tests/anka_player.gd:2,53`, `tests/anka_player_views.gd:3`,
  `tests/anka_take_ride.gd:7`, `tests/anka_gestures.gd:3`, `tests/assets.gd:19`). Preserve the imported
  wrist and lip axes (`gestures/serving.gd:43–51`, `gestures/window.gd:149–153`, `tests/anka_gestures.gd:106,171`).
  Keep model +Z in `fighting/motions.gd:2,179–226`, `tools/reacting/make.gd:273` and
  `tests/assets.gd:159`. Freeflow consumes a world heading (`fighting/freeflow.gd:71,100,127,155`).
* Zero changes to seat supports (`props/bench.gd:6`, `streets/venue.gd:232–235`), `streets/driver.gd:244`,
  `streets/fleet.gd:613,865–896`, `streets/ride.gd:630`, `people/walking.gd:168`, `people/crowd.gd:10`, `people/standing.gd:8`,
  `people/seated.gd:8`. Keep the two scene conversions `staging/cinema.gd:210,453`. Authored degrees face +Z at
  zero (`staging/talk.gd:150`). Walk and skip already use −Z (cinema 315,436). Never convert returned
  `left` a second time.

**N.** One direct engine factory (`wardrobe.gd:359–370`), one visitor injection (`life.gd:66–72`). Ask for
an inert figure for the former. Update the two opposite-facing assertions in N
`tests/shore_people.gd:42,94` only at that pin. Read the public clip phase and playing state in place of
`actor.player` (43,95–97). Four model turns (`actor.gd:74,268`, `astride.gd:45,87`) collapse to H plus
lag. Keep helmet fit (161), sheet and suspension (8,68–77). No outer flip in `shoulder.gd:82`,
`guards.gd:159,445,489`, `strangers.gd:216,265,319`, `missions.gd:135,305`, `dates.gd:60` or
`tests/test_actor.gd:77–79`. Keep scene degree conversion at `scenes.gd:239` and the stage boundary.

* One +Z fighter host. Change face and heading together (`fighter_host.gd:205–210`), retain lag below H
  (226,334), add π to legacy yaw on entry (417), use −root X for the old throw spin (871).
  Keep four spawn calls `arena.gd:198,348`, `street.gd:188–190,384` on that adapter. When those
  producers send −Z yaw remove the adapter and camera compensation (219) together.
  Convert both kerb rows (`arena.gd:917,920`)
  at seat lookup (`fighter_host.gd:276–282,1003`), never the fallback current transform.
* Two reaction hosts `fighter_host.gd:569–590`, `knocks.gd:31–45`. Remove the paired conversions in
  `knocks.gd:93,111` with that host. Supply the current heading at `sandbox.gd:654` instead of default
  zero. Keep `tests/test_bears.gd:53` on legacy. Update `tests/look_swing.gd:140` and
  `tests/test_arena.gd:287,333,1014,1050,1162–1184,1221–1222` to compare in the model frame or place the
  pair facing each other.
* Keep +Z figure maths in `actor.gd:175–176,236–242,273,294`, `feet.gd:613,640,689`,
  `footwork.gd:120,146,156,163–172`, `gestures.gd:14`, `forms.gd:19,130–133`, `meal.gd:50,68`,
  `strangers.gd:295,308`, `people/swing.gd:158,248–249` and `tests/test_actor.gd:197`,
  `tests/test_swing.gd:58`, `tests/look_strangers.gd:71–73`, `tests/look_people_town.gd:37–51`.

**V.** Zero +Z outer Person roots to change. Three internal placements (`people/person.gd:831,1603,1607`)
become one binding with carry and turn offsets. Keep reel, fall direction and movement
(531–533,669–680,1996), the separate arms rig (`people/arms.gd:46–47`) and +Z authored strikes
(`people/fight.gd:6`). Keep three authored yaw conversions (`game/cinema.gd:323`,
`game/scenes.gd:146,189`), scene travel and falls (`game/cinema.gd:410,427,520`),
`game/people/walker.gd:111,232,344`, `game/player/player.gd:787–794`, `game/player/fight.gd:2110`,
`game/player/view.gd:651–653`, `game/riding/riding.gd:694,1084–1086` and `people/ride.gd:58,118–120`.
Portrait yaw is framing (`ui/portrait.gd:41`).

V has **52 lines in 25 files** calling the private model frame (`people/person.gd:2271–2272`). Keep that
frame during migration, then read sockets or the explicit model transform. File and line ledger follows.

| V directory | Callers |
| --- | --- |
| game | cinema.gd:561, people/knockback.gd:297, player/fight.gd:1799 |
| game/sets | drop.gd:101,243, first_light.gd:246,384,398,408,442,463,512,634, hands.gd:79,96,124,128,136,151,157,201,251, last_call.gd:124, shelter.gd:96, squad.gd:599,624, tea_carrier.gd:41 |
| people/v25 | carry.gd:44, contact.gd:239, defence.gd:130, ground.gd:96, motion.gd:239,276,285,287,293,295,309,449,568, partner.gd:352, sweep.gd:36,71, watch.gd:15 |
| ui | intro.gd:208 |
| tests | game_fight.gd:687, game_first_light.gd:154, hand_views.gd:86, mouth_views.gd:135–136, people.gd:20, squad_views.gd:47 |

V also has 11 seat assignments including clears (`game/riding/company.gd:85,183,189`,
`game/riding/riding.gd:533,555,593,1109,1130,1773`, `game/sets/first_light.gd:128,698`) and seven
performance assignments (`game/sets/mime.gd:34,51`, `game/sets/last_call.gd:41,137`,
`game/sets/first_light.gd:105,127,699`). Restore the former hook on every exit.

## One figure binding and three levels of work

`people/figure.gd` holds model, model-to-root transform, optional skeleton, bone indices and rest bases,
socket offsets, shape channels, sole and palm measures, motion scale, libraries and capabilities. Resolve
once. Validate finite lengths, handedness, track targets and required chains before swap. Bind MHR, Bip01
and crowd through the same `bind`, `sample`, `socket` and `release` operations. Branch at bind time. Do no
per-frame name searches. A missing optional finger or face disables that channel. Reject a missing
required leg, report the joint once and keep the last good figure. Redress rebinds surfaces, soles, hair
and sockets without resetting the action.

* Default to scan-fitted [Meta MHR](https://github.com/facebookresearch/MHR) (Apache-2.0) on humanoid
  names. A `people/people.gd:283–366` assembles the unturned rests, A `people/part.gd:1–26` carries the
  library. Keep its measures and extra twist channels. Rights for scans and clips are separate.
* Bip01 needs two maps. Both shipped A player GLBs have 80 unique skin joints, no names containing Twist,
  seven clips of 86 channels each and rotated pelvis rests. Walk has 56 constant output arrays in pf and
  62 in pm (decoded GLB JSON and compared every sampler output row to its first). Preserve constants and
  RESET coverage. Map Bip01_L_Hand and the spaced names separately (A `fighting/motions.gd:35–38`, V
  `people/v25/atlas.gd:4–17`, `people/stock.gd:315–335`). Bake scale into rests, skin and collision for
  physics. V `people/person.gd:828–832` uses nonuniform visual scale.
* Use an immutable AnimationLibrary per pack, rest/path fingerprint and namespace (base, fight, gesture).
  Cache gait and contacts by clip digest, proportions and soles. Keep old GLB, Part and V
  `people/stock.gd:127–131` readers. H alone invalidates **no** mesh, bind or clip. For changed rests,
  names, paths or scale rebuild affected tracks, motion scale, stride, foot windows, fight bakes, grips,
  twist, sockets and physical profiles. Refit cabin, door, pedal, serving and window data on a new figure
  or vehicle (A `tools/people/player.py`, `tools/people/gestures.py`). Version fits by both digests.
  Rebuild crowd bone textures, rider poses, helmets and standing/seated meshes only for changed inputs
  (`tools/people/crowd.py:14–17,123,227`, `tools/people/stand.py:146`, `tools/people/seat.py:6,31`). Retain licences and hashes with
  packs.
* Near costs one mixer, up to four limb solves, floor probes, face and active constraints per drawn
  person. Prepare expensive skin grips once. Keep FULL inside 12 m with 15% hysteresis, LIGHT outside,
  HIPS offscreen where safe (A `people/actor.gd:69–76,938–956,978–988`). HIPS still advances actions and
  carried things. Pin player, contacts, performances and falls to full. Account for mirrors and shadows.
  On Compatibility use Passes for fixed shapes and resting bodies, wake before change (A
  `people/README.md`).
* Far binding is a row (id, world frame, clip, phase, tint, helmet), zero skeletons, IK or face updates.
  Batch in A `people/crowd.gd` or keep the single still mesh. Start visitor swaps at 30 m in, 36 m out (A
  `people/visitors.gd:13,200`). Preload, transfer phase and feet, snap, then swap atomically. Keep one
  collision owner. Never demote an active grip.

### Player remains a facade

Keep A `people/player.gd:53,156–218,281–327` open, warm, step, cut, beside, rig access and finished(how).
Translate foot, seat, car, in, out and astride. Keep first-person shadow-only head, whole-body shadows,
shoe patch, lift, load, stopping and pivot steps, rim sample, separate entry and exit tracks, safe
landing, pillion and fork. One 1.56 s clock drives door and pose. Disable Ride's door timer for its
duration and restore on every exit. Preserve old synchronous post-step gesture callers on the old path
until they move into the ordered pass. Remove duplicate blink, walk, IK and pose code after parity.

## Slices and proof

Use two invented fixtures throughout. A flat workshop has a short humanoid, left door, bench and cup. A
banked ferry has a tall rotated-rest figure, moving saddle, bar and stepped deck under a turned parent. In
1 use two unturned rest rigs of different heights, then add the rotated rest in 2. Use synthetic bones and
clips, then approved packs in built games. Each numbered test runs in both. First see it fail on the
listed fault. Capture the named views at fixed seed, lens, time and pose in Forward+ and Compatibility,
compare with the old build and matched reference photographs where available, and watch the transitions in
motion. Deltas below are proposed acceptance gates.

1. **One visitor.** Own `people/controller.gd`, `people/people.gd`, `people/visitors.gd`,
   `tests/anka_cast.gd`. Opt one row into spawn, put an existing idle Actor under H with walks off.
   Forward floor_at, snap and mingle to the child and leave the legacy branch unchanged. Feed the real
   Actor an invented MHR-shaped Part with Idle and an asymmetric toe marker on each floor. Keep the
   original fake for delayed load and eviction. Approach, turn away and return. Assert one block, one body
   and toe-forward dot above .99. Inject the old visitor turn. Capture front and side across the swap. No
   game deletions.
2. **Both skeletons and travel.** Own `people/figure.gd`, `people/actor.gd`, `tools/people/`,
   `tests/anka_person_motion.gd`. Split binding, mixer and proposed movement. Walk, turn, sweep into a
   wall, change clothes, stop. Check final delta exactly once and hand reset after Drive. Inject raw D and
   a stripped constant. Capture overhead paths and open fingers. Keep both games pinned. This fixes the
   frame and socket API for parallel work.
3. **Feet and hands.** Own `walking/plant.gd`, `people/feet.gd`, `people/wrists.gd`,
   `tests/anka_person_contacts.gd`. Take N `feet.gd:149–179,322–375,410–506,674–857` support and stance
   rules, `wrists.gd:168–214,233–314,395–441` limits, regrip and shapes. Walk, reverse, pivot, jump and
   grip. Measure planted drift in support space and reachable palm error (target ≤1 cm each), zero
   overextension. Inject a stale plant and reversed elbow pole. Film soles and wrists. Replace N
   feet/wrists internals with delegates when both hosts pass.
4. **Conversation.** Own `gestures/sequence.gd`, `people/expression.gd`, `people/words.gd`,
   `staging/cinema.gd`, `tests/anka_person_scene.gd`. Take N `gestures.gd:173–279`,
   `people/life.gd:84–97,144–223` and `people/words.gd:47–109,169–200` timing. Supply language rules and
   exceptions as pack data (255–491). Play, interrupt, hurry and skip. Assert closed lips at end, free
   hand only, same final placement and one result. Inject a running second clock. Capture mouth, hand and
   eyeline. Replace N `actor.gd:128–147,224–247` and those shared algorithms, keep local gestures and
   dialogue (N `scenes.gd:420,548`).
5. **Seat and rider.** Own `people/seat.gd`, `people/player.gd`, `people/props.gd`, `gestures/serving.gd`,
   `gestures/window.gd`, `tests/anka_player.gd` and `tests/anka_take_ride.gd`. Board, cut twice, turn the
   bar, lower one foot, borrow and return the passenger. Check one finish, door shut, no pivot jump and
   reachable contacts within 1 cm. Inject double suspension and a freed provider. Film both door sides,
   steering lock and saddle from behind. Replace N `astride.gd:34–46,61–128` pose work. Keep outfit and
   helmet selection. Accept V `people/ride.gd:40–77,120–140` targets through a translator. No horse
   simulation here.
6. **Hit and recover.** Own `reacting/body.gd`, `fighting/figure.gd`, `tests/anka_reacting.gd` and
   `tests/anka_fighting.gd`. Face a rival, swing, fall, attempt a blocked rise and recover clear. Assert
   one hit, one mover, correct front/back and no planted foot on a falling body. Inject a second mixer and
   reversed heading. Capture overhead impact and low side get-up. Replace N `fighter_host.gd:573–600`
   setup, `footwork.gd:163–172` duplication and `knocks.gd:31–45` binding. Keep the host's rules. This
   opens row 14.
7. **Switch one game at a time.** Own `people/crowd.gd`, `tests/anka_person_handoff.gd` and separate
   consumer pins. Replay crowd → walk → talk → ride → fall → reload on both sets, then on each game's
   route. Inject stale load completion and a legacy fighter yaw fixture. Check phase, identity, sockets,
   one body, one result and rollback. Film the same view through the whole route, including a mirror and a
   hard cut. Remove N `actor.gd:69–107,224–274` controller and `wardrobe.gd:359–370` stop logic, then its
   delegates. Next replace V `people/person.gd:819–840,1927–1979,2008–2065` pose loop and
   `people/tumble.gd:63` where supported. Retain local styling, actions and providers behind the same game
   API. Preserve V `people/person.gd:315–365,434–459,575–586,765–778` duration, pair/strike sampling and
   head, mouth and grip queries through the bridge. Keep N `scenes.gd:302,420,548` as a factory and mark
   translator. Move remaining model reads in the ledger before dropping that shim.

### Landing and limits

After 2, build 3 and the line sampler in 4 independently. Seat target conversion and the fight adapter can
proceed alongside them. One owner integrates the modifier order in `people/controller.gd`. Keep all game
removals until 7, including those listed against earlier slices. Land contacts before enabling 4–6. Keep
old `People.person`, Player and Body defaults through all pins. Opt in by factory and host, never a global
switch. Prefer one actor per spawn, no shadow controller. Keep adding new caller tests while games ship.
Recheck the ledger at each merge, land upstream, then pin the landed SHA. Switch N visitors and scenes
first, play and fights last, then repeat for V. Test copied saves. Only convert explicitly tagged legacy
+Z records on read. Keep old readers and write a new copy, never mutate an installed trip. Roll back the
factory and pin together. Remove old implementations only after no consumers remain.

The plan sets work limits, with no target timings claimed. The existing Compatibility baseline in A
`people/README.md` reports 5.1 ms for shapes and bones together in one 18.3 ms fight frame on M2, rising
to 12.6 ms. Treat that as a reason to profile skinning separately from GDScript. Alternate old/new/new/old
builds on an M2 and a phone running WebGL Compatibility. Hold camera, density and route fixed with one
close actor, two fighting and 100 distant. Record ranges, median and p95 frame and pose time, first-use
stalls, draws, peak memory, pack bytes and active skeletons. Require zero extra far skeletons and no
repeatable regression outside baseline noise. Count missing cases, reject skipped touched paths and blank
frames. Record evidence, costs and limits in each module README and change log. Review each finished batch
and fixes.

Full fight rules, horse and vehicle motion, camera selection, shot content, new scans and language
dictionaries remain separate. Rows 15 and 18 can use the seat and socket contracts without waiting for
both pins. No private inputs or game-specific identifiers belong in shared code or fixtures.
