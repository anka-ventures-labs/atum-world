# Atum World · building a story game and playable show

[PLAYBOOK.md](PLAYBOOK.md) says how to build a real place: streets, hills, light, vehicles, rooms, sound and browser streaming. This playbook says how to turn a story into a free-roam story game and a parallel mini-series (**Playable Show**) on top of that foundation — from the first story draft to a playable, verified release.

The [standing rules](AGENTS.md) apply throughout. Story, cast, missions, scripts, era rules and tuning belong to the game repository; `addons/anka_world/` never carries place names or story logic. Every general tool or runtime pattern that proves itself in two games comes back here.

## Pipeline at a glance

| Stage | Output | Gate before moving on |
| --- | --- | --- |
| 1. Source Story & World Bible | Standalone 12-stage Hero's Journey story, cast sheets, world rules | Clear premise, era/place anchor, recurring home base, complete 12-stage spine |
| 2. Dual Adaptation | Parallel teleplays + Act/Hub mission graph + `episodes.json` + mechanic curve | Static continuity & spoiler check passes; every core verb unlocks before Stage 10 |
| 3. Visual Bible & Camera Grammar | Look plates, silhouette/colour sheet, `Camera3D` profile table | Shared framing profiles defined for walk, talk, arrival, combat and show cuts |
| 4. Asset Audit & Reuse Selection | Reuse ledger across `atum-world`, `atum-world-assets`, Poly Haven and `SOURCES.md` | Every asset tagged `reused`, `adapted`, `stand-in` or `new`; licences verified |
| 5. Slice-1 Playable Blockout | Scaffolded game (`starter/new.py`), BoxMesh venue shells, Act I playable loop | Automated mission walker completes every step (including late/off-hours paths) |
| 6. Photoreal Upgrade & Parallel Show | Dressed hubs (`PLAYBOOK.md`), cast upgrade, browser PCKs, Episode 1 render | Matched views pass; browser cold-boot budget met; Episode Jump-In links verified |
| 7. Independent Audits & Give-Back | Story audit, visual/motion/perf audit, upstream PRs, `LESSONS.md` entry | Independent reviewer signs off; reusable systems upstreamed or deferral logged |

---

## 1. Source Story & World Bible

Write the story first as standalone source material — readable like a film treatment or season bible — before touching JSON schemas, scene files or Godot nodes. A game mission graph written without a complete story drifts into errands.

### Required elements

- **Logline & core fantasy pillar:** One sentence naming protagonist, setting, inciting problem and tone, plus the 2–3 experiential pillars (for example: *found-family crew + photoreal free-roam ports + tactile close combat*).
- **Real geographic and historical anchor:** Real cities, coastlines, eras, trade winds, architecture and material culture. Even fictional characters move through real places that [PLAYBOOK.md](PLAYBOOK.md) can survey and measure.
- **Cast bible:** Protagonist, allies/crew and antagonists. For each principal, fix: silhouette & signature colour/garment, public role, private wound/want, voice cadence, and the exact moment they enter the story. Antagonists need coherent motives — not cardboard villains.
- **Recurring home base:** A physical anchor that returns between Acts (a boat, safehouse, inn, dorm or camp) where the cast gathers, recovers and reveals quiet character turns.
- **12-stage Hero's Journey spine:** Map the full arc before splitting into episodes or missions:

| Act | Hero's Journey Stages | Dramatic Job |
| --- | --- | --- |
| Act I · Departure | 1. Ordinary World · 2. Call to Adventure · 3. Refusal of the Call · 4. Meeting the Mentor · 5. Crossing the Threshold | Establish normal life, the cost of saying yes, hesitation, first guide and irreversible departure |
| Act II · Escalation | 6. Tests, Allies & Enemies · 7. Approach to the Inmost Cave · 8. The Ordeal · 9. The Reward | Expand the world, build the crew/allies, hit the darkest defeat or moral compromise, seize the key truth or prize |
| Act III · Return | 10. The Road Back · 11. The Resurrection · 12. Return with the Elixir | Trigger the counterattack, test every skill and relationship together in the climax, show how the world and hero changed |

Do not skip Stage 3 (*Refusal of the Call*) or compress Stage 8 (*The Ordeal*): players and viewers feel the weight of the ending only when the protagonist hesitated at the start and paid a real price at the midpoint.

---

## 2. Dual Adaptation: Screenplay & Playable Mission Graph

