# Fights · shared host, close forms, props, grab and disarm

Plan and migration guide for Row 14 of `docs/BACKLOG.md` (fights), built on `addons/anka_world/fighting/`, `reacting/body.gd`, `people/controller.gd`, `people/feet.gd`, `people/wrists.gd`, and `gestures/`.

All shared fight roots face **`-Z`** (metres, seconds, radians, Y up), matching `docs/plans/one-person.md` Slice 6. Clips, `fighting/motions.gd`, `fighting/footwork.gd`, and `fighting/forms/*.json` remain in the model's **`+Z`** space under the single half-turn `H = Basis(Vector3.UP, PI)`.

Reference checkouts inspected read-only:
- **Novino** `feat/living-town-7` (`402b32f`)
- **Veil** `main` (`b904774`)

---

## 1. Gap analysis (what Novino and Veil have that Atum World lacked)

Written before implementation, with source file and line citations.

### Novino (`feat/living-town-7` @ `402b32f`)

| Capability | Novino source (file:line) | Gap in Atum World before this change |
| --- | --- | --- |
| Style & prop rule partitioning, multi-hit receive offsets, prop guard tables, hit flags (`settle`, `stays`, `aims`, `interrupts`), prop `tip` interpolation | `game/place/forms.gd:1-118`, `game/data/novino/forms/wing_chun.json:1-154`, `game/data/novino/forms/props_nonlethal.json:1-93` | `fighting/book.gd:13-52` merges every JSON file into one flat `rules` array with no style/prop selection, no `steps` table, no `props` guard/block table, no `tip()` helper, and no Wing Chun or non-lethal prop books. |
| Rest collar tracks, two-hand prop grip solve, tucked fist thumbs, `motion_scale` hip scaling, cached skeleton baking | `game/place/forms.gd:123-273`, `game/place/taught.gd:17-37,160-240` | `fighting/motions.gd:41-279` left collar bones unkeyed (inheriting walk/idle drift), did not align forearms/wrists/off-hand to a prop `tip` axis, curled thumbs sideways like fingers, and wrote hip positions in metres without dividing by `skeleton.motion_scale` (causing `Controller`/`Body` rigs to crouch ~9 cm too low). Utility poses (`pick_up`, `throw`, `sit_down`, `floor_sit`, `kerb_sit`, guard `_walk` shuffles) were absent. |
| Height-matched blows, grounded fight feet & live wrist regrip/clamping | `game/place/footwork.gd:1-198` | Blows baked for a 1.8 m reference body missed short/tall opponents and slopes (`footwork.gd:77-135`). Standing combat clips skated feet during movement (`footwork.gd:153-179`) and bent wrists over props without `wrists.regrip()` / `wrists.limit()` (`footwork.gd:142-151`). |
| Unified fight host (put shared person in & out of a fight, multi-enemy AI loop, wind/rounds, surrender/leave/sit/flee, ragdoll wall containment, double-fall rise guard, hit-stop physics pause) | `game/place/fighter_host.gd:1-1198` | Atum World had `freeflow.gd`, `turns.gd`, `knockback.gd`, `streak.gd`, `eye.gd`, `reacting/body.gd`, `people/controller.gd`, but no `fighting/host.gd` binding them together into one `-Z` host that enters/exits a fight cleanly. Still needed: fighter separation, corner escape, screen-open safety, ragdoll `_stay_within` (`fighter_host.gd:263-286`), `_rises`/`_struggle` (`fighter_host.gd:252-304`), and Jolt space pause during hit-stop (`fighter_host.gd:1032-1071`). |
| Non-lethal surrender judgement | `game/place/bears.gd:1-39`, `game/place/knocks.gd:1-127` | `reacting/bears.gd` kills on head blows > 60 J or 3 trunk wounds. Novino needed non-lethal surrender (`STAGGER_J`, `FALL_J`, `SURRENDER_J`) where nobody dies and beaten fighters recover, sit, or flee, plus clean `-Z` knock-over recovery (`knocks.gd:30-49,93,111`). |
| Data-driven melee/thrown props (hold, drop, pick up, ballistic throw & hit) | `game/place/prop.gd:1-157`, `game/place/fighter_host.gd:832-938` | No shared prop data sheet, hand-aligned attachment, ground `RigidBody3D` drop/pickup, or thrown prop flight/trunk hit check inside `fighting/`. |
| Sparring & move-teaching drills | `game/place/lesson.gd:1-97`, `game/place/street.gd:206-214,507-568` | No shared drill/lesson driver that telegraphs specific attacks without harm and tracks timed slips, counters, blocks, grabs, disarms, or target forms. |

