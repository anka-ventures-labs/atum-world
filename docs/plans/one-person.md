# One person for all games

Plan for [row 12](../BACKLOG.md#people). Godot 4.7.2. Reviewed and mended on 2 January 2027.
It is written for a builder who was not here. Read down to [the slices](#the-slices), then take one.

Today there are four people controllers and a fighter, and they do not face the same way. At the end there is one.
Its front is -Z. Different bodies hang under it. Every game keeps running on the way there.

## Where things are

A letter says which repository a path is in. The number after the colon is the line.

| Letter | Repository and commit | Paths start at |
| --- | --- | --- |
| A | Atum World `fb03f328`. Nothing cited here has changed on `integrate/one-foundation` up to `4306d903` | `addons/anka_world/`, or the root for `tests/` and `tools/` |
| N | Novino `6d14387a` | `game/place/`, or the root for `tests/` and `docs/` |
| V | Veil `7e5557ae`. Its main has moved on since, to `b904774b` | its root |

Lines move. Read the place again before you change it. [Appendix B](#appendix-b-how-to-find-the-callers-again) has the searches.

| Controller | Front of the root | Who runs on it today | What it is best at |
| --- | --- | --- | --- |
| A `people/actor.gd` | **+Z** | `visitors.gd`, for people of a library that is not in any repository. Novino takes its bodies and switches the rest off (N `wardrobe.gd:356–371`) | Sitting on a cushion, holding, drinking, getting in and out |
| A `people/player.gd` | -Z | The player in a car and on a scooter, one fixed body | Car doors, scooter |
| N `actor.gd` | -Z | Everybody on foot in Novino: 11 places make one | Walking, feet, wrists, gestures, talk |
| N `fighter_host.gd` | **+Z** | Novino's fights | Blows, falls |
| V `people/person.gd` | -Z | Everybody in Veil | Seats and scenes from outside, sword fights |

So three of the five already face -Z. Only A's actor and Novino's fighter have to turn.

No test runs A `people/actor.gd`. `tests/anka_cast.gd` puts a stand-in in its place. That is why slice 1
begins with a made-up body: nobody can change 1,774 lines safely without one.

## Rules that hold in every slice

1. **The front is -Z.** The origin is on the ground between the soles. Metres, seconds, radians, Y up.
   Left and right are the person's own.
2. **The host moves the person. The person never moves itself.** The host is a walker, a guard, a scene or
   a fight. It writes `global_transform`, then calls `step(dt)` once. The person looks at how far it came
   and walks by that. Novino does this today (N `actor.gd:3–4,249–274`).
3. **The half turn is in one place**: between the person and its figure. No host turns anybody by half.
4. **When `step()` returns, the bones are final.** A host may read a hand at once. Both games do
   (N `actor.gd:167–176,218–221`, V's 52 reads in [appendix A](#veil)). Only a body that physics holds
   changes after that.
5. **One owner at a time.** While `reacting/body.gd` lets somebody fall and rise, it moves the character
   and plays the clips. Nobody calls `step()` then. Afterwards the host calls `reset()` and goes on.
6. **Engine first, then one game, in the same slice.** A slice is done when a game runs on the shared part
   and its own copy is gone. Copies that wait for a big switch at the end drift apart.
7. **Old callers keep working.** New behaviour comes with a new name or a setting whose default is the old
   one. A game rolls back by taking its old pin. No save changes: nothing of a person is saved.
8. **No game's names in shared code**, no language, and no fixture with a real person.

## Facing: the sums

H is half a turn about Y: `Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)`. H × H is no turn at all, so H is
its own inverse.

| You have | You want | Do |
| --- | --- | --- |
| A root that faces -Z | The model that faces +Z | `root × H`. The model is a child with the transform H |
| The place M of an old +Z root | The new root | `M × H` |
| A seat that faces -Z, in the space of a thing | What A's `sit`, `sit_down`, `board`, `drive`, `stand_point` want | `seat × H` |
| What A's `stand_point` gives back | Where the host stands | `it × H` |
| A step D in the model's space, as `went()` gives it | The same step in the root's space | `H × D × H` |
| A yaw that made +Z look somewhere | A yaw that makes -Z look there | `yaw + PI` |
| A turn by so much | The same turn | Nothing. It keeps its sign |
| A direction d | The yaw that looks there | `atan2(-d.x, -d.z)`. Keep the old yaw if d is zero |
| A point, speed or normal in the world | | Nothing |

Body scale, shoe lift, the import's own turn and the lag of a turn stay below H. Never negate one axis.
Never swap left and right.

Checked outside the game in 216 positions, banked and pitched: `M × D` against `M × H × (H × D × H) × H`
is off by less than 1e-14. D used without H misses by 1.43 m. The two player bodies in `assets/` have the
toe ahead of the heel along +Z and the left hand at +X, as H needs.

Checked again in Godot with A's real actor on made-up bones: see [appendix C](#appendix-c-what-was-tried-in-godot).

## What Godot does, and what it does not

Use `AnimationPlayer`, advanced by hand: it writes the bones at once, so rule 4 holds. Use `BoneAttachment3D` for things
and hats, and Godot's physical bones through `reacting/body.gd`.

Do **not** use `TwoBoneIK3D`, `LookAtModifier3D`, `BoneTwistDisperser3D` or the manual mode of `Skeleton3D` here. Each was
tried, and [appendix D](#appendix-d-looked-at-and-not-used) says what it did. Nobody writes a new solver either: N `feet.gd`
solves legs and N `wrists.gd` solves arms, on any skeleton with Godot's humanoid names.

Traps, all seen in 4.7.2:

- `advance()` moves a **paused** clip on. To hold a pose, `seek` to it in each step.
- Call `reset_bone_poses()` before `advance()`. Otherwise what was added last time stays in bones without a track.
- Bones read after a modifier has run are only right inside `skeleton_updated`. Godot puts the old pose back after it.
- A lambda in GDScript copies a local number. A test that counts in a lambda needs an array.

## What the person can do

`people/controller.gd` is a `Node3D`. The names are Novino's, since its 11 places use them already. A name
comes in the slice that needs it and not before.

| From slice | Name | What it does | Who needs it |
| --- | --- | --- | --- |
| 1 | `figure` | The body below the half turn. It faces +Z | all |
| 1 | `People.spawn(look) -> Person` | A library person who stands and lives by itself. Null if the library lacks a part | visitors |
| 4 | `setup(figure, clips, ground)` | Takes a body and a library of clips. From now on `step()` moves it | Novino |
| 4 | `step(dt)`, `reset()` | One picture, after the host has moved it. `reset()` after a jump to somewhere else | all |
| 4 | `goes_on(velocity, share)` | Has walked like this before anybody looked. For the change from the far crowd | strangers |
| 4 | `floor_at`, `air`, `poses` | Height of the ground at a world point. Off the ground. False leaves the bones alone, for a game that plays itself without a screen | walker, tests |
| 4 | `act(id, seconds) -> bool`, `rest()`, `doing()`, `sits(id, share)` | Gestures. False for one that nobody taught, and nothing changes | scenes, strangers |
| 4 | `look(point or null)`, `eyes() -> Vector3` | Where to look. Where the eyes are, for cameras (`eye_of` in A `staging/cinema.gd`) | scenes, row 18 |
| 4 | `mood(id, seconds, much)`, `talking`, `says` | Face. `says` is a line of slice 3. Whoever runs the clock of the words moves it on | scenes |
| 4 | `hold(thing, hand)`, `palm(hand)`, `lays(place, share, hand)` | Things in hands | scenes, meals |
| 5 | `seat`, `perform` | Two callables, as in Veil: V `people/person.gd:199–204` | scooters, horses |

Everything else is left out until a game asks. [Appendix E](#appendix-e-left-out-and-what-would-bring-it) says what and when.
What a library body can do beyond this stays reachable as `person.figure`, in the old frame.

Inside one `step()`, always in this order:

1. How far the host moved us. From that the speed, the clip and the share of the stride. A step
   over 0.8 m, or over 12 m/s if that is more, counts as a jump, as in N `actor.gd:256`.
2. `reset_bone_poses()`, then the clip.
3. Hips and back: breath and what the gesture does, or the seat.
4. Legs: `feet.step()`. Not while seated.
5. Head.
6. Arms and fingers of the gesture, or of the seat, then what is held.
7. `perform`.
8. `wrists.limit()`. Nothing may turn a hand after it.
9. Face.

## The slices

| Slice | Gives | Needs | Can run beside |
| --- | --- | --- | --- |
| [1](#slice-1-one-visitor) | A made-up body for tests, and visitors on the new root | nothing | 6 |
| [2](#slice-2-feet-and-wrists) | Novino's feet and wrists, for everybody | The made-up body of 1 | 1, 3, 6 |
| [3](#slice-3-words-faces-gestures) | Words, faces and gestures, for everybody | The gestures need the wrists of 2 | 1, 2, 6 |
| [4](#slice-4-the-step) | The one step. Novino on foot and in scenes | 1, 2, 3 | 6 |
| [5](#slice-5-seats) | Scooters, and the seat that row 15 needs | 4 | 6, 7a |
| [6](#slice-6-fighters-turn-round) | Novino's fighters face -Z. Opens row 14 | nothing | all |
| [7](#slice-7-veil) | Veil on the shared person | 4, 5 and row 31 | 6 |
| [8](#slice-8-the-old-ones-go) | The old ones go | all | nothing |

One builder takes 1, then 4, then 5. A second takes 2, then 3. A third takes 6.
The first commit of slice 1 is only the made-up body. Merge it on its own, so that 2 and 3 can start.

**Before the first game switches:** row 1 of the backlog has to land. Novino is pinned to `e5fad2e4` and
cannot take one file alone: a pin is the whole engine. Until row 1 lands, build and merge the engine half
of slices 1, 2, 3 and 6. Branch from `integrate/one-foundation` until then, because `main`
lacks some of what is used here. Keep Novino's half ready in a branch. Veil also waits for row 31, since it is
some 800 commits behind and has none of these modules.

---

### Slice 1: One visitor

**Goal.** A library person stands at the shore under a root that faces -Z. Nobody else notices.

**Files.** New: `people/controller.gd`, `tests/person_fixture.gd`, `tests/anka_person.gd`. Changed:
`people/people.gd`, `people/visitors.gd`, `tests/anka_cast.gd`, one entry in `tests/run.sh`, `people/README.md`.

**Steps.**

1. Write the made-up body. It is a `Part` (A `people/part.gd`) with bones and clips from numbers, in two sizes,
   0.8 and 1.1. [Appendix C](#the-made-up-body) lists the bones and clips that A's actor asks for. It was
   built for this review in some 90 lines, and the actor runs on it. **Merge this first.**
2. Write `controller.gd`: a `Node3D` that holds `figure` under H. Nothing more.
3. Add `spawn(look)` to `people.gd`. It calls `person(look)`, sets `walks` to false and puts the actor under
   a new person. `person(look)` stays as it is.
4. In `visitors.gd:145–172` use `library.spawn` if the library has it, and add no turn. Otherwise use the old
   lines, with their turn (165). `floor_at`, `mingle` and `snap` go to the figure.
5. Do **not** offer `sit`, `stand_up` or `board` on the person. See the trap below.

**Trap.** `walks = false` does not stop A's actor from moving itself. `stand_up` and `_leave` still do
(A `people/actor.gd:255–292,531–540`). Under a person, the figure got up 0.315 m away from its root. Visitors
only stand and talk, so they never do this. Whoever adds seats for library people later takes the movement up
in one place after each tick: `root = root × figure.transform × H`, then `figure.transform = H`. That was
tried and lands the root in the right place and facing the right way.

**Test** `tests/anka_person.gd`, with the real actor and both sizes, under a parent that is turned and raised:

- The toe is ahead of the heel along the root's -Z. The product of the two directions is over 0.99.
- After ten seconds, going far away and coming back, `figure.transform` is still H.
- There is one body and one block in the way, before, during and after the change.
- `tests/anka_cast.gd` keeps its stand-in for late and cancelled loads, and gets a second one with `spawn`.

**Faults it must catch.** Leave the old `rotation.y = PI` in: the product was -0.997. Set `walks` to true and
play a clip that turns: the figure left its root by 0.45 m.

**The game.** Novino gets it with its next pin. In the same pull request change four places in N
`tests/shore_people.gd`: the sign in 42 and 94, and `actor.player` in 43 and 95–97 becomes `actor.figure.player`.

**Done when.** The `picture` part is green. A front and a side picture across the change are the same as
before. Novino's `shore_people.gd` passes with and without the library.

---

### Slice 2: Feet and wrists

**Goal.** N `feet.gd` and `wrists.gd` live in the engine. Novino runs on them and looks exactly the same.

**State.** The engine half is built. Both files and `tests/anka_person_contacts.gd` are here, equal to Novino `6d14387a` in every bone over 600 steps. Compared again with Novino's `main` after release seven (`8d5a8945`): `wrists.gd` had not changed, `feet.gd` had gained the rim of a thin heel, which is here now. Left: step 3 there.

**Files.** New: `people/feet.gd`, `people/wrists.gd`, `tests/anka_person_contacts.gd`, one entry in `tests/run.sh`.
In Novino: `feet.gd`, `wrists.gd`.

**Said by Novino on 2 January 2027.** Take both files from Novino's `main` after its release seven, not from `6d14387a`.
Nobody changes them there until then. Novino next gives women near the camera heels. No such height exists in
`feet.gd`: it reads the sole from the drawn shoe. The agreed name is `heel`, a field in metres, 0 unless set, set once for a body.

**Steps.**

1. Copy both files. Change only comments that name Novino's files. They load nothing else, and both ran
   on the made-up body without the game.
2. Write the test.
3. In Novino, after the pin, make each old file one line:
   `extends "res://addons/anka_world/people/feet.gd"`. Five scripts preload the old paths:
   `actor.gd`, `astride.gd`, `footwork.gd`, `gestures.gd` and `people/stock.gd`. Types, inner classes and static tables go through such a line. That was tried.
4. Later, in any quiet hour, point those scripts at the new path and delete the two lines.

**Mind.** `feet.step()` takes the **figure's** transform, which faces +Z, and not the person's (N `actor.gd:236–242`).
It wants it without scale. The feet hold what they stood on in the world, so a moving deck needs `reset()` or
is not for now.

**Test.** Flat ground, a kerb of 0.15 m and a turned parent. Walk, stand, turn on the spot, jump to another
place. Two sizes. **Measure from the bones and not from `feet.sole()` or `wrists.angles()`**: a module that is
wrong about itself would agree with itself. N `tests/measure.gd` shows how.

- A foot that bears weight moves less than 5 mm. First check that it did bear weight and that feet did lift.
- No sole is under the ground.
- A palm is within 1 cm of a place it can reach. For a place out of reach the arm is straight and no number is broken.
- No wrist is over its limit, and some wrist was over it before `limit()`.

**Faults it must catch.** Hand in the person's transform in place of the figure's. Call `feet.step()` before
the clip. Skip `reset()` after a jump. Swap the elbow sides.

**The game.** In Novino drive the old and the new files with the same 600 steps, for a walk, a turn and a
fight, and compare every bone. They must be equal. Then N `tests/test_actor.gd` and `test_arena.gd`.

**Done when.** The bones are equal, Novino's own 1,298 lines are gone and the cost is the same.

---

### Slice 3: Words, faces, gestures

**Goal.** What makes Novino's people talk lives in the engine. Novino looks the same.

**State.** The engine half is built. `people/words.gd`, `people/face.gd` and `gestures/play.gd` are here, equal to Novino `6d14387a`. Compared again after release seven (`8d5a8945`): the words had not changed, the height of the table is `table_at`, the tray is `serve()`. Left: Novino's half.

**Files.** New: `people/words.gd`, `people/face.gd`, `gestures/play.gd`, `tests/anka_person_talk.gd`.
In Novino: `people/words.gd`, `people/life.gd`, `gestures.gd`.

Three small moves, in any order. The gestures wait for `wrists.gd` from slice 2, the other two for nothing.

**Said by Novino on 2 January 2027.** Take the text from Novino's `main` after its release seven. By then `gestures.gd` also has a tray
that is carried while walking (`TRAY`, and a key `carries` that keeps a gesture when its person starts to walk), and hands
raised at a low table (`HIGHER`, from `meal.gd`). `meal.gd` stays in Novino: the shared file gets the height of the table from
its caller and loads nothing of a game.

1. **Words.** N `people/words.gd:47–193` turns sounds into a mouth at a moment: move it. Lines 195–491 read two
   languages and also hold names of the cast: they stay in Novino. Between them goes one callable that turns a
   text into words with sounds, as `read()` gives them, and a pace in syllables a second (39).
2. **Face.** N `people/life.gd`. It asks its parent for `says` and its grandparent for `talking` (137–146). Make
   both plain fields. Novino's one-line file fills them the old way. Moods name shapes, and a body without
   a shape leaves it out. Lids are bones here and shapes in N `people/studio_life.gd`: keep both ways.
   The two distances, 8 and 22 m, become settings, because each shape in use costs a phone a pass.
3. **Gestures.** N `gestures.gd:173–279` plays keys: move it, with the everyday ones (talk, nod, shake, shrug,
   point, wave, sit, hands up). Add `add(rows)`. Those that belong to Novino's story stay there and are added.

Do not touch `staging/cinema.gd`. It is here since row 5, keeps the clock, and tells the game `pose`, `act` and
`eyes` through `mark`.

**Test.** Two invented languages of a few sounds each.

- The mouth opens by more than 0.3 while the line is said, and is shut when it ends. Both, or a mouth
  that never moves would pass.
- The mouth at 1.2 s is the same when reached step by step, by a jump forward and by a jump back.
- A mood with a time goes back to the one before. An unknown gesture returns false and changes nothing.
- A gesture that is broken off lets go of both arms within half a second.

**Faults it must catch.** Move the line on twice in one tick. Let a broken gesture keep its weight. Give `add()`
a row with an id that exists: it must warn.

**Done when.** Novino's `test_speech.gd` and `test_actor.gd` pass, the mouth and hands of one filmed talk are equal
before and after, and Novino keeps only its languages and its own gestures.

---

### Slice 4: The step

**Goal.** One person walks, stands, talks and holds things. Novino's scenes, strangers, guards and player run on it.

**State.** The engine half is built against Novino `6d14387a`. Steps 4–6 remain. Compared again after release seven (`8d5a8945`), with the `carries` exception. Novino is pinning the engine now and can switch after that.

**What the code showed.** The figure from the library exposes `rig`, while the wardrobe wraps it as
`skeleton`. Setup finds the single skeleton under either figure. Supply already fitted clips and put
the configured `Face` directly under the figure so the controller can drive it last. Godot enables
`_process` on first entry, so disable that clock on `ready` if the figure is still outside the tree.
Key playback lives beside wrists in `people/gestures.gd`. The old `gestures/play.gd` extends it,
keeping one table and no dependency back from people to gestures.

The source matched the phase on a crowd change, but applying contacts at once moved a joint up to
100.19 mm from the unplanted clip. Blending whole leg poses instead dragged a bearing shoe up to
82 mm. Only after `goes_on`, `feet.step` takes a `joining` share to ease the hip and planted ankle
heights over 0.14 s while anchoring immediately in XZ. Both test bodies stayed within 11.43 mm
of the distant clip in the first picture and slid at most 1.72 mm during the change. The 600-step
comparison covers ordinary movement. The handoff is tested separately against the clip.
A frozen gesture also needs its clock back to fade when released, or `rest()` leaves it sitting forever.

**Files.** `people/controller.gd`, `people/people.gd`, new `tests/anka_person_walk.gd`.
In Novino: new `place/person.gd`, then `actor.gd`, `wardrobe.gd`, and the callers one after the other.

**Steps.**

1. Move N `actor.gd` into `controller.gd` in the order given [above](#what-the-person-can-do). Take `_move`
   and `_advance` (252–306), `_gesture` to `_body` (309–378), `_head` (381), `_arms` and `_aim` (428–468), and `hold`, `lays`
   and `palm` (152–221). The clips come in through `setup()` and not from a path. Its field `seat`, a height, gets the name `sits_at`, for slice 5 needs `seat`.
2. Add `figure(look)` to `people.gd`: a library body with its own clips, blinking and contacts switched off. That is
   what N `wardrobe.gd:356–371` does by hand, with the name of an inner node. Novino then asks for it.
3. `step()` returns before the bones if `poses` is false. That replaces the word on the command line in N `actor.gd:228`.
4. In Novino write `place/person.gd`, which extends the engine's and adds only what is Novino's: the wardrobe's
   figure, the clips, the soft shadows under the shoes.
5. Switch the callers in this order, each in its own pull request: `scenes.gd`, `workshop.gd`, `dates.gd`,
   `vista.gd`; then `guards.gd`, `missions.gd`, `street.gd`, `driving.gd`; then `strangers.gd` **together with** `astride.gd`,
   which borrows its actors (N `astride.gd:35`) and reads seven private fields; last `shoulder.gd`, the player.
6. When nobody makes an old one, delete N `actor.gd`.

**Who can already drive it.** `stealth/guard.gd` gives a place and a yaw that faces -Z (118–122). `staging/cinema.gd`
places people facing -Z (210, 436, 453). Neither needs a change or a half turn. The story walker in `lab/walker.gd`
plays without pictures: set `poses` to false there.

**Test.** Both made-up sizes. Flat, a slope, a parent that is turned.

- Ten seconds at 1.2 m/s: the feet go the same way as the root, the strides times their length are the way
  travelled within 5 %, and no bearing foot slides more than 5 mm.
- Standing still, walking, backwards and a jump to somewhere else each choose the right clip.
- Right after `step()`, `palm("right")` is where that bone is drawn a frame later, within 1 mm.
- `goes_on()` in the middle of a stride: the next picture is less than 2 cm from the crowd's.
- With `poses` false nothing is solved, and `doing()` still tells the time.
- Somebody freed while looked at, held or walked on gives no error.

**Faults it must catch.** Call `step()` twice in a tick. Move the host after `step()` and not before. Drop H.
Leave out `reset_bone_poses()`: the back bends a little more in each picture.

**The game.** Old and new side by side in Novino, same seed, same path, 600 steps: no bone further than 0.1 mm
apart. Then every test in N `tests/` that names an actor, and one scene, one talk and one walk watched in motion.

**Done when.** N `actor.gd` is gone. One close person costs what it did: N `docs/MOTION.md:89` says 0.2 to 0.35 ms
on the MacBook.

---

### Slice 5: Seats

**Goal.** Somebody rides what moves. Novino's scooters use it first. Row 15 can start.

**State.** The engine half is built against Novino `6d14387a` and Veil `b904774b`. Row 15 can
supply the contacts now. Step 5 and the two game views still wait for Novino's next pin.

**What the code showed.** The vehicle knows the fork turn and the springs. Its sheet does not
give a world pose. Pass the already sprung transform and the local fork transform to
`Seat.pose(sheet, at, bars)`. A yaw alone loses the bank, so `slope` carries pitch and roll
after yaw. The figure moves under the host to line up the hips, as in Novino. Only the host
moves the root. The sheet seeds both leg bends from Idle. A direct seat can instead name the
knee poles, in the +Z figure like the elbows in V `people/ride.gd`.

V names wrist joints. N puts the hollow of the hand at the bar, or against the other rider.
`wrists.reach` uses the existing arm solve for the first case. The sheet's `grips` and
`palms` select the second. Keep the head before the hands as in the shared step, so a gaze
that turns the chest cannot move the grips. While changing seats, solve the on-foot share
with its own contacts, resample the clip at the same instant and blend the two poses.
At full weight the feet never query the road. Returning from full weight clears the old
anchors and travel. Row 15 owns the clock for `w`, getting on and off and its own targets.

**Files.** `people/controller.gd`, new `people/seat.gd` and `tests/anka_person_seat.gd`. In Novino: `astride.gd`.

**Steps.**

1. Add `seat`, a callable without arguments. It is asked once in each `step()`, after the machine has moved and its
   springs are done. It answers a dictionary in world space, as Veil's does (V `people/ride.gd:10–14`): `hip`, `L` and
   `R` for wrists, `lf` and `rf` for ankles, `ahead`, `turn`, `lean`, `twist`, `nod`, the bends `le re lk rk`, and `w` from 0 to 1.
   Palms and grips come as two more keys, for a hand that closes round a bar.
   An empty answer, or a callable whose thing is gone, puts the person on their feet.
2. Hips, back and arms follow it in the step, feet are not planted, and `wrists.limit()` stays last.
3. Add `perform(dt)`, called before the wrists. It may turn bones and may not move the person.
4. `seat.gd` holds one function: from a rider's sheet, a machine and its bars to that dictionary. Take it from
   `_sit` in N `astride.gd:80–140`. Both player rigs read such sheets, in metres and facing -Z.
5. In Novino `astride.gd` keeps the helmet, the clothes and the foot on the road, and gives the rest to `seat`.

No horse, no reins and no getting on: that is row 15. Car doors stay with `people/player.gd`.

**Test.** A made-up scooter and a tall saddle, each banked by 0.3 rad on a parent that is turned. Two sizes.

- Hips within 5 mm, palms and ankles within 1 cm of the answer, for a full turn of the bar.
- The callable is asked exactly once in a step.
- Free the machine in the middle: the person stands on the ground in the next step, without an error.
- Lend somebody out and take them back: their feet hold again, and `figure` is at H.

**Faults it must catch.** Put the springs in twice. Answer in the machine's space. Plant the feet while seated.

**Done when.** N `tests/look_rider.gd` and `look_strangers.gd` show the same pictures from both sides and behind, and
`_sit` (80–140) is gone from Novino's `astride.gd`.

---

### Slice 6: Fighters turn round

**Goal.** Novino's fighters and its people who are knocked over face -Z. Row 14 can start from one facing.

**State.** The engine half, steps 1 and 2, is built. Use `Body.new(who, skeleton, clips, {}, Vector3.FORWARD)`. Step 3 waits for Novino's next pin.

**Files.** `reacting/body.gd`, `tests/anka_reacting.gd`. In Novino: `fighter_host.gd`, `knocks.gd`, `street.gd`, `arena.gd`,
`sandbox.gd`, and the tests in the [appendix](#novino).

**Steps.**

1. Give `Body.new` a last argument `front := Vector3.BACK`. Use it in the only two lines that know a front: the turn to
   where somebody walks (360) and whether that is ahead (373). Getting up needs nothing: it counts from the lying body.
2. The five old makers in A's tests and tools keep the default.
3. In Novino, in **one** pull request, with `front` as `Vector3.FORWARD`:
   - The figure stands at H, and the lag of a turn on top: N `fighter_host.gd:205–210,226,334`.
   - The five places that hand in a yaw: N `arena.gd:198,348`, `street.gd:188–190,384` and the entry at `fighter_host.gd:417`.
     Turn either the callers or the entry, not both. Then the camera in N `street.gd:219` loses its `+ PI`.
   - The seats at the kerb (N `arena.gd:917,920`) turn where they are made. The fallback in `fighter_host.gd:1003` is
     where somebody stands now and is not turned.
   - The spin of a thrown thing takes the other sign: N `fighter_host.gd:871`.
   - Whoever is knocked over: N `knocks.gd:93,111` lose their `+ PI` and `- PI`. N `sandbox.gd:654` says no yaw today. Say it.

**Mind.** Clips, `fighting/motions.gd`, `footwork.gd` and `forms.gd` think in the model's space. They stay at +Z.
`freeflow.gd` only asks the host which way somebody looks. Nothing may be scaled: physics shakes a scaled body.

**Test.** In `tests/anka_reacting.gd`, each body once with each front.

- Ask it to walk to -Z and to +X. The toe looks that way, and the clip plays forwards.
- Push it over from the front and from behind. It gets up where it lay, and then walks on facing the right way.

**Faults it must catch.** Turn 360 and forget 373: the legs run backwards. Turn the root and forget the figure.

**The game.** A player and a rival stand face to face, a blow lands, somebody falls, gets up, leaves and sits at the
kerb facing the court. Throw a bottle. All of N `test_arena.gd` and `test_bears.gd`.

**Done when.** No `global_basis.z` in Novino's fight means "ahead". The fight was watched from above in motion.

---

### Slice 7: Veil

**Goal.** Veil's walkers, scenes and riders stand on the shared person. Its sword fight is not
part of this row. It comes to the engine with row 14.

**7a, in Veil alone, can start now.** Give the private `_world()` (V `people/person.gd:2271`) a public name,
`model_frame()`, and point the [52 reads in 25 files](#veil) at it. Nothing moves. Later each of them can change to
`palm()` or `eyes()` without touching the person.

**7b, after 4, 5 and row 31.**

**Files.** `people/controller.gd`, `people/feet.gd`, `people/wrists.gd`. In Veil: `people/person.gd`, `people/tumble.gd` and callers.

**Steps.**

1. Feet and wrists take a table from Godot's bone names to the body's own. Veil's say `L Thigh`, the player's say
   `Bip01_L_Thigh`. The default is no table. Resting bones that are turned must work: `wrists.gd` says it does, so test it.
2. Veil scales its bodies unevenly (V `people/person.gd:828–832`). Feet and physics want none. First try **one** walker
   with the scale baked into the bones at rest and the skin. If that does not look the same, stop and write down why:
   then Veil keeps its own feet, and only takes 3.
3. Switch walkers, then scenes, then riders. `seat` and `perform` have Veil's own meaning, so its 11 and 7 uses stay.
4. Behind its own `person.gd` keep the clothes, the frozen far body, the ladder, the carried person and the whole
   sword fight (V `people/person.gd:1932–1944`). Only the walking, looking and sitting below it change.
5. Its own fall (V `people/tumble.gd:63`) goes only where Jolt runs on the phone and is no slower.

**Test.** The tests of slices 2, 4 and 5 once more with a third made-up body: other bone names, turned rests. In the
game: `tests/people.gd`, `game_first_light.gd`, `game_fight.gd` in Veil, and its ways through the whole story.

**Faults it must catch.** Map the left thigh to the right one. Leave a scale of 1.05 in the figure.

**Done when.** Veil ships on a phone with the same number of close people and no slower, by the measure
[below](#phones-and-the-mac).

---

### Slice 8: The old ones go

**Goal.** One controller. What nobody uses is deleted.

**Steps.**

1. Visitors of the library walk and talk by `step()` too, so the actor's own clock and its `_foot` go.
2. What A's actor does for seats and held things moves into the step if a game uses it by then. Otherwise it stays as it
   is, for pictures, and says so at its top.
3. `people/player.gd` keeps its face: `open`, `warm`, `step`, `cut`, `beside`, `finished`. Inside, its walk goes to the
   person. Its car doors stay. Its body has other bone names, so this needs the table of 7b.
4. Delete: old `person()` if nobody calls it, the default front in `body.gd`, and the half turns in `player.gd:192,195,229,358,410`.

**Files.** Everything in `people/`. So nothing runs beside it.

**Test.** All of the above, `tests/anka_player.gd`, `anka_gestures.gd` and `anka_take_ride.gd`. Faults: take a half turn out of
`player.gd` and leave one in.

**Done when.** A search for each old name finds nothing in the engine or in any game's main.

## How a switch goes, and how it goes back

1. Merge the engine half. All old tests pass without a change to them.
2. In the game: take the pin, and nothing else. All its tests pass. This alone must be safe to ship.
3. In the same or the next pull request: use the new part, compare old and new, delete the copy.
4. If it goes wrong, take back step 3. If that is not enough, take the old pin.
5. Search the game again for new callers before each merge. People work on it daily.

Put the builder's name and the slice in the backlog row before starting. Two people never hold `controller.gd` at once.

## Tests that cannot lie

- Look from outside: read bones, not what the module says about itself.
- Show that the thing happened before you show that it was right: a foot bore weight, a mouth opened, somebody did fall.
- See each test fail on its faults. Write the faults into the change log, as rows 4 and 5 did.
- Two sizes and a parent that is turned. In an upright room at the origin, half of all frame mistakes cancel out.
- A skipped case is a failure for a path the slice touched. Count them.
- Use 20, 60 and 144 steps a second for anything that eases.
- Pictures: same seed, lens and moment, before and after, in Forward+ and in Compatibility. Then watch it move.

## Phones and the Mac

Most slices move code. So the rule is: **the same number of people, and no slower.** Nothing here may add a skeleton, a
mixer or a shape to anybody in the distance. The far crowd stays what it is, one draw without bones.

What is known:

| | |
| --- | --- |
| One close person of Novino on the MacBook | 0.2 to 0.35 ms a picture (N `docs/MOTION.md:89`). At most 8 of them in the street (N `strangers.gd:22`) |
| Shapes and bones in Compatibility, M2, one fight | 5.1 of 18.3 ms, up to 12.6 late in a round (A `people/README.md:140`) |
| Share of one step, made-up body, on the shared build machine, one rough run | Clip 0.03, feet 0.16, one hand with limits 0.10 ms |

So on a phone the face is what costs, not the feet. Beyond its distance a face sets no shape at all. Let `passes.gd` bake
what does not change. Measure old, new, new, old, on the M2 and on a phone with WebGL, with one person talking, two
fighting and a hundred far away. Give the range. If nobody has a phone at hand, say "not measured on a phone".

Veil's browser build counts its files. Add the new ones to its list from row 31, and nothing else of `people/`.

Rows that touch this one: 13 (guards) can drive a person from slice 4 on. 14 (fights) waits only for slice 6. 15 (riding)
waits for 5. 18 (camera) needs only `eyes()` and -Z, so it can begin now and take `eyes()` with slice 4.

What was left out on purpose, and what would bring it, is in [appendix E](#appendix-e-left-out-and-what-would-bring-it).

---

## Appendix A: every place that knows a front

Found by search at the commits above: 603 scripts in A, 147 in N and 299 in V, without the games' copies of the engine.
Counts are places in code, without comments.

### Atum World

| Where | What to do | Slice |
| --- | --- | --- |
| `people/people.gd:290,366` | Makes the actor. Stays | 1 |
| `people/visitors.gd:149,165` | The one library caller, and its half turn | 1 |
| `tests/anka_cast.gd:92` | Says that the actor faces the other way. Keep for the old path, the opposite for the new | 1 |
| `walking/plant.gd:33–34` | Takes a front, +Z if not told. Stays. `tests/anka_walking.gd:792` uses the default | |
| `reacting/body.gd:360,373` | The two lines with a front | 6 |
| `tests/anka_reacting.gd:134,630`, `tests/anka_blows.gd:166`, `tools/impact/block_run.gd:167`, `tools/weapons/range_people.gd:29` | Five makers of a body. Keep the default | 6 |
| `reacting/ragdoll/active_ragdoll.gd:1828–1841` | Getting up. Counts from the lying body, right for both fronts | none |
| `people/props.gd:139,145,178` | Sits the actor itself on a +Z chair (67–76) and at a wheel (126–127), for pictures. Only if it ever gets a person: `seat × H` | 8 |
| `people/player.gd:192,195,229,358,410` | Five inner half turns | 8 |
| `tests/anka_player.gd:2,53`, `tests/anka_player_views.gd:3`, `tests/anka_take_ride.gd:7`, `tests/anka_gestures.gd:3`, `tests/assets.gd:19` | Use the player at -Z. No change | none |

These stay as they are. They are in the model's space: `fighting/motions.gd:2,179–226`, `tools/reacting/make.gd:273`,
`tests/assets.gd:159`, `gestures/serving.gd:43–51`, `gestures/window.gd:149–153`, `tests/anka_gestures.gd:106,171`. These
face -Z already, or only name a direction: `props/bench.gd:6`, `streets/venue.gd:232–235`, `streets/driver.gd:244`,
`streets/fleet.gd:613,865–896`, `streets/ride.gd:630`, `people/walking.gd:168`, `people/crowd.gd:10`, `people/standing.gd:8`,
`people/seated.gd:8`, `fighting/freeflow.gd:71,100,127,155`. In scenes the written degrees look along +Z at zero, and
`staging/cinema.gd:210,453` and `staging/talk.gd:150` turn them. What comes back in `left` is already turned. Do not turn it again.

### Novino

The scripts `actor`, `player`, `props`, `visitors` and `reacting/body` in its copy of the engine are equal to A, byte for byte.

| Where | What to do | Slice |
| --- | --- | --- |
| `life.gd:66–72` | Gives the library to the visitors. No change | 1 |
| `tests/shore_people.gd:42,43,94,95–97` | See slice 1 | 1 |
| `wardrobe.gd:356–371` | Ask for a still figure | 4 |
| `actor.gd:74,268` | Half turn, and half turn with lag. Go into the person | 4 |
| `astride.gd:45,87` | Half turns of a rider. The turn of the helmet (161) stays | 5 |
| `fighter_host.gd:205–210,226,276–282,334,417,569–590,871,1003` | See slice 6 | 6 |
| `arena.gd:198,348,917,920`, `street.gd:188–190,219,384` | Yaws, kerb and camera | 6 |
| `knocks.gd:31–45,93,111`, `sandbox.gd:654` | People who are knocked over | 6 |
| `tests/look_swing.gd:140`, `tests/test_arena.gd:287,333,1014,1050,1162–1184,1221–1222` | Compare in the figure's space, or stand the two face to face | 6 |
| `tests/test_bears.gd:53` | Keeps the old front | 6 |

Already at -Z, no change: `shoulder.gd:82`, `guards.gd:159,445,489`, `strangers.gd:216,265,319`, `missions.gd:135,305`,
`dates.gd:60`, `scenes.gd:239`, `tests/test_actor.gd:77–79`.

In the figure's space, stays at +Z: `actor.gd:175–176,236–242,273,294`, `feet.gd:613,640,689`,
`footwork.gd:120,146,156,163–172`, `gestures.gd:14`, `forms.gd:19,130–133`, `meal.gd:50,68`, `strangers.gd:295,308`,
`people/swing.gd:158,248–249`, `tests/test_actor.gd:197`, `tests/test_swing.gd:58`, `tests/look_strangers.gd:71–73`.
`tests/look_people_town.gd:37–51` looks at bare figures, so it stays too.

### Veil

No outer root has to turn. Three inner placements (`people/person.gd:831,1603,1607`) become H with a lag and the offset of
somebody who is carried. All else that names a direction means -Z and stays: `people/person.gd:531–533,669–680,1996`,
`game/cinema.gd:323,410,427,520`, `game/scenes.gd:146,189`, `game/people/walker.gd:111,232,344`,
`game/player/player.gd:787–794`, `game/player/fight.gd:2110`, `game/player/view.gd:651–653`,
`game/riding/riding.gd:694,1084–1086`, `people/ride.gd:58,118–120`, `ui/portrait.gd:41`. Blows are written at +Z
(`people/fight.gd:6`). The arms of the first person are a body of their own (`people/arms.gd:46–47`).

The 52 reads of the model's frame, for slice 7a:

| Folder | Files and lines |
| --- | --- |
| game | cinema.gd:561, people/knockback.gd:297, player/fight.gd:1799 |
| game/sets | drop.gd:101,243, first_light.gd:246,384,398,408,442,463,512,634, hands.gd:79,96,124,128,136,151,157,201,251, last_call.gd:124, shelter.gd:96, squad.gd:599,624, tea_carrier.gd:41 |
| people/v25 | carry.gd:44, contact.gd:239, defence.gd:130, ground.gd:96, motion.gd:239,276,285,287,293,295,309,449,568, partner.gd:352, sweep.gd:36,71, watch.gd:15 |
| ui | intro.gd:208 |
| tests | game_fight.gd:687, game_first_light.gd:154, hand_views.gd:86, mouth_views.gd:135–136, people.gd:20, squad_views.gd:47 |

`seat` is set in 11 places: `game/riding/company.gd:85,183,189`, `game/riding/riding.gd:533,555,593,1109,1130,1773`,
`game/sets/first_light.gd:128,698`. `perform` is set in 7: `game/sets/mime.gd:34,51`, `game/sets/last_call.gd:41,137`,
`game/sets/first_light.gd:105,127,699`. Each puts the one before back when it ends. Keep that.

## Appendix B: how to find the callers again

Run these in each game without its copy of the engine, before each pin. Follow names that wrap them.

```sh
git grep -nE 'people/(actor|people|player)\.gd|\.(person|stand_point|sit_down|_world)\(|HALF_TURN|global_basis\.z' -- '*.gd' ':!*addons/anka_world*'
git grep -nE 'Body\.new|load\(BODY\)|went\(|basis\.[xz]|atan2|looking_at|rotation\.y|heading|facing' -- '*.gd' ':!*addons/anka_world*'
git grep -nE 'Actor\.new|\.seat *=|\.perform *=' -- '*.gd' ':!*addons/anka_world*'
```

A call put together from strings is not found. The tests of the game have to catch it.

## Appendix C: what was tried in Godot

Godot 4.7.2, without a screen, on 2 January 2027. Small scripts outside the repository. What matters is in the slices.

| Tried | Seen |
| --- | --- |
| A's actor on made-up bones under H, sizes 0.8 and 1.1, root turned by 0.7 | Toe along the root's -Z: 0.997. Without H: -0.997 |
| A clip that turns by 90 degrees, `walks` off and on, under a host | Off: the figure stays. On: it leaves the host by 0.45 m and 90 degrees |
| `went()` added up by hand over that clip, at 60 and at 20 steps a second | 90.0 degrees both times |
| A chair that faces -Z, `stand_point(chair, H) × H` | Stands 0.315 m before it and faces as it does. Without H on the seat: behind it and facing back |
| `stand_up()` with `walks` off | The figure ends 0.315 m from its host. Taken up by the host in one place, both end in the right spot |
| A's `_solve` as a modifier and called straight after `advance()`, 90 ticks | Bones equal to the last digit, walking and sitting down. So a library body can obey rule 4 |
| Ten `advance(0.05)` on a paused clip | It went on by 0.5 s |
| Three `Skeleton3D.advance()` in manual mode | No modifier ran. In the next frame one run with the sum of the three. After a bone was written alone: a run with 0 seconds |
| `TwoBoneIK3D`, straight and turned rests | Target met within 1e-7 m with a pole node. Without: nothing. The foot turned by 0.30 rad |
| `LookAtModifier3D`, limits of 70 degrees each way, target passes behind | +70 to -70 at once |
| N's feet, wrists, gestures, words and life, loaded alone | All load. The feet keep the soles 3 mm over the ground under a host that faces -Z |
| A one-line file that extends a moved one | Types, inner classes, constants and static tables all reached |

### The made-up body

Slice 1 used the library's real assembly path. `People._person` also reads `body.surfaces.body.arrays`
and `about.textures`, so the fixture supplies a skinned mannequin and an empty texture table. Use
`Fixture.new(size).person({"like": "guest"})` for the +Z actor, or `spawn` for the -Z root. The one
`Part` in `book.body` supplies both body and clips. The library already uses the name `Person` for
its material helper, so the new root is typed `People.Controller`. Its constructor takes the figure
in slice 1. Slice 4 will also need to construct an empty root before `setup`.

A's actor wants these, by name. All rest without a turn.

- `Hips`, `Spine`, `Chest`, `UpperChest`, `Neck`, `NeckTwist`, `Head`.
- For `Left` and `Right`: `Eye`, `Shoulder`, `UpperArm`, `LowerArm`, `Hand`, `UpperLeg`, `LowerLeg`, `Foot`, `Toes`, and the side
  branches `UpperArmTwist0`, `UpperArmTwist1`, `LowerArmTwist1`, `LowerArmTwist2`, `UpperLegTwist0`, `UpperLegTwist1`, `LowerLegTwist`.
  For each of `Index`, `Middle`, `Ring`, `Little`: `Proximal`, `Intermediate`, `Distal`. Thumbs only for a hand that closes.
- `about`: `name`, `height`, `bones`, `parents`, `at`, and `measures` with `seat`, `sits` (may be empty) and for each side `heel`, `ball`,
  `toe`, `palm`, `depth`.
- Clips with tracks on `Skeleton3D:Hips` and the legs: `Idle`, `Walk`, `Sit`, `SitDown`, `Rise`, and one that turns with tracks on `.`.
  `Walk` needs `speed`, `stride`, `fps` and `down` in the list of clips, four bytes for each picture. Tell idle ones `stand`, and give
  each a `group` if `mingle` shall choose it.
- Give N's feet a thigh and a shin that bend a little at rest, and `Walk` the meta `speed`.

## Appendix D: looked at, and not used

| Part of Godot | Use it? | Why |
| --- | --- | --- |
| `AnimationPlayer`, advanced by hand | **Yes** | Clips and fades. `advance()` writes the bones at once, so rule 4 holds |
| `PhysicalBoneSimulator3D` | **Yes**, through `reacting/body.gd` | It is there and works. Jolt only |
| `BoneAttachment3D` | **Yes** | Held things and hats |
| `TwoBoneIK3D` | No | It needs a node for each target and one for each pole. Without the pole node it does nothing and says nothing. It turned the foot by 17 degrees with the shin. It runs after the script, so rule 4 breaks |
| `LookAtModifier3D` | No | Somebody who walks past behind makes the head jump from +70 to -70 degrees in one frame. `duration` softens a change of target node, not a target that moves |
| `BoneTwistDisperser3D` | No | It shares a twist along a chain. The twist bones of our bodies are side branches (A `actor.gd:1752–1766`) |
| `AnimationTree` | Not now | No slice needs a mask. Gestures are worked out, not clips |
| `RetargetModifier3D`, the importer's retargeting | For new clips, before they ship | All clips of these slices already fit their bodies. Never two skeletons in a game |
| `Skeleton3D` in manual mode | No | `advance()` does not run the modifiers then and there. They run later, also when a bone is written without it |

- [TwoBoneIK3D](https://docs.godotengine.org/en/stable/classes/class_twoboneik3d.html),
  [LookAtModifier3D](https://docs.godotengine.org/en/stable/classes/class_lookatmodifier3d.html),
  [BoneTwistDisperser3D](https://docs.godotengine.org/en/stable/classes/class_bonetwistdisperser3d.html): see the table above. Good for a new
  thing without a solver, such as the arm of a crane. [CCDIK3D, FABRIK3D and
  JacobianIK3D](https://docs.godotengine.org/en/stable/classes/class_iterateik3d.html) are for longer chains than a leg.
- [Retargeting in the importer](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/retargeting_3d_skeletons.html) for clips that come
  later. A map of names alone does not mend bones that rest turned.
- [ozz-animation](https://github.com/guillaumeblanc/ozz-animation), MIT: smaller clips and quicker sampling, for the price of C++ in the browser
  build and a second kind of clip. The clip is the cheapest part of a step here.
- [godot-active-ragdoll](https://github.com/DanilKhmyrov/godot-active-ragdoll), MIT, is used already, pinned to 09c62fd in `reacting/ragdoll/`. Do not
  edit it there.
- [Meta MHR](https://github.com/facebookresearch/MHR), Apache-2.0, is the shape of the library bodies. The rights to scans and clips are separate.

## Appendix E: left out, and what would bring it

| Left out | What would bring it |
| --- | --- |
| Reach, carry, pick up, put down, drink, on the person | The first game scene that needs a cup taken from a table |
| Boarding a car with any body | A game that shows somebody else than the player getting in |
| Clips that carry the person along, with a sweep against walls | A game with such a clip. Then `went()` and the sum for D above |
| Getting hit while walking, without a second body | Row 14. Novino swaps in another body for it today, and that works |
| Languages as shared packs | A second game that wants lips for the same language |
| An upper body clip over a walk | Veil's crossbow in 7b. Then look at `AnimationTree` again |
| A moving deck under the feet | A game with a boat |