Adapt the source story in parallel into two locked outputs that share one canon:
1. **Mini-series teleplays** (episodic scripts viewers can watch straight through, ending each episode with playable **Jump-In** hooks).
2. **Playable Act & Mission Graph** (GTA / *Veil*-style free-roam hubs with main missions, optional side missions, reactive NPCs and non-binary outcomes).

### The Rule of an Act

Every Act / Episode hub follows six structural rules proven in *Veil*:

| An Act has | Why |
| --- | --- |
| **One new hub**, larger or more varied than the last | Always somewhere fresh to explore and learn |
| **4 to 7 main missions** plus optional side missions | Finish the main line in an evening, or live in the hub for a week |
| **One anchor set-piece or boss** with **at least 3 viable approaches** (e.g. stealth/infiltration, social/persuasion/bribe, direct combat/storm) | Player agency survives the climax; no single brittle solution |
| **One new capability for the hands** (weapon, combat move, traversal/vehicle/vessel, disguise or ally skill) | Each Act plays noticeably differently from the last |
| **One local home base / hideout** | Grounding, save/rest rhythm and crew scenes |
| **One closing scene** that visibly changes the world and opens the road to the next hub | Clear episode payoff; previously cleared hubs stay open and remember what happened |

Design **non-binary failure and fallbacks**: failing a stealth check, missing a timed window or losing a persuasion roll should route into an alternate path (escape, brawl, bribe, jailbreak or later-hour retry) rather than a hard fail-screen whenever the fiction allows.

### Mechanic-Intro & Mastery Curve

Map every player verb across the Acts before writing mission logic:

| Rule | Check |
| --- | --- |
| **One Act, one flagship introduction** | Introduce a new core mechanic inside an early main mission with safe stakes, then test it under pressure in the Act climax |
| **Full kit unlocked by Stage 9** | Never unlock a core combat move, traversal tool or ally verb for the first time in the final Act — players need an Act to master it |
| **Stage 11 (*Resurrection*) tests everything together** | The finale must offer viable routes using the full accumulated repertoire (stealth, social, combat, traversal, allies) |
| **One key, one meaning** | Keep controls consistent across exploration, vehicles/vessels and combat (see [LESSONS.md](LESSONS.md)) |

### Continuity & Spoiler Ledger (`episodes.json`)

Both the teleplays and the game's mission/cutscene data bind to one canonical manifest (for example `game/story/episodes.json`) checked by a static script (for example `tools/check_episodes.py`).