### Veil (`main` @ `b904774`)

| Capability | Veil source (file:line) | Gap in Atum World before this change |
| --- | --- | --- |
| Sustained grab, front resistance / push-off, human shield, bounded hold, release, shove/throw into walls/allies, non-lethal subdue / optional lethal finish | `game/player/grab.gd:1-293`, `game/player/fight.gd:554-690` | `fighting/freeflow.gd` only had a 1 s transient `clinch` + `hip_throw`. No sustained hold from front or behind, no hand-to-body IK contact while holding, no human shield interception, no bounded struggle/escape timer, no shove/throw/release/subdue state machine, and no per-game feature toggles. |
| Disarming an armed opponent & mid-air weapon catch with double-tap safety | `game/player/weapon_catch.gd:1-112`, `game/player/fight.gd:1405-1441`, `game/player/grab.gd:169-174` | No disarm mechanic to take a prop/weapon out of an opponent's hand, no mid-air catch window tossing the loose prop between torsos, no atomic snatch-and-equip preventing duplication, and no post-catch grace period preventing accidental finishers. |
| Camera-lane encirclement, post-attack peel-off, unreachable give-way, corner release | `game/people/encircle.gd:1-193`, `game/people/melee.gd:113-336` | `fighting/turns.gd:67-90` only sampled 5 fixed angles without camera-overlap avoidance (`encircle.gd:26-41`), had no post-attack `peel_until` (`melee.gd:140,355`), did not release reservations or step back when an attacker could not reach, and did not open an escape lane when the player was backed into a corner. |

---

## 2. Shared design in `addons/anka_world/`

- **`fighting/book.gd`** — Extended (backwards-compatible): adds `add_file()` / `add_data()`, per-style `style_rules`, per-prop `prop_rules`, `rules_for(style, prop_kind)`, `steps`, `props`, `sources`, `tip(move, t)`, and opt-in books (`forms/wing_chun.json`, `forms/props_nonlethal.json`, `forms/grappling.json`), each with explicit source / stand-in provenance beside numbers. Default `Book.new().rules` stays unchanged for existing callers.
- **`fighting/motions.gd`** — Extended (backwards-compatible): adds `collars()`, `grip()`, `thumbs()`, `scale_hips()`, `fist()`, and optional `opts` dictionary on `Motions.teach()` (`collars`, `grip`, `thumbs`, `motion_scale`, `extra_moves`) plus cached skeleton-keyed baking (`Motions.library_for()`).
- **`fighting/freeflow.gd`** — Extended (backwards-compatible): adds `reset()`, `cancel_threat()`, `clinched()`, `caught()`, `reply_active()`, `threat_active()`, `aim_dir()`, `settle` beat positioning, and optional shield/screen-open hooks.
- **`fighting/turns.gd`** — Extended (backwards-compatible): adds optional `camera_pos` view-lane avoidance in `lane()`, `peel_until` peeling after attacks, unreachable-attacker timeout/give-way, and corner escape space opening.
- **`fighting/footwork.gd`** — New (`RefCounted`, synchronous — no `SkeletonModifier3D`, obeying `one-person.md` Rule 4): height-matched knee/spine leaning (`Chest`/`UpperChest`), grounded `people/feet.gd` stepping in stances/shuffles/walks/runs, `people/wrists.gd` prop `regrip()` and final `limit()`.
- **`fighting/props.gd`** — New (`RefCounted` + data in `fighting/props.json`): generic data-driven prop registry (`bat`, `stick`, `brick` stand-ins with documented sources, extensible via `register()`), hand alignment (`far()`, `carry()`), ground `RigidBody3D` (`loose()`), and thrown-prop flight/impact.
- **`fighting/grab.gd`** — New (`RefCounted`): sustained grab (front with resistance or rear), live two-hand contact IK onto held body, optional human shield interception, bounded hold & player escape so nobody is held forever, release, aimed throw (`Knockback`), non-lethal subdue (lethal off by default), and disarm + mid-air weapon catch with atomic equip and double-tap grace. Each capability (`allow_grab`, `allow_shield`, `allow_throw`, `allow_disarm`, `allow_catch`, `allow_lethal`) can be switched off independently.
- **`fighting/lesson.gd`** — New (`RefCounted`): data-driven sparring/teaching driver for target forms and defensive drills (slip, counter, block, grab, disarm) without dealing damage.
- **`fighting/host.gd`** — New (`Node3D`): unified `-Z` fight host putting a shared `People.Controller` (from `People.spawn()`, `Controller.setup()`, or `StandIn`) or a plain humanoid figure into a fight and cleanly out of it again; reuses `fighting/freeflow.gd`, `fighting/turns.gd`, `reacting/body.gd` (`Vector3.FORWARD`), `people/feet.gd`, and `people/wrists.gd`. Includes non-lethal `SurrenderBears` (default), fighter separation (nobody stands inside another), corner escape, screen-open invulnerability, ragdoll wall/floor containment, double-fall recovery guard, hit-stop Jolt pause, and full cleanup on `end_fight()`.
- **`reacting/body.gd`** — Minor backwards-compatible helper: `settle_puppet(dt)` and `detach()` so a fight host can cleanly settle a puppet ragdoll and detach `Body` when a borrowed person leaves a fight.

---

## 3. What Novino and Veil delete vs. what stays theirs

*(Final file-by-file migration tables, API mapping, benchmark numbers, faults caught, and picture review notes are updated here as implementation and verification complete.)*

### Novino (`feat/living-town-7`)

| File in Novino | Action | Replacement in Atum World / what stays in Novino |
| --- | --- | --- |
| `game/place/fighter_host.gd` | **Delete** | Replace with `addons/anka_world/fighting/host.gd`. Supply Novino's cast factory, `REPERTOIRE` data dictionary, HUD/bark/audio callbacks, and bounds/seats. |
| `game/place/footwork.gd` | **Delete** | Replaced by `addons/anka_world/fighting/footwork.gd` (run synchronously inside `host.gd`). |
| `game/place/bears.gd` | **Delete** | Replaced by `Host.SurrenderBears` (default non-lethal bears in `fighting/host.gd`). |
| `game/place/forms.gd` | **Delete** | Replaced by `fighting/book.gd` (`style_rules`, `prop_rules`, `steps`, `props`, `tip`) and `fighting/motions.gd` (`collars`, `grip`, `thumbs`). |
| `game/place/taught.gd` | **Delete** (or 10-line preload wrapper for `Stock` rigs) | Replaced by `fighting/motions.gd` (`library_for`, `scale_hips`) and `fighting/forms/*.json`. Novino keeps only its optional title-screen background prewarm of `Stock` moulds if desired. |
| `game/place/prop.gd` | **Delete** | Replaced by `fighting/props.gd` + `fighting/props.json` (Novino can register custom meshes/sounds via `Props.register()`). |
| `game/place/lesson.gd` | **Delete** | Replaced by `fighting/lesson.gd` driven with Novino's `story/moves.json` targets and localized cue strings. |
| `game/data/novino/forms/wing_chun.json`, `props_nonlethal.json` | **Delete** | Shipped in `addons/anka_world/fighting/forms/`. |
| `game/place/knocks.gd` | **Shrink** | Drop `+ PI` / `- PI` facing hacks and `fallen()` boilerplate; use `Host.knock_over()` / `Body.new(..., Vector3.FORWARD)`. Keep Novino vehicle/buggy heat & crowd re-insertion logic. |
| `game/place/arena.gd`, `game/place/street.gd` | **Keep (slimmed)** | Keep arenas, stages, wave definitions, story hooks, HUD, localized barks, rewards, camera framing (`camera/view.gd` `"fight"`), and keybindings. Remove `fighter_host.gd` `+ PI` workarounds and direct private `_reply`/`_due` reads. |