Each episode record locks:
- `id`, `title`, `act`, `hub`, `stages` (Hero's Journey stage numbers covered)
- `entry_conditions` and `exit_state` (world flags set on completion)
- `known_facts` (what the protagonist and audience know by the end of this episode) and `forbidden_spoilers` (names, twists or revelations that **must not** appear in dialogue, journal cards or ambient gossip before this point)
- `cast_present` (who is physically in this hub — preventing the same NPC from appearing in two cities at once)
- `missions` (main and side mission IDs), `cutscenes` (cutscene IDs), `audio_refs` (verified voiced clip paths)
- `jump_in_points` (exact game scene/checkpoint IDs where a viewer can jump from the episode straight into gameplay)

Run the static checker on every story or script change. It must verify that every referenced mission, cutscene, NPC, flag and audio file exists, that no cutscene or mission leaks a future `forbidden_spoilers` fact, and that every episode maps cleanly to playable Jump-In checkpoints.

---

## 3. Visual Bible & Camera Grammar

Before building environments or generating episode frames, lock a concise Visual Bible (following *Bad Standing*'s *Two Thursdays* pattern) so the game and the mini-series look like one work:

1. **Character continuity sheet:** Facial identity plate, full-body gameplay silhouette, wardrobe layer rules (which pieces detach by scene), and distinct accent colours per principal so they read across a crowded street or deck.
2. **Atmosphere & lighting targets per hub:** Latitude, season, prevailing weather, time-of-day colour anchors and real reference photographs (kept out of Git unless rights-cleared; see [AGENTS.md](AGENTS.md) §6).
3. **Shared `Camera3D` profile table:** Define vertical FOV, camera offset and framing guarantees per activity once, and reuse them in both gameplay and show renders:

| Activity | Starting `Camera3D` guidance | Framing guarantee |
| --- | --- | --- |
| Exploration / Walk | ~60–65° vFOV, shoulder/trailing offset | Lead on left or right third, feet clear, path ahead readable |
| Arrival / Reveal | ~42–48° vFOV, architectural foreground past profile | Landmark, doorway or threshold framed with the player in view |
| Conversation | ~35–40° vFOV, eye height, 1.5–2 m from group centre | All speakers' eyelines and background threats readable |
| Combat / Brawl | ~50–55° vFOV, elevated midpoint, widens for flankers | Feet, hands and flanking threats stay visible; never invert movement input when crossing the line |
| Vehicle / Vessel | ~58–68° vFOV, speed-responsive boom + interior cabin view | Horizon, lane/waterway ahead and helm/controls readable |

Measure in engine at human scale (1.8 m reference actor, `KEEP_HEIGHT`, 16:9) and adjust from real captures.

---

## 4. Asset Audit & Reuse Selection

**Never build or generate a new asset or system until you have checked what already exists.** Perform a structured audit across four sources in this order:

1. **Shared engine modules:** Read [addons/anka_world/README.md](addons/anka_world/README.md), the [system table](PLAYBOOK.md#3-build-from-shared-systems) and the [gap list](PLAYBOOK.md#not-here-yet). Never copy an engine module into a game to edit it; extend it here or add a setting ([AGENTS.md](AGENTS.md) §1).
2. **Shared cleared assets in `atum-world`:** Check [assets/README.md](assets/README.md) (`cars/*`, `people/*`, `walkers/*`, `hands/*`, `sounds/*`, `skies/*`, `plants/*`, `sand/*`, `walls/*`, `stones/*`) and pull needed folders with `python3 engine.py add ENGINE assets/<folder>`.
3. **Studio cast & scan libraries:** Check `atum-world-assets` (for example the `atum-cast` paired-photo actor pipeline and cleared body/garment scans), `tools/polyhaven.py` (CC0 surfaces, rocks, foliage, skies with real metric scale) and [SOURCES.md](SOURCES.md) (open elevation, LiDAR, OSM, iNaturalist and audio libraries).
4. **Proven sibling-game patterns not yet upstreamed:** Before inventing a mission runner, watch/heat system, horse/vessel controller or cutscene engine from scratch, inspect existing studio implementations (such as *Veil*'s `docs/GIVING_BACK.md` list) and plan to upstream the general part rather than writing a third copy.

Record the result as an **Asset Reuse Ledger** in the game repo (`docs/ASSETS.md`):

| Subject / System | Category | Disposition (`reused` / `adapted` / `stand-in` / `new`) | Source / Module | Licence & Credit Status | Notes / Debt |
| --- | --- | --- | --- | --- | --- |
| Sky, sun, sea & rain | System | `reused` | `addons/anka_world/lighting`, `water`, `weather` | Internal | Pin commit via `engine.py` |
| Crowd walkers | Cast | `reused` | `assets/people/lookout` | MIT (credit required) | Stand-in until period wardrobe |
| Hero vessel | Vehicle | `new` | Measured from historical plans | Verify before pack | Blockout hull in Slice 1 |

Every `stand-in` is tracked debt ([AGENTS.md](AGENTS.md) §2). Unclear licences stay out of Git and builds ([AGENTS.md](AGENTS.md) §6).

---

## 5. Slice-1 Playable Blockout & End-to-End Story Proof

Prove the game loop and Act I story **before** spending weeks on photoreal dressing.

1. **Scaffold the repo:**
   ```sh
   git -C atum-world fetch origin
   python3 atum-world/starter/new.py "Title of the Game" FOLDER
   ```
   Keep story saves in an isolated save prefix so test runs never touch a player's saved game.
2. **Use swappable venue shells:** Author each interior, dock, square or landmark as a standalone scene file with three stable node groups (proven in *Wanderlust*'s `story-slice.md`):
   - `Floors` — `MeshInstance3D` walkable surfaces
   - `Solids` — `MeshInstance3D` collision bounds (with door metadata where toggled)
   - `Anchors` — named `Marker3D` interaction, spawn, seat, camera and mooring points
   
   Start with untextured `BoxMesh` shells at real metric dimensions. When photoreal venues replace them in Stage 6, keeping those node groups and anchor names means zero mission or story code breaks.
3. **Wire Act I / Episode 1 end-to-end:** Connect the opening title cards, home base, main missions, at least one side mission, the Act I mechanic introduction, all 3+ climax routes and the closing transition to Hub 2.
4. **Build an automated end-to-end mission walker immediately:** Follow *Veil*'s `tests/game_ways.gd` pattern — a headless script that plays every step of every mission, tests every climax route, **and lets an in-game day pass first** to expose time-of-day locks, missing markers, broken doors and stuck NPCs. A static check of JSON flags is not enough; the walker must execute the actual mission steps in the running game.

Do not move to Stage 6 until Slice 1 runs cleanly from title card to Act I ending and the mission walker passes with zero errors.

---

## 6. Photoreal World Upgrade & Parallel Show Production

Once Slice 1 proves the story, pacing and controls, upgrade the visuals and produce the matching show episode in parallel.

### Photoreal world and cast upgrade
- **Sketch → Survey → Dressed:** Follow [PLAYBOOK.md](PLAYBOOK.md) for every hub: real ground/seabed heights first (`tools/measuring/ground.py`), real streets/harbours and facades from surveys and photographs (`tools/streets`, `tools/houses`, `tools/landscape`), then measured interiors (`tools/interior`), real species (`tools/planting`), sound banks (`audio/bank.gd`) and period props.
- **Swap shells in place:** Replace each `BoxMesh` shell with its dressed scene while preserving `Floors`, `Solids` and `Anchors`, then re-run the Stage 5 mission walker to catch blocked doors, shifted bays or floating actors.
- **Upgrade cast & voice:** Replace stand-in actors with full `atum-cast` / licensed rigged characters and wire recorded voice lines + subtitles.
- **Browser & streaming budget early:** Follow [PLAYBOOK.md · A build for the browser](PLAYBOOK.md#a-build-for-the-browser). Keep the initial WebGL boot under the download budget (~50–65 MB Brotli) by moving heavy hub assets, crowds and regional scans into supplemental `.pck` / `onward/later.gd` packs.

### Parallel mini-series episode production
Produce the matching episode from the same `episodes.json` beat sheet, visual bible and audio bank via whichever output pipeline fits the milestone:
- **In-engine deterministic filming (preferred for shot-exact Playable Shows):** Render 1080p 24 fps shots directly from the dressed Godot world and cast using deterministic simulation scripts (the `atum-world-assets` `street-v35` `film.gd` / `sound.py` / `reel.py` pattern), guaranteeing 100% continuity between what the audience watches and what they play.
- **Pre-vis / Screening Room & keyframe-to-video:** For early greenlight or when external video generation is used, generate cohesive 16:9 keyframes locked to the Visual Bible, sync them with the game's real voiced `.ogg` clips and subtitles, and expose clickable **Jump-In** links into the matching game checkpoints.

---

## 7. Independent Audits & Give-Back

Before marking an Episode/Act shipped, run two independent reviews (by a person or agent who did **not** build the batch; see [AGENTS.md](AGENTS.md) §5) and return general improvements upstream.

### Audit A · Story & Continuity
- Re-run `check_episodes.py` and the full mission walker (including off-hours and late-day runs).
- Play or walk every main and side branch checking for: timeline/spoiler leaks, NPC clones in two places, silent dead-ends when a player ignores a hint or fails stealth, and mismatch between voiced audio, subtitles and journal text.
- Verify every Episode **Jump-In** checkpoint lands the player in the exact state, location and cast lineup shown on screen.

### Audit B · Visual, Motion & Performance
- Capture fixed views in daylight, dusk, night and weather across both quality tiers (`verify_views.py`, `compare_views.py`) and lay them beside real reference photographs.
- Inspect combat, traversal and cutscenes **in motion** (at least 10 frames per second flipbooks or live video — single stills hide foot sliding, clipped hits and camera snaps).
- Measure frame-time tails with `lab/pace.gd`, check specular/foliage flicker with `lab/flashes.gd`, check browser audio seams with `tools/play/clicks.py`, and test browser streaming over a throttled connection.

### Give-Back to Atum World
Every finished Act or Episode ends with one of two lines in the game's change log ([AGENTS.md](AGENTS.md) §3):
- What moved upstream into `atum-world` (with invented-data tests, two distinct contexts, cost/limits and a README entry), **or**
- Why it stays local and which second game would trigger extraction.

Any bug or design trap that cost more than an hour goes into [LESSONS.md](LESSONS.md) in the same batch.