### Veil (`main`)

| File in Veil | Action | Replacement in Atum World / what stays in Veil |
| --- | --- | --- |
| `game/player/grab.gd` | **Delete** | Replace with `addons/anka_world/fighting/grab.gd` (`allow_grab`, `allow_shield`, `allow_throw`, `allow_lethal`, `begin_grab`, `release`, `throw_held`, `subdue`). Keep Veil-only interrogation/stash/drown callbacks wired to `grab` hooks. |
| `game/player/weapon_catch.gd` | **Delete** | Replace with `addons/anka_world/fighting/grab.gd` (`allow_disarm`, `allow_catch`, `disarm`, `catch_disarmed`, `catch_grace`). Wire Veil's `Spoils`/inventory/HUD callbacks to the `disarmed` and `caught` signals. |
| `game/people/encircle.gd` | **Delete** | Replace with `addons/anka_world/fighting/turns.gd` (`lane(..., camera_pos)` + `peel_until` + unreachable/corner give-way). |
| `game/player/fight.gd`, `game/people/melee.gd` | **Keep (slimmed)** | Keep Veil's sword/spear/crossbow/blade repertoire, story/sparring yard hooks, difficulty/watch/heat rules, and Veil-specific animations. Delegate unarmed/clinch/grab/shield/disarm/catch and turn-taking/encirclement to `fighting/host.gd`, `fighting/grab.gd`, and `fighting/turns.gd`. |

---

## 4. Verification, cost & visual review

### Automated tests (`tests/anka_fights.gd`, wired into `tests/run.sh` `things`)
- **59 checks, 0 failed, 0 skipped** across two unlike invented settings:
  1. **Alley 1v4 (`People.spawn()` + `Controller.setup()` via `StandIn`)**: 4.4 m walled alley, hero 1.72 m vs four unarmed rivals of different heights (`1.52 m`, `1.70 m`, `1.76 m`, `1.94 m`), `-Z` outer facing / `+Z` inner figure under `H = PI`, height-matched punches (tall vs short fist contact `Y` difference > `0.15 m`), Wing Chun style switch, held guard blocking, `screen_open` invulnerability, corner escape & fighter separation (`>= 0.45 m`), unreachable attacker give-way, real Jolt physical fall staying inside alley walls & above floor, non-lethal surrender (`deaths == 0`) with `flee` outcome, and clean `end_fight()` releasing borrowed `People.Controller` upright with lowered hands and normal `Controller.step()` walking.
  2. **Open-yard duel with props (`walkers/rocketbox/m01` & `f01` plain humanoids + `StandIn` flanker)**: armed bat hand-to-grip contact (`< 0.14 m`), disarm & atomic mid-air catch (zero duplication on double-tap + finisher grace + immediate transition into upright `bat_guard`), armed bat rules, ballistic brick throw hitting rival, front grab resistance, rear sustained grab with live two-hand contact IK (`< 0.34 m`), human shield intercepting flanker's attack, bounded break-free on player hold (`<= player_held_max_s`), player escape via `dodge`, aimed throw, non-lethal subdue (lethal refused by default, allowed when `allow_lethal = true`), per-feature toggles (`allow_grab`, `allow_shield`, `allow_throw`, `allow_disarm`, `allow_catch`), `Lesson` sparring/teaching drill, standalone `Host.knock_over()`, and missing-data error handling.

### Hand-injected faults seen failing (`tests/anka_fights.gd -- --fault <id>`)
1. `bad_facing`: breaks `H = PI` inner figure alignment (`toe_dir dot heading = -0.560`).
2. `no_height_match`: disables `Footwork` height matching (`tall 1.436 m vs short 1.436 m`).
3. `screen_hits`: lets rival hit while `screen_open == true` (`115.0 vs 140.0`).
4. `overlap_fighters`: disables fighter separation (`min sep = 0.071 m`).
5. `no_disarm_remove`: leaves prop in target's hand after disarm.
6. `no_shield`: lets flanker damage holder instead of held shield (`player 120.0->108.0, shield 100.0->100.0`).
7. `lethal_default`: allows lethal subdue with default `allow_lethal = false`.
8. `infinite_hold`: prevents bounded hold timer from expiring.

### Alternating-turn CPU cost (`tests/anka_fights.gd -- --bench`, headless Linux, Godot 4.7.2, 4 turns × 400 steps)
| Case | Cost per fighter per step (µs) | Notes |
| --- | --- | --- |
| Before: bare `freeflow` + `turns` (5 bare fighters) | **12.5–14.3 µs** | Existing low-level controller baseline |
| After: full `Host` 1v4 alley (5 `StandIn` fighters) | **147.1–171.7 µs** | Includes `AnimationPlayer`, `Footwork`, `Feet`, `Wrists`, `CharacterBody3D` collision & separation |
| After: full `Host` 1v1 yard duel + prop + live `Grab` IK (2 Rocketbox fighters) | **312.6–321.7 µs** | Includes Rocketbox skeleton + prop carry + two-hand `Wrists` IK on both fighters |

*(Ranges include shared-host CPU load noise; GPU frame timing is unproven.)*

### Visual review & repairs (`pictures/fights` @ `6f931ced`, orphan branch, never merged)
12 four-frame strips rendered via `tools/play/draw.py` (`tests/anka_fights_views.gd`, Forward+ Lavapipe): `blow`, `block`, `fall`, `grab`, `disarm`, and `end`, each from both side and player cameras (`1100 × 170`, 254.4 KiB total JPGs).

Reference material consulted for silhouette, weight distribution, guard height, rear control holds, and weapon disarms (reference only, nothing copied):
- Boxing jab side sequence: `https://commons.wikimedia.org/wiki/File:Jab2.jpg`, `File:Jab4.jpg`, `File:Jab7.jpg`
- Boxing guard & stances: `https://commons.wikimedia.org/wiki/Category:Boxing_technique`
- Rear grappling holds: `https://commons.wikimedia.org/wiki/Category:Rear_naked_chokes`
- Disarm & close-quarters self-defense: `https://commons.wikimedia.org/wiki/Category:Self-defense`, `https://commons.wikimedia.org/wiki/Category:Military_hand-to-hand_combat`, `https://commons.wikimedia.org/wiki/Category:Judo_techniques`

Four defects caught visually and repaired (re-rendered and re-inspected):
1. **Caught bat passing through head (`disarm_side` frame 4)**: catching a prop during `disarm_snatch` left `busy_until > now()`, blocking the transition to `bat_guard`. Fixed `Fighter.hold_prop()` to immediately enter the prop's guard (`bat_guard`), added regression check in `tests/anka_fights.gd`.
2. **Held prop during grab (`grab_side` frames 1–3)**: initiating a two-handed grab while holding a prop left the prop attached; `Host.on_grab_started()` now drops any carried prop so both hands are free, and `tests/anka_fights_views.gd` steps physics frames cleanly between strips.
3. **Frozen boxing guard after `end_fight()` (`end_side` & `end_player` frame 4)**: `_bind_body()` stopped `Actor.player` without restarting it on release. Fixed `_release_fighter()` to reset bone poses and restore `Actor.player` (`Idle` / previous clip), added regression check in `tests/anka_fights.gd`.
4. **Tight rear-hold foot clearance & over-the-shoulder framing (`grab_side`, `block_player`, `disarm_player`)**: adjusted `Grab.HOLD_GAP` to `0.46 m` with shoulder-collar grip offsets (`held_fwd * 0.04`) and widened the player camera shoulder offset so both fighters and hand contacts read clearly.

### Unproven
- Real GPU / Apple M2 / mobile frame timing (all pictures rendered on software Lavapipe; benchmarks are headless CPU).
- Live switch of *Novino* and *Veil* to `fighting/host.gd` and `fighting/grab.gd`.
- Interactive human playtest of motion feel and camera shake at live frame rates.
- Independent review by someone who did not build it.
