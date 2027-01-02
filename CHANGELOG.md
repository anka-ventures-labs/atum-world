# Change log

## Compatibility (WebGL 2) linear-to-sRGB sky conversion · 2 January 2027

From *Veil*'s browser investigation (`fix/web-skin-and-squad-cast`, `2c6eb05`): in `gl_compatibility` (WebGL 2 / desktop Compatibility), `lighting/sky.gdshader` previously wrote linear radiance directly to `COLOR` and `lighting/sky.gdshaderinc` sampled `anka_overcast_map` (`source_color`) without converting sRGB to linear, turning the daytime sky dark blue and crushing ambient shadow fill for any project that did not rewrite shaders with `display/simple_files.gd`.

- **`lighting/sky.gdshaderinc`** now includes `display/simple.gdshaderinc` under `CURRENT_RENDERER == RENDERER_COMPATIBILITY`, defines `SKY_IN(c)` / `SKY_OUT(c)` (no-ops in Forward+/Mobile), and wraps `anka_deck_texel()` in `SKY_IN()`.
- **Night and dusk.** The exact sRGB curve was not enough near black, where the engine reads colours with a rounded one: a night sky came out as 2, 9, 25 of 255 where Forward+ shows 9, 15, 29, and white under an even sky of 0.004 was black. `SKY_OUT` now hands over the number that the engine reads as the light meant, and for the pass that lights the scene makes up for the two further rounds it goes through. Games that used `simple_files.gd` get the brighter night too. By day their sky moves by 1 of 255 at most.
- **`lighting/sky.gdshader`** wraps its output `COLOR` in `SKY_OUT(...)` and marks `OUTPUT_IS_SRGB` handling so `display/simple.gd` / `simple_files.gd` leave both files untouched — preventing double-gamma in games like *Novino* and *Wanderlust* that run `Simple.adapt()` or `simple_files.gd`.

Measured on an M2 in 4.7.2, 480×300, linear tone curve, of 255 (Forward+ / Compatibility before / now):

| | Forward+ | before | now |
| --- | --- | --- | --- |
| Clear day, sky overhead | 88, 119, 178 | 22, 46, 113 | 88, 119, 178 |
| Clear day, underside of a white ball | 184, 168, 151 | 137, 119, 106 | 184, 170, 156 |
| Closed sky from a picture | 199, 209, 220 | 235, 255, 255 | 199, 209, 220 |
| Closed sky, underside of the ball | 92, 91, 88 | 64, 67, 68 | 97, 97, 95 |
| Dusk with `grade`, sky | 145, 166, 224 | 64, 87, 169 | 145, 167, 224 |
| Night sky | 9, 15, 29 | 0, 0, 0 | 9, 15, 28 |

Forward+ is the same to the byte in all ten views. `Simple.adapt()` changes no pixel. Left as it is: the shaded side of a ball under a low sun is about 10 of 255 brighter than in Forward+ and its underside 20, and level ground in a low sun far brighter (227, 214, 235 for 142, 144, 190), since Godot's simple renderer adds sun and sky as screen colours, which `tools/play/web/renderer.js` mends in a browser. With AgX whatever is brighter than white stops at 206.

`tests/anka_sky_compatibility.gd`, in the light part of `tests/run.sh`, checks even skies and a white ball within 2 of 255. For a clear day, a closed sky, dusk and night it checks the sky against `atmosphere.gd` within 4 of 255 and the shaded side of the ball between 75% and 130% of the predicted luminance. It compiles all 15 spatial shaders that include the sky, as written and as turned. It fails in Compatibility on the sky of `bc7e816d`, without `SKY_IN`, without the guard and with the exact curve alone, and on a name defined twice. Not seen in a browser or on Linux from here. The cost was not measured.

On 3 January the test also caught light in a black reflection. Godot 4.7.2 copies the first cubemap level directly and filters the others through another colour conversion. The correction for matt surfaces now fades to zero per channel below one sRGB byte step. Reading the first level with red and green magnified eight times, a sky of (0, 0.000001, 0.2) went from (55, 55, 123) to (0, 0, 123) of 255 in Compatibility. All eight 320 × 200 day, overcast, dusk and night pictures on the M2 stayed byte-identical to `cf61da30` across both renderers.

Everything went into Atum World.

## Roadside foliage exclusions and low-beam shadow opt-out · 2 January 2027

From *Wanderlust*'s PR #134 workarounds (`places/bixby`):

- **Roadside foliage exclusion zones (`landscape/profile_verge.gd`, `landscape/profile_land.gd`, `onward/profile_road.gd`):** `options.growth.exclude` (array or per-section dictionary) and runtime `road.exclude_foliage(section_id, zones, margin, crown)` accept axis-aligned or rotated XZ rectangles (`Rect2`, `{rect}`, `{min, max}`, `{at, size, turn}`) with optional fixed `margin` and plant-breadth `crown` clearance so procedural road, yard and fixed foliage never spawns inside roadside decks, overlooks or buildings. Runtime clearing waits on any in-flight `Thicket` task before mutating stored roots and invalidates only affected world tiles.
- **Headlight shadow opt-out (`vehicles/lights.gd`, `vehicles/car.gd`):** `lights.setup(..., beam_shadows := true)` and `car.open(..., {"beam_shadows": false})` (also forwarded by `ride.setup()`'s `with`) let a game keep the low-beam `SpotLight3D` lit without shadow maps when WebGL 2 / `gl_compatibility` wide-cone shadows stripe across flat ground or facades. Defaults remain unchanged (`true`).

Review caught missed crown-expanded corners and positive edges, mutable or malformed zones, duplicate registrations and stale pins, cover candidates and tiles. Planting and runtime removal now use the same inclusive geometry. Thicket refreshes near forms even when the last tree disappears while the eye is still, and retries interrupted partial tiles.

`tests/anka_profile_exclusions.gd` and `tests/anka_web_budgets.gd` cover both features on invented data, including low beams after taking and restoring a car. Review regressions failed on the original round or injected faults. A headless stream check also cleared a 42-root survey during a Thicket task, moved the origin and reloaded the section. Live browser headlight striping and real Bixby roadside overlooks have not been re-run from this repo.

Everything went into Atum World.

## Browser traffic, reflection, fronts and court budgets · 2 January 2027

From *Novino*'s browser wishes 12 and 13 (`origin/feat/living-town-8` `8c4c3e7`), opt-in WebGL 2 draw, upload and shadow budgets with desktop defaults unchanged:

- **Player-car shadow proxy & cabin mirror budgets (`streets/ride.gd`, `vehicles/car.gd`, `vehicles/mirrors.gd`):** `ride.light_shadows` passes the vehicle's distant shadow mesh (`fleet.distant.models[folder].shade`) into `car.open()` as a `SHADOWS_ONLY` proxy while turning off shadow casting on detailed body parts; `car.shadows(on)` toggles the proxy without re-enabling full-body shadows. `car.open()` also forwards opt-in `mirror_every`, `mirror_across`, `mirror_reach` and `mirror_small` (`mirrors.setup(..., include_small)`) to throttle cabin rear-view `SubViewport` rendering on constrained devices.
- **Reflection probe cadence and paint exclusion (`surroundings.gd`):** opt-in `min_frames`, `light_change` and `include_paint` (`Surroundings.PAINT` layer exclusion, live-updating `cull_mask`) let a game cap mid-ride six-face probe bursts without changing default capture cadence.
- **Fronts far-tile merging, driving culling hysteresis and GPU-merged sign strips (`fronts/fronts.gd`, `fronts/boards.gd`):** `far_tile_merge`, `far_body_merge` and `far_shadows` merge distant tiles, decks and roof bodies into fewer draws and optionally drop far roof/deck shadows; `move_step`, `turn_dot`, `cull_spare`, per-wall `_wid` signature caching and `shade > 0.0` gating reduce `sparing` re-uploads while driving; `boards.gd` `by_hand_scale` and `by_hand_strip_rows` pack look and shine channels in a GPU merge pass per strip instead of per-row readbacks.
- **Spatial sports-court batching (`roadside/courts.gd`):** opt-in `batch_cell`, `surface_cell`, `shadow_cell` and `shadow_reach` in `Courts.setup()` merge court paint, net posts, hoops, goals and cages into cell meshes with separate shadow-only proxies.

Review caught a missing proxy on the first locally managed ride and extra shadows on attachments. Reusing a probe or appending courts now preserves the intended layers and existing children. A stationary camera sees changes to near shadow reach, and the no-camera path uses the current observer. Rounded sign rows stay aligned through the last strip, including fractional scales. The atlas releases its scratch nodes on completion or interruption.

`tests/anka_web_budgets.gd` exercises the seven shared scripts with invented data and a stock car. Run it with a window for the extra fractional-scale readback checks. On an M2 with Godot 4.7.2, default court and front frames matched the main branch pixel for pixel. Full-size sign RGBA matched the old CPU join exactly on Forward+ and within one level of 255 on Compatibility. Real browser / GTX 1650 / phone timings come from *Novino*'s browser measurements and have not been re-run on those devices from this repo.

Everything went into Atum World.

## Grass on hills again · 2 January 2027

*Wanderlust* saw it in Santa Monica: on its slopes, 12 to 16 m high, no lawn had a blade. `planting/turf.gd` and `lawn.lay()` set `reads`, `weedy`, `uneven`, `heights` and `level`, and the shader knew none of them. One branch had given them to `lawn.gdshader`, another had moved that shader into `lawn.gdshaderinc`, and the merge of 1 January (`aaedf527`) kept only the move. Godot sets a parameter that no shader has without a word, so the grass stood at a height of zero, below the hill, and read its edges wrongly.

- **`planting/lawn.gdshaderinc`** has them again, for blades and for scanned turf, plain and `"lush"`. Each corner of a tuft now stands on the ground below itself. With one height for a whole tuft, blades on a slope of 1 in 3 began 4 cm under it.
- Grass on a hill is lit with its slope. Lit as on a level, it stood out like straw on a bank turned from the sun.
- From the brow of a hill more than 7.3 m over the middle of its square there was no grass at the feet. `lawn.update()` counts from the highest ground now.
- Where the square that goes with the eye ends, its last metre was carried on for ever, which a fast car could outrun. Nothing grows past it.
- At the last row or column, lighting uses the distance between the samples the height map can supply. A plane rising along Z now receives the same light with two rows as with eight. A missing height map gives level ground. Invalid map dimensions hide the lawn, and a negative height limit no longer inverts the culling box.
- `turf.gd` used to look for grass every two metres and could miss a whole 80 cm verge. It now checks every red pixel, eight at a time. On an M2, six runs of 100 checks on a 224 × 224 map without grass took 0.133–0.136 ms per check (previously 0.039 ms), once per new square. With grass throughout, the check took 0.020–0.021 ms (previously 0.014–0.015 ms).

`tests/anka_sloped_lawn.gd` draws blades and turf from the side, in Forward+ and Compatibility, and holds every pixel against the ground: 0.8 cm under it to 11 cm over it. The old code fails it, and so does each of seven faults put in by hand. Level lawns are the same to the pixel in 24 views of both renderers. Full lawns alone at 1280×720 on an M2 (Vulkan, six turns each) took 3.6 to 3.8 ms on a level and 3.8 to 3.9 on a hill for blades, 3.8 to 4.3 and 3.9 to 4.4 for scanned turf: about 0.1 ms, hardly more than noise. Not seen in a browser or in Santa Monica from here.

Everything went into Atum World. Games with lawns on hills have them with the next pin.

## Faster, stricter Web pack budget fitting (`tools/play/web/lighten.mjs`) · 2 January 2027

From Mirasa's row `32a` feedback (where re-Brotli-ing a desktop pack took ~108 s per single texture step):

- One reader checks all 47 Godot 4.7.2 image formats and walks every layer before deciding whether to shrink. Unknown format and encoding errors identify the layer and, when available, the entry. Pack inspection rejects incomplete images, mismatched arrays and trailing bytes. PNG, WebP and Basis Universal payloads stay intact.
- `fitPackBudget()` plans coverage-ordered rounds using mip offsets. It skips Brotli entirely when VRAM alone rules out a fit. Transfer fitting uses a size estimate and bounded binary search, keeping the fitting pack and its matching compressed bytes. It checks for single-step rebounds. The minimum is guaranteed when compressed sizes are non-increasing.
- Review checks matched 512 prefixes from 32 invented packs against the previous one-step loop. Godot 4.7.2 reloaded a stripped raw image and a two-layer array. In `tests/web_packs.mjs`, the 16-texture case took four compressions for eleven cuts and the 64-step plateau took five instead of 65. Mirasa's desktop pack has not been timed again.

Everything went into Atum World.

## Browser walls, saves, outdoor budgets, packed pictures and desktop shelf · 2 January 2027

From *Novino*'s browser wishes 07 to 11 (`origin/feat/living-town-8` `ef64695`), folded cleanly into the shared engine with defaults unchanged on desktop.

- **Near walls in Chrome on NVIDIA OpenGL ES (`fronts/front.gdshaderinc`, wish 09):** Unrolled the two-iteration `for` loop in `anka_bills()` into two `anka_bill()` calls so Chrome 159 ANGLE/GL-EGL no longer silently drops depth-only and shadow draws of near walls.
- **Browser saves (`interface/keep.gd`, `tools/play/web/pack.mjs`, wish 08):** `pack.mjs` patches Godot 4.7.2's `GodotFS.sync()` to queue one follow-up flush instead of dropping concurrent calls (`Already syncing!`) and exposes `window.atumSyncFS`. `interface/keep.gd` adds `erase(slot)`, `sync_status()`, `STORAGE_BLOCKED`, and on Web mirrors verified `ATUMKEEP` bytes and deletion tombstones synchronously into `localStorage` (`atum-keep:`) with first-use reconciliation and protection for both the primary and reserve. The queue reports errors, retries after failure and leaves unrelated IndexedDB transactions alone.
- **Outdoor browser budgets (`lagoon/lagoon.gd`, `lagoon/still.gdshader`, `planting/grove.gd`, `roadside/spread.gd`, wish 07):** Opt-in `lagoon.ripple_octaves` (default 13) and `lagoon.sky_rays` (default 5, emitted only when `reflections` is true), `grove` `far_shadows` (default `true`) and `min_shadow_height` (default `0.0`, applied to both `shade > 0` shadow-only nodes and `shade <= 0` mid forms), and `Spread.lay()` `shadow_mesh` + `shadow_block` for low-poly shadow proxies in tighter cells.
- **Stripped raw textures on Web (`pictures.gd`, wish 10):** `_source_md5()` falls back to `packed.json` when raw source files are absent from a browser pack, with thread-safe per-folder cache invalidation.
- **Desktop shelf opt-in (`tools/play/web/shelf.js`, wish 11):** Desktop builds can now opt into IndexedDB disk-backed packs via `window.atumWeb = { shelf: true }` while staying off by default.

Review reproduced stale and protected save conflicts, failed flushes, stripped plant textures, wrong shadow ranges and uneven sky sampling on invented inputs. The 13-wave default keeps its original spacing. The 4.7.2 single-threaded Web template patched twice identically. Native M2 captures are a separate check from the original Chrome/NVIDIA report. Browser reloads under real quota pressure and hardware-specific performance remain unmeasured here.

Everything went into Atum World.

## What *Novino* still missed in the light and the ground · 2 January 2027

From its own notes and its sixth wish, the skyline with its own patch. The new scene controls are optional. Compatibility uses half precision for the filtered skyline and threadless builds divide the work by default.

- **Lakes mirror their town in a browser.** The filtered roof texture read black without support for linear filtering of 32-bit floats. And without threads all of it was reckoned in one frame, after every metre: 1 to 19 ms for the lamps and 3 to 6 for the roofs of Ocean Park on a desktop, two to three times that in a browser (*Novino*'s numbers). Each table now takes up to eight slices by default without threads. `environment/skyline.gd`.
- **`rig.lens`** opens the camera for a scene. **`behind`** in a row of `grade` is a red in the west that clouds hide, while the lamps of the city still light them up. A row may leave a colour out that its neighbour has.
- **`canyon.light()`** may be called in every frame. It updates materials when shade or bounce changes.
- **`paving.worn_lawns = false`** takes the dearest part out of far lawns, and **`paving.set_mends()`** (`"mends"` in a pack) says how dark a filled hole may be.

`tests/anka_evening_light.gd` and `tests/anka_walls_and_water.gd` prove each, and ten faults put in by hand were seen. Before the review fixes, seven views of an invented street in both renderers matched the previous ones, within the one to three steps of 255 by which single pixels differ between two runs. Not seen in a browser from here: *Novino* saw the lakes in Chrome with the earlier patch. Everything went into Atum World.

The engineering review fixed worker references that kept a skyline alive, stale lamp tables after replacement, and uneven table sizes. Slices now accumulate in input order. Canyon bounce follows the actual light energy. Missing grading colours use their neutral values and grade rows leave the base profile intact. Paving orders the mend multipliers and uses explicit texture gradients for lawns and beach edges. The five-argument sward helper still works. Tests cover both worker and sliced paths, live finish overrides, invalid pairs, and the two lawn shader variants. Desktop Compatibility and Forward+ drew the test towns. Browser and aesthetic checks of the review changes remain separate. Everything went into Atum World.

## Scanned turf takes 25 to 37 percent of its previous time · 2 January 2027

Every card of `planting/lawn.gd` did the sums of its shader for six corners, also where no lawn is. Now it has four, and stops at the map. On an M2 at 1280×720 in Ocean Park: 3.2 to 0.8 ms in a street, 3.7 to 1.0 on the grass, 3.5 to 1.3 beside it, and the whole street at full quality 24.6 to 22.2 ms.
Four views were compared with the ones before: equal, but for 4 pixels by one step of 255 in the fourth, which two runs of the old code differ by as well.

What else the street is made of there, each part hidden in turns: house fronts 7.0 ms (they fill the picture), the sun's shadows 3.0, plants 2.6, smoothed edges 2.5, mirrored surroundings 1.2, shade in corners 1.2, far country 0.6, furniture 0.4.

Everything went into Atum World. Games that use `"turf"` have it with the next pin.

## What the Californian coast found in the sixth round · 2 January 2027

*Wanderlust* compared its own code with the newest engine, one system at a time, before giving its own up. Seven things were worse here, and would have been heard or seen.

- A fast car, or one that stopped just behind the circle of an exit, stayed on a road that had ended. `onward/corridor.gd` now counts it as crossing up to `past_end` metres behind, 90 to begin with, or an exit's own `"beyond"`.
- `place_sound.gd` forgot the closed windows of a car as soon as a place had rooms. `sync(dt, ear, loss, glass)` takes them off everything outside.
- With rooms registered, a wall was taken off twice: once by the list of a place and once by the acoustics. The street was almost silent from a bed by the window. It is now taken off once, and `voices.play(…, {"inside": true})` says that a sound is in the same room.
- A page that streams its sound (`audio/general/default_playback_type.web=0`) was taken for one that plays samples, and the other way round, so no wall made anything duller there. The setting counts Stream as 0, the audio server as 1.
- After the car had driven itself to its goal with a speed held, it went on by itself. `streets/driver.gd` lets go of the speed on arrival.
- `interior/rooms.gd` built a whole house in one frame, even when asked to do it gently. It now takes the scene file, the building and the outside in turn, and gives the file back when the house is far away.
- The wall over a door could only be told in numbers. A shell made as a scene now has a group `Overheads`, so the eye stays below it, and a door knows its anchor.

Tested with invented places in `tests/anka_corridor.gd`, `tests/anka_acoustics.gd`, `tests/anka_room_sound.gd`, `tests/anka_pullout.gd` and `tests/anka_rooms.gd`, each seen failing without its change. Everything went into Atum World.

## Sixth round review · 2 January 2027

- A tap on a question no longer moves a slider behind it. Letting go over a slider releases the button where the pull began. A new touch with the same number starts afresh if a browser lost the last release.
- A tap begun while a question settles cannot answer it on release. A mark and a button absent on the first frame of a new state also wait. Each fitted window keeps its own point size, so closing it leaves the others alone.
- Giving a fleet the richer copy of a model again replaces it in standing and spare draws without leaving another node behind.
- The windowed vehicle test now measures the body and shadow separately from the ground shade and plates. On the M2 those added 12 triangles in Forward+ and 14 in Compatibility. The latter keeps paint in half precision, which the test now checks.

Reproduced in Godot 4.7.2 with synthetic fingers in `tests/anka_touch.gd` and `tests/anka_screens.gd`, and with two stretches in `tests/anka_far_vehicles.gd`. Everything went into Atum World.

## What a browser version of *Novino* found wrong in the engine · 2 January 2027

*Novino* keeps a list of wishes (`docs/engine-wishes` there). The first five are here, two of them with its own patches.

- A finger that pulls the settings no longer changes the slider that it landed on: `interface/pulled.gd`, which `Screen.roll()` gives from now on.
- `planting/lawn.gdshaderinc` asked `textureQueryLod`, which no browser has, so a lawn with a picture did not compile there. `tests/shader_names.py` now reads every shader for that question.
- `touch.show_state(to, {"settles": 0.6})`, and `settles` of every screen: a card, a question or a scene that comes up under a thumb that still strikes does not take its next tap. The wait of a screen now counts real seconds, also in slow motion.
- `Screen.fit_points(window)` and `Screen.unfit(window)` for games that are drawn for one size and stretched.
- On a small crowded screen the large button stays under the thumb, whatever the order of the table.

All tested in `tests/anka_touch.gd` and `tests/anka_screens.gd`, each seen failing without its change. The lawn's fault was seen in Chrome by *Novino*. Nobody has tried any of it on a real phone yet. Everything went into Atum World.

## Far vehicles behind the eye are left out · 2 January 2027

All light copies of a vehicle were one draw as long as the street, so those behind the eye were worked through as well. `vehicles/distant.gd` now has one for every 80 m (`stretch`), and the engine leaves out those it does not see. Nobody who uses it changes anything.

- On an M2 a third to 60 % fewer triangles than one draw. With 260 vehicles at most a millisecond, mostly hidden by the screen's rate; with 1,560 of them 20 to 34 ms became 12 to 17 looking out of the street. The script takes 0.27 ms more for 60 that move, about 1 ms for 360. Numbers, limits and the way back: [vehicles](addons/anka_world/vehicles/README.md#stretches-of-street-in-distantgd).
- `tests/anka_far_vehicles.gd` looks for triangles behind the eye, shadows from behind it, whoever crosses stretches, whoever comes and goes, and nodes left behind on a long drive. Seen failing with one draw, without giving nodes back, without shadows and with a box too small. `tests/far_vehicles_bench.gd` measures and takes the pictures.
- Not measured: a slow processor, a GTX 1650 and a phone.

Everything went into Atum World. *Novino* found it and can take it with the next pin.

## A building's wall over its door keeps the eye out · 2 January 2027

*Novino*'s `ground.overheads` is now in reach of a building from data: a row of `solids` with `"overhead": true` is drawn like any other, stops nobody who walks, and the eye behind them stays under it. `interior/rooms.gd`, tested in `tests/anka_rooms.gd` with a barn.

Everything went into Atum World.

## Water behind houses draws no mirror · 2 January 2027

Ocean Park, stood from its package, took 35 ms in a street on an M2 (1280×720, full quality). Leaving out one part at a time showed that 10 of them went into the mirror of a lake that the row of shops hides: the mirror asked whether water lies in the frustum, not whether it can be seen.

- `environment/mirror.gd` takes a `sight`, `environment/skyline.gd` answers it from its map of houses, `place/mounted.gd` joins them. The same street now takes 24.7 ms, 1,159 draw calls instead of 2,255, with the same picture; by evening 31 became 24. Where the lake is in view it still costs 6 to 7 ms. A wet street gets the mirror that hidden water leaves.
- `place/mounted.gd` gives the skyline its map of houses also where no lamps stand.
- `finish/finish.gd`: leaving out the plants no longer breaks off at the potted shrubs of the shops. Seen in Ocean Park, no test of its own.
- `tools/play/place.py` no longer takes a folder for present where only Godot's side files of a dropped one are left. Found by taking Ocean Park into a game by its new list.
- `tests/anka_walls_and_water.gd` looks at a lake from behind a house, between two, over the roof and from the shore.

Everything went into Atum World.
## The browser test finds the starter's end again · 2 January 2027

`tests/stream.mjs` adds a line to the starter's `_exit_tree()` and looked for it in one line; with a mounted place it has three. Only the test changed.

## Keep shared assets where the game uses them · 2 January 2027

If a place needs an engine folder that the game has pinned somewhere else, taking the place now stops before moving that folder or replacing the mount. The game accepts a null shared list as empty, just like the package tool, and reports malformed entries before building the scene.

Everything went into Atum World with tests for a custom asset path and both kinds of manifest.

## The story clock runs with the lights off · 2 January 2027

A mounted place with its lighting rig turned off can still open buildings and advance timed missions. Its rooms no longer ask a missing sun for light. A place sharing another host's rig still leaves time to that host.

Everything went into Atum World with a mounted story that opens an office and checks the clock.

## Keep old trips safe and give the player back control · 2 January 2027

- Listing a save that cannot be upgraded protects it from autosaves. A missing upgrade step owner stops the upgrade. Old settings no longer run the game's save upgrades. Imports choose the newest matching trip and refuse newer formats.
- Stairs take precedence over the ground beneath them. Automatic doors stay open while someone is in the way. A mounted story keeps its buildings, and visiting again no longer adds copies of the same floor.
- Removing a building clears its obstacles and room sound. Leaving the game restores outdoor sound. Turning back or failing to load the next road releases the scene that was set aside.
- Losing a horse or scooter releases the rider. Getting caught outside a mission no longer prevents later saves. A new game starts with the original doors, lessons, disguise and cruise controls.
- The game and exporter follow the files named in the story manifest, including lists of mechanics. The story checker reports malformed fight and stealth lists without crashing.

Everything went into Atum World with regression tests on invented trips.

## A place names the shared folders it draws with · 2 January 2027

Ocean Park stood in a fresh game without its plants and sand: they are Atum World's folders, the game had not pinned them, and nothing said so.

- `place.package.json` takes an optional list `shared`. `tools/play/place.py take --engine` brings what the game lacks, `check` and `place/mounted.gd` refuse with the command that brings it.
- `engine.py add` with several folders put them under `game/` also in a game whose project lies at the root. It now follows the addon's place.
- `tests/place.py` and `tests/mounted_place.py` hold both, with an invented fen.

Everything went into Atum World. The list of Ocean Park itself lies in its own package.

## Whoever gets up does so from where they lie · 2 January 2027

Found and mended by *Novino*'s review. Somebody who had been knocked down stood bolt upright beside that place for one picture, up to 1.7 m away, lay there again and then got up.

- `reacting/body.gd`: `rise()` forgets the pose of the picture before. The ragdoll took the whole body to it.
- `tests/anka_reacting.gd` lets 16 people fall and steps them before their ragdoll, as a game does. On the old code all 16 leap, up to 1.69 m. The older cases step them in an order in which it cannot be seen.

Everything went into Atum World. *Novino* deletes its `game/place/body.gd` with the next pin.

## Linux export template discovery and export summary in place tests · 2 January 2027

`tests/place.py` hardcoded macOS's `~/Library/Application Support/Godot/export_templates/4.7.2.stable` path, so on Linux it always skipped the real Web export even when Godot's templates were installed, and its final line did not say which exports ran or were left out.

- Added `godot_template_version()`, `template_search_dirs()` and `find_templates_dir()` in `tests/place.py` to locate Godot's export templates under `$XDG_DATA_HOME/godot/export_templates/<version>` and `~/.local/share/godot/export_templates/<version>` on Linux (keeping `~/Library/Application Support/Godot/export_templates/<version>` on macOS).
- Added a template-discovery and summary-format check (`test_export_template_discovery`) covering `XDG_DATA_HOME`, `~/.local/share`, fallback when `XDG_DATA_HOME` has no templates, and macOS.
- Updated the last line of `tests/place.py` to plainly list and count both tried and left-out exports: on this Linux host it moved from skipping both exports (`0` tried, `2` left out) to `PASS place packages end to end (exports tried: 1 [Web]; left out: 1 [Mac: not macOS])`.

Everything went into Atum World.

## Counting every layer of texture arrays in web VRAM estimates · 2 January 2027

`tools/play/web/lighten.mjs` `textureInfo()` read only the first 16-byte image header of a `GSTL` (`.ctexarray`) texture array, so `inspectPack()` and `fitPackBudget({ vramBudget })` undercounted multi-layer arrays as a single layer.

- Updated `textureInfo()` in `tools/play/web/lighten.mjs` to walk every sequential image in `GSTL` buffers (raw mip chains and length-prefixed PNG/WebP layers), falling back to the `GSTL` header's `layer_count` when given a 52-byte header slice, and to return `layers` alongside total `vram`.
- Added multi-layer `GSTL` checks (raw with and without header `layer_count`, lossless, 52-byte header slice, `inspectPack().totalVram`, and `fitPackBudget({ vramBudget })`) in `tests/web_packs.mjs`: failed on the old code (`vram=87408, expected=349632`) and passes after (`53` checks).

Everything went into Atum World.

## Requiring a real physical fall in the fight ragdoll check · 2 January 2027

`tests/anka_fights.gd` initialised `ragdoll_ok := true` and only checked bounds when `f_run.body and f_run.state == Host.Fighter.DOWN`, so it passed even when `f_run.body` was missing or no ragdoll simulation or hip drop ever occurred.

- Recorded the standing hip height before the heavy knockdown blow and required `f_run.body != null`, `Host.Fighter.DOWN`, active ragdoll physics (`ragdoll.is_running()`), `Host.Body.LIES`, a real physical hip drop (`min_hips_y < start_hips_y - 0.35` and `< 0.55`), and wall/floor bounds throughout the fall.
- Added `--fault no_ragdoll_fall`: the previous test falsely passed (`70` checks, `0` failures) while the updated test fails with `3` failures (`exit 1`) and passes normally (`72` checks, `0` failures, `0` skips).

Everything went into Atum World.

## Turning off the display density floor on every path · 2 January 2027

`addons/anka_world/display/ladder.gd` kept `1 / density` active even with `density_floor = false`, because `Panel.share()` and `Panel.plan_budget()` always clamped to `1 / density` and `effective_viewport_scale()` only post-clamped upward with `maxf(s, least_scale)`.

- Added optional `min_scale := -1.0` to `Panel.share()` and `Panel.plan_budget()` in `addons/anka_world/display/panel.gd` (defaults to `1 / density` when negative, keeping existing callers unchanged).
- Routed `ladder.gd` through `_floor_scale()` (`least_scale` when `density_floor` is false) in both `effective_viewport_scale()` and `apply_viewport()`, so `bind_viewport()`, `apply()`, `refine()`, deferred `_process()`, `current_state()` and `status_text()` all drop below `1 / density` (switching to bilinear below `0.5`).
- New regression checks in `tests/anka_phone_display.gd` (10 assertions failed on the old code) and `tests/anka_display.gd` pass (`59` and `22` checks).

Everything went into Atum World.

## Reins at half the cost · 2 January 2027

Live reins asked each bone for its pose many times a step, worked with a dictionary for every point, and were worked out behind the camera too.

- `horse.gd` has `rein_points(driving)`: the bits, terrets, neck, back and the model's own rein from one flat table, each bone read once. `reins.gd` keeps the same solver, with typed data, and draws all straps as one strip. It is 544 lines, 57 fewer than before.
- Out of the camera's view, or farther off than `cull_distance` (50 m), nothing is worked out. `cull_offscreen = false` where a mirror or a second camera looks on.
- One step on an Apple M2 under load, in turns with the old code: riding 232-310 to 151-170 µs, cart 561-815 to 374-440, ox 515-640 to 224-305, a pair 1349-1641 to 715-784.
- The straps lie where they lay: 0.0 mm between old and new over 600 lines of four rigs in walk, trot and turns.
- A faster solver was built and **not** taken: a pair in 514-694 µs, riding in 43, but 1300 more lines, one function of 510 with the same step written out up to six times, and straps up to 4 mm off. It is in the history (`f3ecc321`) for a road where reins are what a frame waits for.
- New in `tests/anka_horses.gd`: nothing drawn behind the camera or far off and back when looked at again, and an animal of somebody else's that only says where its bits are.

Everything went into Atum World.

## Six faults that Mirasa found · 2 January 2027

*Mirasa* moved to the fourth round and looked at it in Chrome and on a Mac. It brought a repair for each fault, and a test that fails without it.

- `camera/cutaway.gd`: a screen or a lit sign keeps the picture that it glows with when a room is cut open. It turned white. A touch that the phone takes away chooses no room.
- `display/ladder.gd`: where fewer pixels bring no speed, they are not taken away. A phone held up by the number of draws lost its sharpness for nothing. `refine()` gives back all that the ladder had learnt while walking.
- `tools/play/check.py`: a row with a command of its own fails when Godot prints a script error. It was kept as passed.
- `tools/play/web/renderer.js`: `mend: false` counts texture units without the repairs to the picture, and the fullest program is named.

Everything went into Atum World. Not seen on a real phone.

## The name of a game while it starts · 2 January 2027

Seen in *Veil*, which shows its name this way since today: without Godot's picture the window stays empty and dark until the first frame, 14 s on a Mac mini.

- `tools/play/start_picture.gd` draws the name of a game on a plain ground without a screen, in the title face with its Vietnamese letters, and names it in `project.godot`. It keeps a picture of the game's own and every other line of the file.
- `package_mac.py` notes when a game has no picture there. Both starters say how to make one.
- `tests/starter.py` draws one and looks at it. Nobody has watched it on a phone, where a page of its own stands before the game.
## Road story parts documentation, `engine.py` leaf trimming and `interior/rooms.gd` loader polish · 2 January 2027

Completed cross-system documentation, export trimming and visual-review repairs across the six road-story modules.

- `addons/anka_world/interior/rooms.gd`: added `folder`/`file`/`glb` spec aliases, `pictures_dir` lookup, `[color, roughness, metallic]` array finish shorthand, and +2.5 cm stair-tread overlap after inspecting the motion strip and Golden Gate Hotel comparison renders.
- `tools/play/engine.py`: excludes unused opt-in leaf scripts (`interior/rooms.gd`, `streets/wayside.gd`, `onward/corridor.gd`) even when their module folder is pulled in by an unrelated shader or sibling, so a plain story game loads and packs none of the six road-story additions.
- Updated `PLAYBOOK.md`, `GAME_PLAYBOOK.md` and added `docs/plans/road-story-parts.md` (file-by-file Wanderlust migration map).

Everything went into Atum World.

## Numbered save migrations and read-only legacy import (`interface/keep.gd`, `story/saves.gd`) · 2 January 2027

Extracted Wanderlust's legacy save migration pattern (`game/older.gd`) into `addons/anka_world/interface/keep.gd`, `addons/anka_world/story/saves.gd` and `addons/anka_world/story/story_game.gd` so older save formats are upgraded in numbered steps on read without ever modifying the old save file on disk.

- `addons/anka_world/interface/keep.gd`: added numbered migration steps (`add_step(to_version, fn)`, `migrate(from_version, data)`, `last_migration`) executed in ascending order on deep-copied payloads during `read()` and `all()` (leaving original bytes untouched, refusing failing steps cleanly with `Keep.SHUT` and barring overwrite), plus strictly read-only `Keep.import_legacy(sources)` for pre-`Keep` saves (zero sidecars or mutations on legacy files).
- `addons/anka_world/story/saves.gd` & `story/story_game.gd`: added `register_step()`, `register_legacy()`, `import_legacy()`, built-in step `2`, and the `register_save_steps()` / `register_save_step()` hooks on `StoryGame`.
- `tests/anka_save_migrations.gd` (wired into `tests/run.sh`): 27 checks across a Mountain Inn (v1 -> v2 -> v3 -> v4 from 3 versions ago with byte-for-byte SHA-256 preservation, failing step refusal, physically corrupt file rejection, newer v5 refusal) and a Ferry Quay (read-only raw `store_var` v0 legacy import + `StoryGame.register_save_steps()`), seen failing on a hand-injected migration-step fault.

Everything went into Atum World.

## Seamless road-to-road and road-to-town corridor handoff (`onward/corridor.gd`) · 2 January 2027

Extracted Wanderlust's corridor graph and scene-crossing coordinator (`game/story/through.gd` and handoff sections of `game/story.gd`) into `addons/anka_world/onward/corridor.gd` so connected roads and towns pre-stage ahead of time and hand over the car without a black frame.

- `addons/anka_world/onward/corridor.gd`: reads `connections.json` and optional `registration.json` (`ends`, `marks`, `detailed_marks`, `requires`/`unless`, `depart`); pre-stages upcoming scenes synchronously or incrementally (`stage_scene` + `poll_stage`) while the current scene stays rendered; cancels and releases unused staged scenes if the driver turns back; swaps atomically via `commit_scene` preserving capped speed, pose and autopilot (`handoff_pose`, `apply_ride_handoff`) and retires the old scene only after the new one is live; cools down safely on failed/unavailable targets without blanking.
- `tests/anka_corridor.gd` (wired into `tests/run.sh`): 24 checks across a mountain valley road <-> tunnel town (left-hand, JSON files, async pre-staging, turn-back cancellation, zero-black-frame atomic swap) and a ferry quay <-> coastal road (right-hand, failed-target cooldown, lane-snapped handoff, bidirectional return); seen failing on a hand-injected turn-back cancellation fault.

Everything went into Atum World.

## Roadside stop register, aprons, bays and ways in/out (`streets/wayside.gd`) · 2 January 2027

Added a shared data-driven register of roadside stops (fuel, chargers, viewpoints, cafes, restrooms, lodging) with apron/bay construction and entry/exit/walkway planning, replacing the reusable parts of Wanderlust's `game/journey.gd` stop selection, `through.gd` apron posts and `game/story/wayside.gd` while keeping prices and energy rules in the game.

- `addons/anka_world/streets/wayside.gd`: reads stop arrays and `registration.json`-style `{services, aprons}` files (`open`, `open_data`, `add_stops`, `add_aprons`); queries `nearest()` and multi-stretch `ahead()` with caller-supplied `safe_range_m`, `prefer_service` and `filter` callables; plans `plan_stop()` entry/bay/exit poses and pedestrian `walk_target` (falling back from blocked authored bays to derived kerb turnouts); builds `build_apron()` paving, stall paint and solid fixture posts (or `synthesize_apron()` where no apron exists); shifts everything cleanly on `carry_over(by)`.
- `tests/anka_wayside.gd` (wired into `tests/run.sh`): 23 checks across a left-hand mountain pass and a right-hand ferry quay highway covering file loading, caller budget filters, `safe_range_m` selection, multi-stretch look-ahead, authored aprons with solid posts, blocked-bay fallback, synthesized aprons, live `Driver` pull-in/rejoin and floating-origin `carry_over`; seen failing on a hand-injected blocked-bay fallback fault.

Everything went into Atum World.

## Pulling out, stopping by the way, nudged cruise and `stop_at` story steps · 2 January 2027

Extended `streets/parking.gd`, `streets/driver.gd`, `streets/ride.gd` and `story/mechanics/drive.gd` so road stories share progressive roadside pull-ins, blocked-bay rerouting, continuous-traffic gap recovery, player-nudged cruise and data-driven `stop_at` / `pulled_over` story hooks, replacing Wanderlust's `game/story/approach.gd`, cruise helpers in `story.gd`, and pull-out orchestration in `pilot.gd`.

- `addons/anka_world/streets/parking.gd`: added `turnout_progressive()` (tight-to-wide radii capped by `max_bay_distance`) and `approach_before()` (interior-lane approach lookup rejecting opposite-lane U-turns outside `own_rect`).
- `addons/anka_world/streets/driver.gd` & `ride.gd`: added SI player-nudged cruise (`nudge_cruise`, `set_cruise`, `clear_cruise`, `pedal_for`, `cruise_hold`, `cruise_changed` signal; braking or handbrake cancels immediately), continuous-velocity mid-pull-off/rejoin player takeover (`pull_in_aborted("player")`), blocked-bay mid-approach fallback to an alternate bay ahead, courtesy nose-out merge intent after `gap_courtesy_after` and safe return to `"parked"` with `pull_in_aborted("no_gap")` after `gap_wait_max`, plus `is_pulled_over()`.
- `addons/anka_world/story/mechanics/drive.gd` & `tools/story/check.py`: added `kind: "stop_at"` mission step, `pulled_over` and `cruising` conditions, `pull_over` (`KEY_G`, `arrive` icon) and `cruise_up`/`cruise_down` (`KEY_EQUAL`/`KEY_MINUS`, `more`/`less` icons) bindings with EN/VI labels, zero clashes across all five mechanics.
- `tests/anka_pullout.gd` (wired into `tests/run.sh`): 35 checks across a left-hand mountain pass and a right-hand ferry quay covering blocked bays, continuous no-gap traffic, mid-manoeuvre player takeover, nudged cruise and `StoryGame` `stop_at`/`pulled_over`; seen failing on a hand-injected `gap_wait_max` fault.

Everything went into Atum World.

## Sound that knows inside from outside and venue beds from data · 2 January 2027

Extended the shared acoustics and place-sound modules (`audio/acoustics.gd`, `audio/place_sound.gd`) so rooms muffle outdoor and cross-boundary sounds by their openings and venue beds/points/lines load from data, replacing Wanderlust's `game/story/heard.gd` and room-muffling parts of `ears.gd` without adding a second acoustics system.

- `addons/anka_world/audio/acoustics.gd`: added room-zone registration (`add_rooms`, `add_building`, `remove_rooms`, `clear_rooms`, `room_at`, `room_step`, `outdoor_loss_db`, `room_loss_between`), smooth opening-driven muffling onto `Outdoors` (`muffle_outdoors_bus`) and tracked `AudioStreamPlayer3D` voices (`track(..., inside := false)`), and floating-origin `carry_over(by)` for room polygons and storeys. Zero cost when no rooms are registered.
- `addons/anka_world/audio/place_sound.gd`: added `setup_venue()` for data-driven venue `"heard"` beds, points, line segments, multi-bank lookup with deferred bank retry (`pending_bank_count`), and automatic room-boundary muffling from `voices.acoustics`.
- `addons/anka_world/story/story_game.gd`: registers loaded building rooms on `voices.acoustics` and attaches building `"heard"` entries lazily when `place.json` declares buildings and a sound bank is present.
- `tests/anka_room_sound.gd` (wired into `tests/run.sh`): 29 checks across two unlike settings (a two-storey mountain inn and a rotated ferry quay terminal), verifying closed/open/partial opening muffling, cross-boundary indoor/outdoor voices, storey isolation, deferred bank loading, line emitters, floating-origin carry-over, and zero-overhead idle acoustics; seen failing on a hand-injected `acoustics.gd` room-loss fault.

Everything went into Atum World.

## Buildings with rooms, stairs, doors and baked light from data · 2 January 2027

Extracted Wanderlust's venue shell and building loader pattern (`shell.gd`, `sm_dewey.gd`, `sm_bubueys.gd`, `sf_golden_gate.gd`) into a shared data-driven loader with zero place names or per-building scripts.

- `addons/anka_world/interior/rooms.gd`: loads a building from JSON, a Dictionary, or a `.tscn` shell (`Floors`/`Solids`/`Anchors`), standing `Furnished` parts (with finish overrides, pictures, scan grain and `strip_finishes`), GLB/`.glb.bin`/`.glb.gz.bin` parts with plain finishes or baked `light*.png`/`tint*.png` maps, multi-storey floors with `storey: [low, high]` bounds, stepped walkable `stairs` flights, solid walls, named `anchors`, manual and automatic proximity `doors` (hinged leaves, doorway clearance guard, `scene_running` refusal), `rooms` polygons, `reach` proximity streaming, and eye-from-outside dimming and storey visibility culling.
- `addons/anka_world/story/story_game.gd` & `tools/play/engine.py`: `place.json` `"buildings"` mounts `rooms.gd` lazily (zero overhead and excluded by `engine.py` when unused), registers building anchors into `places`, offers localized EN/VI door spots (`spot.open_door`, `spot.close_door`, `hud.door_locked`) suppressed during scenes, syncs sun lighting, and persists door state in saves.
- `tests/anka_rooms.gd` (wired into `tests/run.sh`): 53 checks across two unlike invented buildings (a two-storey mountain inn and a rotated ferry quay terminal), standalone and inside `StoryGame`, seen failing on a hand-injected `scene_running` door-guard fault.
## Mounted place host (`place/mounted.gd`) · 2 January 2027

A game that mounts a place package under `res://places/<id>/` can now stand it through one shared engine call (`Mounted.stand(id, options)` and `Mounted.step(dt, eye)`), with zero place names, coordinates or tuning in `addons/anka_world/`.

- Added `addons/anka_world/place/mounted.gd` (Systems layer) and [docs/plans/mounted-place.md](docs/plans/mounted-place.md) inventory: reads `place.package.json` and `data/place.json` (with RFC 7396 game overlays), configures `LightRig`/`Clock`/`Wet` (including `data/look.json` grading, depth air fog and moonlight), and stands `town`, `finish` (with opt-in rich rendering, live `data/finish.json` `over`, seasonal `shows`, `beside.bin`, `lawns.bin`, `sward.bin` and an invented-signs switch), `ground` and `plants`. Supports per-part disable/configure/replace, side-by-side multi-place mounting, `progress()`, `ground()`, `hulls()`, `places()` and leak-free `teardown()`.
- Extended `addons/anka_world/finish/finish.gd` with opt-in `rich`, `beside_path`, `lawns_path`, `sward_path`, `place_root`, `apply_over()`, `apply_show()` and `set_trading()` (all off by default).
- Added `addons/anka_world/shore/beach.gdshader` (trodden level beach sand with lawn-edge blend and sward) and `addons/anka_world/roadside/pits.gd` (stone-bordered street-tree pits on paving), and wired `lagoon/` (`reflections`, `detailed_shore`), `environment/mirror.gd`, `environment/skyline.gd`, `environment/canyon.gd`, `shore/sand_relief.gd`, `planting/lawn.gd` + `tufts.gd`, zebra crossings and parking concrete floors into `place/mounted.gd`.
- Extended `roadside/ware.gdshader` (opt-in `worn` weathering and `joints` plaster lines, 0 extra samplers), `roadside/kit.gd` (`kerb_high`), `roadside/trade.gd` (`board`, `rail`, `flowers`, `boxes`, `tyres`), `streets/furniture.gd` (`open_set` for `set.json` + `furniture.json` + `lamps.json`, courts, roofs, rails, mesh fences, halos, pool culling, dark-stop exposure), added `streets/fences.gd` and `finish/shopfronts.gd` (trade-matched shop pavement dressing with invented-signs switch), and wired all of them into `place/mounted.gd`.
- Added `addons/anka_world/lighting/porch.gd` (architectural canopy, round-roof, window, facing and basin night lights) and `addons/anka_world/architecture/landmarks.gd` (data-driven procedural landmarks with solids in `footing` and colonnade floors/bay lamps), and wired landmarks, porches and `landscape/far_country.gd` into `place/mounted.gd`.
- Added `addons/anka_world/place/corridor.gd` (generic parcelled street-corridor streamer and coastal bay/sea loader) and `onward/road.gd` road-place standing in `place/mounted.gd`, so California street-corridor and coastal-road packages stand by the same call with zero place names in the engine.
- Wired `starter/place/game/main.gd` and `addons/anka_world/story/story_game.gd` to stand a mounted place package via `place/mounted.gd` whenever `data/place.json` names `"place": "ID"` (games without `"place"` keep their exact previous path), added invented-place test `tests/mounted_place.py` / `tests/anka_mounted_place.gd` to `tests/run.sh`, and documented it in `PLAYBOOK.md`, `GAME_PLAYBOOK.md` and `addons/anka_world/place/README.md`.
- Repaired dry-asphalt lamp-reflection glare on `cheap`/`middle` quality in `place/mounted.gd` (`skyline.streets` and `street_lamps` now gate on surface wetness), freed unparented `sun`/`moon`/`lut` children in `lighting/light_rig.gd` on predelete so swapping rigs leaks zero RIDs/ObjectDB instances, and skipped redundant initial `fill()` in `starter/place` during `--capture`.

Everything went into Atum World.

At the merge: a story game loads `place/mounted.gd` only when its `place.json` names a place. Loaded ahead it would have brought 548 engine files into the browser pack of every small game instead of 208. `tests/mounted_place.py` counts them.

## Every button of a mechanic has its own picture, and crouch is on Z · 2 January 2027

Found by looking at the pictures of the mechanics that a story switches on with data. Strike was a play sign, dodge, jump and view shared one arrow, guard, brake and hide shared a padlock, and drop pointed up.

- `interface/look.gd` has 17 new pictures: fist, blow, shield, step aside, open hand, blade taken away, jump, crouch, down, ladder, hook, handbrake, eye, eye crossed out, shirt, door, horse. The five mechanics use them, and a button that changes its word changes its picture.
- Crouch moves from Ctrl to Z. A browser keeps Ctrl for itself: who crouches and walks on with W shuts the page.
- One gets off a scooter and out of a car. The French tide log of *Salt Watch* writes 1,4 m.
- `tests/anka_story_mechanics.gd` holds them to it: no picture twice among the buttons, no key that a browser takes. Seen failing with a picture used twice. Nobody has pressed these buttons on a phone.

Everything went into Atum World.
## Packing mounted place pictures and package import rules · 2 January 2027

Place packages may hold no `.import` files, so freshly mounted pictures under `res://places/<id>/` were imported by Godot as uncompressed lossless textures without mipmaps (taking 3× texture memory: 733 to 869 MB against *Wanderlust*'s 249 to 294 MB), and `tools/play/pack.gd` left `res://places/` untouched.

- `place.package.json` & `tools/play/place.py`: added optional `"pictures"` data (`default` and ordered `rules` with `match` POSIX globs including `**`, required `"why"`, and `mode`: `"vram"`|`lossless`, `mipmaps`, `high_quality`, `normal_map`: `"auto"`|`enabled`|`disabled`). `place.py take` validates `"pictures"` (refusing rules without `"why"`, unknown options or unsafe globs) and writes the matching local `.import` sidecars immediately before Godot `--import`.
- `tools/play/pack.gd` & `tools/play/packed.py`: `pack.gd` now walks every mounted place under `res://places/`, packs mounted `*.leaf.bin` foliage sheets into `res://data/pictures/`, updates any missing or mismatched `.import` sidecars per `place.package.json` `"pictures"` (defaulting to VRAM compression with mipmaps when omitted), and runs Godot `--import` when `.import` sidecars were updated or have not yet built their `.ctex`. `packed.py` checks mounted place `.import` sidecars and foliage sheets alongside `data/pictures/packed.json`.
- Verification:
  - Invented places `slate_cove` (with normal map, high-quality terrain, lossless no-mipmap lightmap, and `.leaf.bin`) and `pebble_pier` (no `"pictures"` key) in `tests/place.py` and `tests/packed.py` — seen failing on the old code, passing after with `>= 4×` (S3TC) and `>= 2.25×` (BPTC with mipmaps) byte reduction and exact lossless/no-mipmap preservation.
  - California mounted test game (`bixby_overlook_day`, `point_sur_road_day`, `sm_23rd_st_day`, Godot 4.7.2 Compatibility llvmpipe): texture memory dropped from **733.3 / 868.9 / 357.1 MB** before `pack.gd` to **224.7 / 269.5 / 115.9 MB** after (3.08×–3.26× smaller, matching or below *Wanderlust*'s 248.7 / 293.5 / 117.8 MB), and `bixby_overlook_day` diff vs *Wanderlust* improved from `2.21` to `1.24 / 255`.
  - All four California packages (with `california-big-sur` `scans` split into `scans_terrain` + `scans_surfaces` so every pack is `< 72 MB`) were pushed as eight branches to the PRIVATE repository `anka-ventures-labs/atum-world-assets` and proven by fresh clone + mount + `place.py check` from those clones alone. See [docs/plans/california-package.md](docs/plans/california-package.md).
- Not proven: real GPU VRAM/timing on Apple Silicon or WebGL 2, indoor venue renders of Dewey/Bubuey's/Golden Gate with lossless lightmap rules, and the 14 unreachable Big Sur stretches.

Everything generic (`place.py`, `pack.gd`, `packed.py`, README and invented-place tests) went into Atum World; California's package manifests and packs live in PRIVATE `anka-ventures-labs/atum-world-assets`.

## No picture of Godot's while a game starts · 2 January 2027

Asked for by the owner for all games. What Godot's licence asks for, its text, stays in `NOTICES.txt`.

- Both starters and *Salt Watch* set `boot_splash/show_image=false` and a dark ground. A game with a picture of its own sets `boot_splash/image`.
- `tools/play/package_mac.py` refuses to build or check a game that would start with Godot's picture, and notes when a game has no icon of its own. `tests/place.py` holds it to that.
- Looked at on an M2: the window of a small project while it starts, with Godot's picture before and plain dark after. Not looked at in a browser.

Everything went into Atum World.

## A finish whose lines to walk along lie beside it · 2 January 2027

Found by mounting Ocean Park in a game fresh from the starter. The package keeps its own `paths.json` beside the finish, and `finish.life()` ended in a script error.

- `finish/finish.gd`: `life()` takes `paths.json` of the finish, or the one beside it. Without either the streets come alive with nobody on foot, and a warning says so.
- The error about missing plants names the folder that the place asks for. It named the finish of the pack, also where a place brings `plants.folder`.
- `tests/anka_finish.gd` fails on the old code, and passes on an M2.

Everything went into Atum World.

## Under the lintel · 2 January 2027

Somebody walked into Wanderlust's café, and the camera behind them went through the wall over the door: only what stops a walker stopped the eye, and a door is open to a walker.

- `ground.overheads` [holds what hangs above a head](addons/anka_world/walking/README.md#costs-and-limits), in the form of `blocks`. It stops the eye and nobody who walks. Checked in `tests/anka_craft.gd`, on a door that somebody goes through with the camera behind them.

Stays in Wanderlust: where its doors are.
## Fourth round review · 2 January 2027

- Place updates verify a changed engine requirement again. A stale mount in the lock cannot redirect an update or removal into game data.
- Another fight on the same host accepts input. A rejected figure stays with its owner, borrowed animation settings and libraries come back, and hit stop restores the game's clock. Lessons recognise the documented forms and drills and count the player's actions.
- Deferred scale changes reach the bound viewport. Removing an open cutaway restores the camera, shared materials and rendering scale.
- Resumed checks verify the command script, row, log and output hashes. A command using `{project}` still gets an isolated copy when the Godot rows are already cached.
- The shared fighting and landscape notes keep game names outside the addon. Source commits remain in the credits.

Regression cases failed before the repairs in `tests/place.py`, `tests/anka_fights.gd`, `tests/anka_phone_display.gd`, `tests/anka_cutaway.gd` and `tests/play_tools.py`.

## Story mechanics switched on by data, and six gaps from Salt Watch · 2 January 2027

Closed the gap where a story game still had to wire each shared mechanic by hand: `addons/anka_world/story/` now loads thin mechanic adapters lazily from `manifest.json` / `place.json` `"mechanics"` rows, bringing their keys, gamepad, touch buttons, camera modes, spots, mission steps, conditions, words, saves and `tools/play/engine.py` export lists with them. A game that names no mechanics loads zero extra adapter files.

- **Mechanics host and five adapters (`addons/anka_world/story/mechanics/{mechanic,climb,drive,horse,fight,stealth}.gd`, `story_game.gd`, `screens.gd`, `saves.gd`, `cast.gd`):**
  - Single-owner player handover (`claim_player()` / `release_player()`), with guaranteed recovery (`let_go`) on scenes, resets, loads, leaving, falling or a freed mount/vehicle. Custom game mechanics can register in the same contract (`register_mechanic()`).
  - **`climb`** (`walking/climb.gd`, `rope.gd`): ladders, ledges, pipes, fixed/grapple ropes; `climb`/`rope` steps; `climbing`/`climbed`/`on_rope` conditions; saves refused mid-climb. *Salt Watch*'s `starter/examples/salt_watch/game/main.gd` dropped all hand-wired climbing and shrank from **285 to 146 lines** (only 16 lines of game overrides — palette and brass lantern — outside `capture()`).
  - **`drive`** (`streets/ride.gd`, `vehicles/{car,drive,contact,scooter}.gd`, `people/astride.gd`): cars and scooters with helmet + foot-on-road IK, optional built `streets/town.gd`, `drive`/`park` steps, `driving`/`in_vehicle`/`on_scooter`/`vehicle_at` conditions, `summon_vehicle` result, saves refused while driving.
  - **`horse`** (`horses/{mount,rider,reins}.gd`): rideable horses/mules/oxen, `ride_horse`/`horse` steps, `riding_horse`/`on_horse`/`horse_at` conditions, `summon_horse` result, saves refused while mounted.
  - **`fight`** (`fighting/{host,lesson}.gd`): close-quarters fights and sparring lessons (`fight`/`fight_lesson` steps) with `win`/`lose` outcome branching, `fight_won`/`fight_lost`/`lesson_done` conditions, non-lethal default (`"lethal": true` required to kill), saves refused mid-fight; guarded `fighting/host.gd` `_release_fighter()` for tree exit and `story/cast.gd` against overwriting borrowed fighter transforms.
  - **`stealth`** (`stealth/{pursuit,hunt,guard,senses}.gd`): patrolling guards, wall cover, crouch, hiding spots, outfits/disguises, `crouched`/`hidden`/`spotted`/`wanted`/`disguised`/`outfit`/`alert`/`in_zone` conditions, `outfit`/`clear_heat`/`alert_guards` results, and retryable `stealth`/`sneak` steps that reset guards/player on catch without reloading.
  - All five mechanics verified loaded together with zero key/gamepad clashes and zero touch slot faults (`Touch.faults_in`); 57 new short player-facing strings (English and Vietnamese) live in each adapter's `words()` and merge cleanly beneath a game's language tables (leaving `interface/words.gd` untouched).
- **Six gaps from *Salt Watch* (each verified failing on old code first):**
  - `camera/sight.gd`, `walking/ground.gd`, `interior/furnished.gd`: floors without explicit `ceiling` apply the 2.35 m default ceiling only indoors (`floor.indoor` or `ground.indoor`, set automatically by `Furnished`).
  - `story/screens.gd`, `story_game.gd`: any key/touch action may dynamically hide its button via `action_available(action)` or `"when"` callable; `screens.gd` merges `DEFAULT_WORDS` underneath language tables so minimal games never show raw keys like `key.journal.short`.
  - `story_game.gd`, `people/controller.gd`: wired `view.close()` into `visible_only_as_shadow` so the player body never blocks the lens when the camera pulls right behind the head.
  - `interface/lesson_card.gd`: replaced hardcoded dark teal badge ink with `Look.legible(Color(Look.plate, 1.0), Look.fresh)`.
  - `story_game.gd`, `tools/story/check.py`: mission steps may set `"action"` for their goal mark button and `"way"`/`"via"` waypoints; active climbing/fighting suppresses stale start marks.
  - `interface/leaf.gd`: stacks a paper's stamp above its heading on narrow upright phones when placing them side by side would wrap the heading into a skinny column (verified on *Salt Watch*'s French upright tide log).
- **Checker & export (`tools/story/check.py`, `tools/play/engine.py`):** validates mechanic names, enabled mechanics, holds, vehicles, horses, fights, stealth zones, step kinds, conditions, `action` and `way`/`via` (`tests/story_check.py`: 90 fault cases); `engine.py` reads `manifest.json` / `place.json` `"mechanics"` so exports keep only declared adapters and exclude unused ones (`tests/play_tools.py`).
- **Verification & cost:**
  - New `tests/anka_story_mechanics.gd` (108 checks, wired into `tests/run.sh`): exercises all 5 mechanics data-only across two unlike invented settings (quarry/ridge yard and harbour depot) with `Walker` (keys, gamepad, touch, save/load before & after, save refused mid-action, scene mid-action, reset mid-action, lose/retry branches) plus all 5 loaded simultaneously with English/Vietnamese word defaults and game overrides.
  - 10 additional hand-injected faults (checker, export exclusion, touch overflow, runtime unknown mechanic) plus all 6 gap tests seen failing before fixes.
  - Alternating-turn `step_world` cost on mechanic-free `starter/story` (4 turns × 400 steps, headless Linux under shared load ~25): `4,073.9–10,664.7 µs/step` before (`218b8c7f`) vs `3,418.8–5,422.6 µs/step` after — overlapping ranges (shared-machine noise, zero measurable overhead). `compare_views.py` on `starter/story`: `02_settings_words` `0.00/255` and `05_credits` `0.00/255`; `01_title` `3.82/255` (`5.68%` pixels) solely because the outdoor courtyard title camera is no longer pushed in by `sight.gd`'s old phantom 2.35 m ceiling.
  - 16 curated desktop (`1280×720`), lying phone (`1688×780`), upright phone (`780×1688`) and *Salt Watch* JPGs (`839.3 KiB < 2.5 MB`) published on orphan branch `pictures/mechanics-by-data` (`31601ae`, never merged). Visual review caught and fixed stale climb/fight goal marks, missing desktop active-mechanic key hints, unmerged `DEFAULT_WORDS` short labels on minimal stories, and dead `use` touch buttons while climbing/driving/riding.
  - Not proven: real phone/gamepad hardware in hand, real GPU frame timing (all pictures drawn on software Vulkan `llvmpipe`), live street traffic driving in a full built `streets/town.gd` from data, human playtest feel for fights/stealth/horses, and switching existing studio games onto the adapters.

Everything went into Atum World.

## Going back to an engine without the game playbook · 2 January 2027

`tools/play/engine.py` takes `GAME_PLAYBOOK.md` along since this round, and refused every commit from before it. A game can pin those again. `tests/play_tools.py` failed on it.

Everything went into Atum World.
## California place packages, partial mounts, `store_strip` and multi-place helpers · 2 January 2027

Extracted California from *Wanderlust* (`main`, `a29653e2`) into four standalone read-only place packages (`california-big-sur`, `california-santa-monica`, `california-san-francisco`, `california-coast-approaches`) following the Ocean Park pattern, documented the full folder-by-folder cut, Malibu verdict, mechanics backlog and migration steps in [docs/plans/california-package.md](docs/plans/california-package.md), and repaired the engine gaps exposed when mounting them side by side. Zero place names or game data were added to `addons/` or `tools/`.

- `tools/play/store.py` & `tools/play/place.py`:
  - Added `store.Missing(Trouble)` so absent/unreachable archives are distinguished from corrupt or tampered ones.
  - Added optional manifest fields `store_strip` (strips a legacy archive prefix such as `"game/"` after full SHA-256/`contents` verification so unreachable carried-over packs mount with unchanged hashes, and re-prepends it during hard-link reuse) and `optional_packs` (skips absent optional packs with a warning, records them in `places.lock.json` `missing_packs`, still fails hard on corrupt optional packs, and mounts incrementally when the store arrives).
  - Added repeatable `--pack NAME` to `place.py take` for selective pack mounting (`selected_packs`), reported and verified cleanly by `place.py list` and `place.py check`.
- `addons/anka_world/place.gd`: added `Place.mounted() -> PackedStringArray`, `Place.ref(id, value) -> String`, and `Place.find(ids, rel) -> String` for multi-package discovery and package-relative asset references.
- `addons/anka_world/onward/road.gd` & `onward/stretch.gd`: fixed `Road.open()` to retain all mounted stretches (local or in `manifest.json`) instead of truncating at the first missing stretch, setting multi-end `row.open` flags on missing backward/forward neighbours; fixed `stretch.gd` `Reader._got_tex` from `ImageTexture` to `Texture2D` (which otherwise crashed/looped on Godot-imported `CompressedTexture2D` `ground.webp` during incremental streaming).
- Verification:
  - Added failing-first invented-data tests (`salt_bay`, `chalk_ridge`, `amber_coast`) to `tests/place.py`, covering `store_strip`, `optional_packs` (absent, corrupt, incremental arrival), `--pack`, `Place.mounted/ref/find`, and `onward/road.gd` full & partial seam crossing inside mounted packages. All required checks pass (`tests/place.py`, `tests/circles.py`, `tests/store.py`, `tools/play/lint.py --include-addons .`, `tests/anka_scripts.gd`).
  - Proved all four California packages in an independent test game outside both repositories (`place.py check`, Godot `--import`, `package_mac.py --check macOS/Web --notices`, Big Sur seam crossing `bixby -> little_sur -> point_sur` with `0.022 m` / `0.009 m` ground continuity, Santa Monica street walk, and 3-turn alternating day/night comparison against *Wanderlust* with 12 side-by-side JPGs, `865.6 KiB`, on unmerged orphan branch `pictures/california-place` `cfb8100e`).
  - Not proven: the 14 unreachable Big Sur stretch archives carried over by hash, real GPU frame timing (measured on software llvmpipe on a shared 7.6 GB host), live *Wanderlust* migration, and `tests/road.py` (`shapely` unavailable on host).

Engine repairs (`place.py`, `store.py`, `place.gd`, `onward/road.gd`, `onward/stretch.gd`), documentation and invented-data tests went into Atum World; California place geometry, textures, recipes and credits live in the four separate place packages (and Wanderlust-specific story/mechanics stay in Wanderlust, with reusable mechanics queued in the plan's backlog).

## The list of single files on a Mac · 2 January 2027

`tools/play/files.py` took the class `Piece` for a file `Piece.py` on a Mac, whose disk does not tell capital letters apart, and refused a correct list. It compares names exactly now. Seen failing on a Mac before, and passing there and in `tests/play_tools.py` after.

## Game playbook verified against the code, and a second story game · 2 January 2027

Rewrote `GAME_PLAYBOOK.md` (after merging pull request 133 to preserve its history) to describe only what exists in Atum World today, and proved it end to end by building a second unlike story game (*Salt Watch* / *Veille du Sel*) outside the repository from the document alone.

- `GAME_PLAYBOOK.md` (282 lines): 14 steps from a one-page idea to export and measurement, a 21-row mechanic switchboard ("I want / Use / Switched on by / Example that runs / Not proven yet") with honest limits from the change log and backlog, a 7-point ownership and give-back guide, and a short "Not here yet" list for unbuilt ideas from PR 133 (Playable Show / `film.gd` / Jump-In links, shared minigames, voice-over runner). Updated one-line links in `README.md`, `PLAYBOOK.md`, `AGENTS.md`, `starter/place/AGENTS.md` and `starter/story/AGENTS.md`.
- `addons/anka_world/story/story_game.gd`: repaired `build_place()` so `place.json` `blocks` preserve `low`, `high`, `rotation` and `kind` (and `floors`/`blocks` apply `rotation.y` to boxes), enabling stacked storeys (`Ground.STOREYS`) in data-driven story places. Regression test `_test_stacked_storey_blocks` in `tests/anka_story_host.gd` was seen failing on the old code (3 failures) and passes after the repair (`22,553` checks).
- `starter/examples/salt_watch/` (69.4 KiB, text and JSON data only) and `tests/example_salt_watch.py` (wired into `tests/run.sh light`): second story game unlike `starter/story/` (north-sea stone pier, EN/FR, maritime slate/brass palette, 3 NPCs with schedule shift, 2 missions, choice with consequence, opening hours `08:00–13:00`, structured tide-ledger paper with table and stamp, 3 scenes with moods/gestures, and real iron-ladder climbing onto a stacked 3.2 m deck via `walking/climb.gd`, 141 lines of game code + 100 lines of `--capture`). Visual captures at desktop (`1280×720`), lying phone (`1688×780`, 2×) and standing phone (`780×1688`, 2×, French) published as 12 JPGs on orphan branch `pictures/second-game` (never merged).
- `tests/game_playbook.py` (wired into `tests/run.sh light`): fails when `GAME_PLAYBOOK.md` names a missing file, folder, link target, tool `--flag` or `name.gd` function; verified against 5 hand-injected faults.
- Checks: `tests/game_playbook.py`, `tests/circles.py`, `tests/story_check.py` (84 faults), `tools/play/lint.py --include-addons .` (732 scripts), `tests/example_salt_watch.py`, `tests/anka_story_host.gd` (22,553 checks, 42 window shapes), and `tests/starter.py` all passed with 0 errors and 0 skips.
- Not proven: real phone/gamepad hardware in hand, real GPU frame timing (all pictures drawn on software Vulkan `llvmpipe`), and browser/Mac binary export of *Salt Watch*.
## Shared screen words and sample story lessons in English and Vietnamese · 2 January 2027

Copy edit of the shared screen strings (`addons/anka_world/interface/words.gd`, mirrored into `starter/story/game/data/words/en.json`, `vi.json` and `tests/anka_screens_words.json`) and the sample story's lessons and touch/HUD labels, with no layout or behaviour changes.

- Tightened buttons, help lines and errors across menus, save slots, settings, cards, journal, touch controls and key rebinding so errors explain how to go on without blame, phrasing stays consistent in second person, and Vietnamese reads naturally for both northern and southern players under one glossary (`stick` / `cần`, `button` / `nút`, `card` / `thẻ`, `journal` / `sổ tay`, `mark` / `điểm đánh dấu`).
- Unified the sample story's keyboard and touch lessons (`lesson.move`, `lesson.use`, `lesson.wait` and `.fingers`) into one voice and aligned `key.journal`, `key.wait`, `key.skip.short` and `hud.cant_save`.
- Visual check of the sample story on upright (`390 × 844` pt @ 2x) and lying (`844 × 390` pt @ 2x) phones in English and Vietnamese caught `"Text and language"` wrapping onto two lines in the landscape settings sidebar (shortened with `"Keys and buttons"` to `"Text & language"` and `"Keys & buttons"`) and `"Bỏ"` reading ambiguously on the Vietnamese skip pill (changed to `"Bỏ qua"`). Twelve curated JPGs (`449.7 KiB`) are on the orphan branch `pictures/shared-words` (never merged).
- Checked with `tests/anka_screens.gd` (144,372 checks), `tests/anka_journal.gd` (430,888 checks), `tests/anka_story_shell.gd`, `tests/anka_story_host.gd` (22,603 checks), `tests/anka_touch.gd` (2,606 checks), `starter/story/tests/story.gd` (77 checks), `tests/story_check.py`, `tools/play/lint.py --include-addons .` and `tests/circles.py`. Updated the two test assertions that quoted changed labels (`tests/anka_screens.gd` and `tests/anka_touch.gd`).

Everything went into Atum World.

## Far vehicles one by one in the picture that paint mirrors · 2 January 2027

Found by *Novino* on its ride (`feat/living-town-7`, 22cdcff): every new picture for paint cost 18 to 24 ms more than the frame before. Godot 4.7 draws all six sides of such a picture in one frame, and a batch of far vehicles had a box as large as the world, so each side drew all of them.

- `vehicles/distant.gd`: `picture` takes the place of `for_paint`. It is the shared `surroundings.gd` itself. Everybody within its sight stands there alone, in a box of its own, and is written only while a picture is due. `model.low` is gone. `fleet.gd` sets it, a game changes nothing.
- The batches for the eye and for mirrors have boxes as large as the street they are in, so a street behind the camera is left out as a whole.
- The far batches moved from layer 1 to `OTHERS`, where the richer ones are already. The camera that looks back in `streets/dash.gd` leaves out `LAYER`, and would have lost them otherwise.
- Cost on an M2 at 2560 × 1500, 340 vehicles of all folders, five turns of old and new on a machine that others used too: a frame with a new picture 26 to 49 ms before and 13 to 31 ms now, 12 to 35 ms less in each pair. Other frames show no difference beyond the noise. `finish()` takes 0.13 to 0.45 ms more while a picture is due and up to 0.15 ms more otherwise.
- The chrome ball of `tests/anka_far_vehicles.gd -- picture` mirrors the same street before and after to the last pixel. The test cannot pass on the old code, which has no `picture`.
- *Novino* deletes `_reflect()` in `game/place/life.gd` when it moves here: it reaches for `model.low`.
- Not done: vehicles of one batch that are behind the eye while others are before it are still sent to the card, 1.2 to 1.4 ms in Novino's fullest streets. Batches by stretch of street would do it.
## Opt-in far country continuity, data-driven village silhouettes, dykes, canals and graded horizon · 2 January 2027

Backlog row 21a: upgraded `landscape/far_country.gd` and its shaders so *Novino* can delete `game/place/ground.gd` `around()`/`villages()`/`_rim`, `delta.gdshader`, `village.gdshader` and `rim.gdshader`, and any place can configure its own far country from data — all opt-in and off by default.

- `landscape/` (`far_country.gd`, `fields.gdshader`, `villages.gdshader`, `far_trees.gdshader`, `horizon_rim.gdshader`, `far_band.gdshader`, `far_air.gdshaderinc`) and `lighting/sky.gdshaderinc` (`anka_graded_haze`, `anka_graded_distance`):
  - **One map frame & town continuity**: `FarCountry.map_frame()` / `still_frame()`, `"town"` config (`finish` or explicit `lies`, `land`, `drifts`, `rows`, `row_of`, `water: "discard"|"draw"`, `blend`), dynamic `set_loaded_rect()` / `set_loaded_circle()` cutouts, `bind_field()` (`environment/still.gd` sky visibility), `bind_canyon()` (`environment/canyon.gd` narrow-street shade & bounce), and `set_wet()` / `adopt_wet()` rain darkening/roughness.
  - **Data-driven village silhouettes**: `villages.kinds` (up to 16 kinds, 16 roof tones, 4 night lamp hues) renders `flat`, `gable`, `hip`, `shed` and `parapet`/`stairhead` roofs in **1 MultiMesh draw call** (24-triangle deformable mesh with `use_colors` + `use_custom_data`), `cluster`/`ribbon`/`scattered` layouts, spacing grid, and exact CPU `is_water()` / `is_on_dyke()` avoidance matching `fields.gdshader`.
  - **Fields, dykes, canals, trees & depth-safe horizon**: `fields.detail` (anti-aliased furrows, soil patches, procedural arterial canals), optional 1-draw 3D `dykes` and `canals` (`far_band.gdshader`), `trees.varied` (49-triangle crown mesh with 6 cm root skirt below `y = 0`, clumped copses and clearings), and `depth_safe` / `graded_air` (`sync_light(rig)` matching `LightRig` evening grading, city/dusk glow and `FOG_MODE_DEPTH`, `depth_draw_never` horizon rim, outer horizon melt and flat-plane grid follow for flicker-free 10–40 km rendering in Forward+ and Compatibility).
  - **Compatibility**: every shader stays within 11 samplers (`fields.gdshader` = 9 counted / 6 runtime; others = 4 counted / 1 runtime); `anka_canyon_map` stays gated off in Compatibility as in `fronts/` and `paving/`; runtime `#define` variants adapt via `Simple.adapt()`.
- Verification (`tests/far_country_data.py`, `tests/anka_far_country.gd` wired into `tests/run.sh`, `tests/anka_far_country_suite.gd`, `tests/shader_places.py`):
  - Off-by-default vs `99e56f38`: **0.000/255 (`max = 0`)** across all 4 views in both Forward+ and Compatibility.
  - Two unlike invented places (`delta_plain` river delta with villages/dykes/canals and `dry_upland` rolling hills with scattered farms) inspected from ground, roof and air across day, dusk, night, dry and wet in Forward+ and Compatibility; 16 curated JPGs (`960×540`, `350.9 KiB < 2.5 MB`) pushed on orphan branch `pictures/far-country` (`27af0066`, never merged). Visual review caught and fixed houses in ditches, uniform tree rows, glowing dusk ditches (double-counted sky IBL + emission), Compatibility rim height/linear adaptation and town map resolution.
  - Faults caught: 8 visual faults (`town_maps_off` 17.81, `field_canyon_off` 3.61, `wet_off` 3.28, `silhouettes_off` 0.43, `dykes_canals_off` 0.25, `graded_air_off` 54.79, `rich_trees_off` 0.18, `horizon_rim_off` 1.07 / 255), 4 headless faults (`water_avoid_broken`, `map_frame_broken`, `rim_follow_broken`, `house_sink_broken`), missing-data rejection, `circles.py`, `shader_names.py`, `shader_places.py`, `shader_pictures.py`, `lint.py --include-addons .` and `anka_scripts.gd`.
  - Alternating-turn Forward+ Lavapipe cost (`delta_plain`, `480×270`, 3 pairs): `4 -> 6` draws (`162,470 -> 235,005` tris, `30.8–38.2 ms` -> `50.1–70.4 ms` air dry) and `5 -> 7` draws (`162,982 -> 235,517` tris, `29.1–41.2 ms` -> `47.4–55.1 ms` roof night wet); `dry_upland` without dykes/canals stays at 4 far-country draws. Software Lavapipe CPU time only; real GPU timing, live *Novino* switch, interactive motion and independent review remain unproven. See [docs/plans/novino-far-country.md](docs/plans/novino-far-country.md).

Everything went into Atum World.

Timed afterwards on an M2 at 1600 × 900, three turns of off and on: 1.7 to 2.9 ms off and 2.3 to 3.5 ms on for a whole picture. Setting up takes 49 to 55 ms off and 308 to 469 ms on, in one piece, so a game does it behind a loading screen.

## Screens that a story game no longer has to draw itself · 2 January 2027

Backlog row 6a, read from *Novino* `feat/living-town-7` (`402b32f`). Everything is off until a game sets it. What Novino deletes and sets is in [docs/plans/novino-screens.md](docs/plans/novino-screens.md).

- `interface/choice.gd`: any number of answers in a list that scrolls, `way_out` as a row that is none of them, a limit after which nobody has answered (`otherwise: ""`), the seconds seen and read out, and `ask_for`, which tells an answer, leaving, too late and closed by the game apart.
- `interface/story_card.gd`: `passes` lets a full card go by itself, never sooner than it can be read and longer by the setting `patience`. A button, an arrow, the wheel or a tap keeps it. Also `picture`, `gains`, `least` and `then`, the card that follows. A card without anything on it no longer holds the game behind a dark screen.
- `interface/leaf.gd` (new): a sheet drawn from data, with fields, a stamp, a table, a chat and a badge. `paper.gd` holds it up, and a game can lay it into its world. A chat comes line by line. The plain text has all of it.
- `interface/menu.gd`: a figure beside a page, a name that is checked and says what is wrong, clothes and haircuts, `lit` for what has the light, and a title that the game composes.
- `interface/presenting.gd`: any queue with `presentation()` and `finish()`, with or without a signal, and ways to show something that only say whether they still go on.
- `interface/journal.gd`: moves, and rows from a game's own lists and conditions without a `line.gd`.
- `story/`: a question that was left or ran out of time waits where it was asked. Tips have a form for fingers: "Drag the stick to walk around the yard", where a phone said "Use Stick to walk". `tools/story/check.py` knows both.
- Found on the way: a button that stays down was taken for one that is being pressed, so a screen never followed a change of size while it had the focus. A line for a name opened with the keyboard of a phone over the page.
- Checks: `tests/anka_screens.gd` and `anka_journal.gd` with two unlike invented games each, `anka_story_host.gd` and `story_check.py`. 43 faults put in by hand were all seen, five of them only after the check had been made sharper. Pictures of both games at six sizes are on the branch `pictures/game-screens`.

Everything went into Atum World. Not proven: Novino has not been switched, and no real phone, gamepad or screen reader has shown these screens.
## Architectural cutaway, browser pack tools, single-file guide and resumable checks · 2 January 2027

Rows **18b**, **3b** and **35a** of `docs/BACKLOG.md`: brought *Mirasa*'s architectural cutaway plan, browser pack shrinking / plain-script Brotli optimization / WebGL 2 texture-unit clash check, single-file consumer dependency documentation & checker, and resumable acceptance runs into Atum World (see [docs/plans/mirasa-parts.md](docs/plans/mirasa-parts.md)).

- **Architectural cutaway (`addons/anka_world/camera/cutaway.gd`)** (Row 18b):
  - Standalone `Node3D` in `camera/` (zero dependencies outside `camera/`): smooth continuous path from eye level to an angled or top-down section cut and back, orbit/tilt/zoom/pan and tap-to-room across mouse, touch, keyboard and gamepad (`interface/keys.gd`, duck-typed).
  - Works on authored `Node3D` buildings, `tools/interior` / `interior/furnished.gd` buildings (`Cutaway.spec_from_furnished()`), and multi-storey buildings with one active cut at a time (`set_storey()`, `step_storey()`).
  - Costs nothing while closed (`0.16–0.20 µs/step` closed vs `16.32–20.11 µs/step` open across 4 alternating turns × 400 steps on `house_2f`), creates its table/cap/fill/sliced shaders lazily, adds 0 texture samplers to existing shaders (`BaseMaterial3D` stand-ins use at most 4 samplers, well within Compatibility's 11-sampler cap), dissolves ceiling-hung fixtures, caps cut walls for solid thickness, gently illuminates unbaked rooms from above without a jump of light, and restores camera, lights, shadows and materials bit-for-bit on close or mid-way cancel (`0.00000` rendered pixel diff across all 8 Forward+/Compatibility upright/lying sequences).
  - Verified in `tests/anka_cutaway.gd` (**70 checks**, Forward+ & Compatibility, 4 hand-injected faults caught: `extra_sampler`, `midway_jump`, `leak_shader`, `no_storey_switch`; wired into `tests/run.sh` `things`) and `tests/anka_cutaway_views.gd` (60 pictures rendered across `flat_4` and `house_2f`, 4 visual defects caught and repaired; 12 curated JPGs, `649.0 KiB`, published on orphan branch `pictures/from-mirasa` `88b94783`).
- **Browser packs (`tools/play/web/{lighten,pack,publish,renderer}.*`)** (Row 3b):
  - All opt-in options of the existing pipeline, unchanged output when omitted:
  - `pack.mjs --plain-scripts` + `lighten.mjs` `plainScripts()`: unpacks Zstd-compressed `.gdc` scripts (`script_export_mode=2` -> `1`), measures Brotli `.br` before vs after, and keeps whichever is smaller (measured on 11 real Godot 4.7.2 addon scripts: `101,660 B -> 85,694 B`, saving `15.6 KiB` / `15.7%`, verified executing with `Godot --headless --main-pack`).
  - `pack.mjs --budget` / `--vram-budget` / `--coverage` + `lighten.mjs` `inspectPack()` / `stripTopMips()` / `fitPackBudget()`: shrinks mip-chained `.ctex` textures least-coverage-first across S3TC/RGTC/BPTC/ETC2/ASTC/pixel formats until the pack fits its budget, refusing with a plain error when it cannot fit. `publish.mjs --budget` refuses an over-budget first visit before updating `index.html`.
  - `renderer.js` `checkUnits` / `maxTextureUnits`: opt-in WebGL 2 sampler-unit clash and texture-unit ceiling checker (`window.atumRenderer.checkUnits()`).
  - Verified in `tests/web_packs.mjs` (**43 checks**, 4 hand-injected faults caught: `ignore_plain_savings`, `wrong_coverage_order`, `swallow_impossible_budget`, `miss_unit_clash`; wired into `tests/run.sh` `things`).
- **Single-file consumers, palette roles and resumable acceptance (`docs/SINGLE_FILES.md`, `tools/play/files.py`, `tools/play/check.py`)** (Row 35a):
  - Added [docs/SINGLE_FILES.md](docs/SINGLE_FILES.md) listing 12 self-contained file bundles and folder-layout rules, checked against real GDScript `preload`/`load`/`extends`, shader `#include` and Python imports by `tools/play/files.py` (`--needs`, `--check-set`, `--doc`).
  - Named the 13 café and hotel palette roles added to `tools/interior/finishes.py` (`accent.soil`, `accent.concrete`, `accent.grout`, `accent.bake`, `accent.crust`, `accent.board`, `accent.shade`, `accent.tag`, `accent.marble`, `accent.soot`, `accent.log`, `accent.fire`, `accent.wicker`, alongside `textile.voile` from zebra blinds) and recorded the standing rule in `tools/interior/README.md` to name future new roles here.
  - Added opt-in `--resume DIR` and `--again` (plus `"cmd"`, `"promises"`, `"leaves"` and `"watch"` rows) to `tools/play/check.py`, skipping unchanged passing steps by SHA-256 input digest while always retrying failures. Verified with faults in `tests/play_tools.py`.

Everything went into Atum World.

## Pixel-budget rendering scale in `display/panel.gd` and `display/ladder.gd` · 2 January 2027

Part of row 18b of `docs/BACKLOG.md`: brought pixel-budgeted 3D sharpness (from *Mirasa* `sharp.gd`) into `addons/anka_world/display/panel.gd` and `addons/anka_world/display/ladder.gd` so one owner drives `scaling_3d_scale` with no second ladder.

- `display/panel.gd`: added `PIXEL_BUDGETS` (`native` 1.0 M, `web` 2.6 M, `touch` 1.6 M), `budget_for()`, `share()` (bounded below by `1 / density` and above by `top`), and `plan_budget()` (spatial upscaling only for `0.5 <= scale < 1.0`, bilinear for supersampling).
- `display/ladder.gd`: added opt-in `pixel_budget`, `finest`, `density_floor`, `Ladder.pixel_rungs()`, `bind_viewport()` / `unbind_viewport()`, `effective_viewport_scale()`, `apply_viewport()`, and `refine(to)` (snapshots walking adaptive state while refined and restores it cleanly on `refine(1.0)`). Off by default (`pixel_budget = 0.0`); existing callers unchanged.
- Verified in `tests/anka_display.gd` (21 checks) and `tests/anka_phone_display.gd` (45 checks), with 3 hand-injected faults caught (`no_density_floor`, `overshoot_phone_budget`, `no_refine_restore`).

Everything went into Atum World.

## Story, carts and changing places · 2 January 2027

- A missing or mistyped player position now refuses the slot before defaults can replace it and disturb a live trip. The story checker rejects choices the game cannot open, including a timed choice without an open fallback. Closing the touch layout editor frees its screen.
- Moving a horse to another cart or removing a team member or cart releases the previous team and its harness.
- Wet paving can join a running mirror. The mirror stops when its camera goes away. Reopening the mirror, skyline, street lamps or grass rings clears the last place. Lamps and mirrors let unloaded materials go, and face lights discard dead crowd references and resume watching on re-entry.
- Regression cases failed on the previous code in the story, touch, horse, evening light and water tests. Removing the stock bike sheet from the test path now fails the two-wheel check instead of silently dropping it.
## Complete shared fights: unified host, forms, footwork, props, grab, disarm and lessons · 2 January 2027

Row 14 of `docs/BACKLOG.md`. Brought the full combat host, Wing Chun & non-lethal prop forms, height-matched footwork, data-driven props, sparring lessons (generalized from *Novino* `feat/living-town-7`, `402b32f`), and sustained grab, human shield, disarm, mid-air weapon catch, and camera-aware encirclement (generalized from *Veil* `main`, `b904774`) into `addons/anka_world/fighting/`, so a game gets a complete fight from data and a few calls while keeping only its cast, places, story, rewards and tuning. Zero game names, places, languages or story appear in `addons/anka_world/`.

- **Extended existing modules (backwards-compatible)**:
  - `fighting/book.gd`: added `add_file()`, `add_data()`, `style_rules`, `prop_rules`, `use_style()`, `rules_for()`, `steps`, `props`, `sources`, `ensure_shuffles()`, and static `tip()`; added opt-in forms with provenance ([wing_chun.json](addons/anka_world/fighting/forms/wing_chun.json), [props_nonlethal.json](addons/anka_world/fighting/forms/props_nonlethal.json), [grappling.json](addons/anka_world/fighting/forms/grappling.json)).
  - `fighting/motions.gd`: added `collars()`, `grip()`, `thumbs()`, `scale_hips()`, `fist()`, cached `library_for()`, and opt-in `opts` on `teach()`.
  - `fighting/freeflow.gd`: added `reset()`, `cancel_threat()`, `clinched()`, `caught()`, `reply_active()`, `threat_active()`, `aim_dir()`, `launch()`, `travelling()`, and `settle` spacing.
  - `fighting/turns.gd`: added optional `camera_pos` camera-lane avoidance, post-attack `peel_until`, unreachable-attacker `give_up_s` yield, and corner escape relief.
  - `reacting/body.gd`: added `settle_puppet(dt)` and `detach()` for clean fight exit.
- **New shared combat modules**:
  - `fighting/host.gd`: unified `-Z` fight host putting shared `People.Controller` (`People.spawn()`, `Controller.setup()`, `StandIn`) or plain humanoid `Node3D` figures into a fight and cleanly out again, reusing `Flow`, `Turns`, `Body(..., Vector3.FORWARD)`, `Feet`, and `Wrists`. Non-lethal `SurrenderBears` by default, fighter separation, corner escape, `screen_open` invulnerability, ragdoll wall/floor containment, Jolt hit-stop pause, `Host.knock_over()`, and full pose/prop/physics cleanup on `end_fight()`.
  - `fighting/footwork.gd`: synchronous height-matched knee/spine leaning, grounded `people/feet.gd` stepping, and `people/wrists.gd` prop `regrip()`/`limit()`.
  - `fighting/props.gd` + [props.json](addons/anka_world/fighting/props.json): data-driven prop catalog (`bat`, `stick`, `brick` with source/stand-in provenance, extensible via `Props.register()`), hand-hollow alignment, ground `RigidBody3D`, and ballistic throwing.
  - `fighting/grab.gd`: front/rear sustained grab with resistance, live two-hand contact IK, optional human shield interception, bounded break-free & player escape, throw, release, non-lethal subdue (`allow_lethal = false` by default), and disarm + atomic mid-air catch with double-tap grace; every capability independently toggleable.
  - `fighting/lesson.gd`: safe sparring and move-teaching drill driver.
- **Verification, faults, cost & visual review**:
  - `tests/anka_fights.gd` (wired into `tests/run.sh` `things`): **59 checks, 0 failed, 0 skipped** across two unlike invented settings (1v4 unarmed alley of varied heights using `People.spawn()`/`Controller.setup()`, and open-yard duel with props, grab, shield & disarm on plain Rocketbox figures), plus missing-data checks.
  - **8 hand-injected faults** each seen failing (`bad_facing`, `no_height_match`, `screen_hits`, `overlap_fighters`, `no_disarm_remove`, `no_shield`, `lethal_default`, `infinite_hold`).
  - Alternating-turn CPU cost (headless Linux, Godot 4.7.2, 4 turns × 400 steps): bare `freeflow` + `turns` **12.5–14.3 µs/fighter/step**; full `Host` 1v4 alley **147.1–171.7 µs/fighter/step**; full `Host` 1v1 yard duel + prop + live `Grab` IK **312.6–321.7 µs/fighter/step** (includes shared-host noise).
  - Visual inspection of 12 four-frame strips (`blow`, `block`, `fall`, `grab`, `disarm`, `end`, side & player cameras, Lavapipe Forward+; published as 254.4 KiB of 1100 px JPGs on orphan branch `pictures/fights` `6f931ced`, never merged) caught and fixed 4 defects: caught bat staying in `disarm_snatch` instead of entering `bat_guard`, held prop staying attached on grab start, `end_fight()` leaving `Actor` frozen in boxing guard instead of restoring idle, and tight rear-hold foot clearance / shoulder camera framing.
  - Unproven: real GPU/M2/phone timing, live *Novino* and *Veil* switches, interactive motion playtest, and independent review. See [docs/plans/fights.md](docs/plans/fights.md).

Everything went into Atum World.

## Subtitles above the bar, and long names of marks · 2 January 2027

Seen in pictures of the sample story drawn on an M2, as an upright and a lying phone, a 195 by 422 window and a desktop, after the phone layout was merged.

- Subtitles of a wide picture stood half on the picture and half on the black bar. They stand on the picture now: `cinema.lower_bar()` says where the bar begins.
- A mark whose name is wider than the window ran out of it. It gets smaller letters, down to 11 points, and then loses its end (`interface/marks.gd`).
- `tests/anka_screens.gd` logged an error for a button of which a list shows less than two pixels, and `tests/run.sh` refuses errors. `tests/anka_story_host.gd` and `anka_story_shell.gd` check the other two, and failed on the old code.
- `tests/anka_touch.gd` said OK after no check at all when its argument named no part. It fails now.

Everything went into Atum World.

## Opt-in city evening light, canyon shade, halos, beams, spray, lawns, far crowns, living guests and 60 m night face lights · 2 January 2027

Backlog rows 20 and 18a plus *Novino* `feat/living-town-7` (`445a1a4`): moved city evening light grading and air, narrow-street canyon shade and opposite-wall bounce, lamp haze halos and wet-pool culling, vehicle headlight beams, wet-road tyre spray, lawns/tufts/packed RG8 sward/foliage and volumetric `round_crowns` far tree panes, data-driven living shop guests, calm-near wall light strips, and 60 m warm-key/cool-rim street face lighting into opt-in settings and modules of `addons/anka_world/`, all off or unchanged by default.

- `lighting/` (`light_rig.gd`, `sky.gdshaderinc`, `sky.gdshader`) and `lagoon/lagoon.gd`: added opt-in `grade` (sun-elevation grading table, auto white-balance `balance`, AgX white/contrast, 256×1 `FORMAT_RGBAH`/`FORMAT_RGBA8` colour LUT), depth `air_fog`, `moon_energy` directional moonlight, `opens`/`closed_white` street-lamp exposure lift, and `city_glow`/`city_way`/`dusk_glow` sky hooks (`anka_sky_air()`, `tell_air()`).
- `environment/` (`canyon.gd`, `canyon.gdshader`, `field.gdshaderinc`), `fronts/` (`cell.gdshader`, `shell.gdshader`) and `paving/laid.gdshader`: added opt-in narrow-street canyon sky occlusion and opposite-wall bounce light (`anka_canyon_map` gated off in Compatibility to stay at 11 samplers, while narrow-street `anka_canyon_sees` darkening and ground bounce still run).
- `roadside/` (`lamps.gd`, `pool.gdshader`, `halo.gdshader`, `beams.gd`, `beams.gdshader`, `ware.gdshader`) and `weather/` (`spray.gd`, `spray.gdshader`): added opt-in lamp haze halos from the single existing lamp-head list (1 MultiMesh draw per 250 m block, 0 by day), `cull_pools`, `wet_pool`/`wet_specular`, `heads()`/`unlit_share()`/`exposure_open()`, `ware.gdshader` `wet`, 1-draw `Beams` vehicle headlight/tail-lamp beams and wet-street lamp streaks, and 1-draw `Spray` behind rolling wheels on wet streets (hidden when dry or slow).
- `planting/` (`tufts.gd`, `tufts.gdshader`, `lawn.gd`, `lawn.gdshaderinc`, `grove.gd`, `leaf.gdshader`, `far.gdshaderinc`, `stem.gdshader`, `sway.gdshaderinc`), `paving/` (`paving.gd`, `laid.gdshader`, `sward.gdshaderinc`, `lawn_rows.gdshaderinc`) and `vegetation/vegetation.gdshaderinc`: added opt-in `detailed_lawns` (unified `anka_lawns` mask, packed `FORMAT_RG8` blade+clover sward keeping `laid.gdshader` at 11 samplers with all 4 paving options active, verges/wear/grazing rows), `detailed_roads` (straightened pavement bands, dust, softened oil spills), `lawn` `lush` + `Lawn.clear_mask()`, 3-ring lawn-culled `Tufts`, and `Grove` `rich_foliage`, `foliage_bunches`, `round_crowns` (optimized shadow-pass skip + explicit `textureLod`), night no-neon desaturation/backlight restraint, and `temporal_dither`.
- `camera/face_light.gd` (Row 18a): extended opt-in `FaceLight` with `use_street()` / `update_street()` 60 m warm-key + cool-rim mode on isolated layer `1 << 21`, auto-watching `Skeleton3D` and crowd roots, following nearby street lamps (`unlit_share`), and switchable off for scenes that light their own faces.
- `fronts/` (`fronts.gd`, `front.gdshaderinc`, `rooms.gdshaderinc`, `cell.gdshader`, `light_strip.gdshader`): added opt-in `living_guests` (`ANKA_LIVING_GUESTS` inside `ANKA_ROOMS`) reading guest head boxes from data (`heads.json` / `guest_heads()` instead of hardcoding in GLSL), `calm_strips` (`ANKA_CALM_STRIPS`, `strip_near`), and standalone 0-sampler `light_strip.gdshader`.
- Compatibility anchors: kept every runtime-patch anchor searched by released *Novino* intact (including `ROUND` anchors in `planting/far.gdshaderinc`), guarded in `tests/anka_walls_and_water.gd` and `tests/anka_evening_light.gd`.
- Verification (`tests/anka_evening_light.gd`, `tests/anka_evening_light_views.gd`, `tests/evening_light_data.py`, `tests/fixtures/novino_evening_light.gd`, wired into `tests/run.sh`):
  - Off-by-default vs `aed41fec`: **0.000/255 (`max = 0`)** across all 7 views in both Forward+ and Compatibility.
  - Two unlike invented places (`warm_avenue` 22° N warm coastal plaster & `north_canyon` 55.8° N dark brick canyon) rendered and visually inspected across day, dusk, night, dry and wet in Forward+ and Compatibility; 16 curated JPGs (`921.4 KiB < 2.5 MB`, `<= 800 px`) pushed on orphan branch `pictures/evening-light` (`2e83fc14`, never merged). Visual review caught and fixed Pillow lossless RGBA WebP alpha-zeroing in `lawns.bin` (`exact=True`), `lawn_blades.bin` height offset, async Vulkan pipeline capture timing, and dusk sun azimuth.
  - Faults caught: 9 visual faults (`grade_off` 16.66, `canyon_off` 1.99, `halo_off` 5.42, `beams_off` 1.57, `spray_off` 0.16, `lawns_off` 2.95, `round_crowns_off` 0.92, `face_light_off` 0.17, `light_strip_off` 1.37 / 255), `living_guests` motion (`0.0000/255` static vs `0.0343/255`, `max = 140`, `292` px moving), 10 hand-injected anchor faults, missing-data rejection, `circles.py` (17 faults), `shader_names.py` (134), `shader_places.py` (5), `shader_pictures.py` (`<= 11` samplers), `lint.py --include-addons .`, and `anka_scripts.gd`.
  - Alternating-turn Forward+ Lavapipe draws/prims (`warm_avenue`, `480×270`, 3 pairs): `street_night_dry` `47 -> 72` draws (`148.7–223.3 ms` -> `273.7–312.4 ms`), `street_night_wet` `47 -> 73` draws (`+1` draw for `spray`; `140.7–220.9 ms` -> `232.9–277.9 ms`), `halo` 4 draws, `beams` 1 draw, `spray` 1 draw (software Lavapipe CPU noise; real GPU timing unproven).
- Unproven: real GPU hardware timing, live *Novino* switch, interactive motion playtest, real-browser WebGL 2 Compatibility test, `tests/anka_finish.gd`, and independent review. See [docs/plans/novino-evening-light.md](docs/plans/novino-evening-light.md).

Everything went into Atum World.

## A story on a phone, on a sharp screen and in a small window · 2 January 2027

A story game on a Mac with a Retina screen showed its tips, clock and subtitles at half size, a talk without anybody in an upright picture, and a paper wider than the window. Linux says that its screen has one pixel a point, so no test had seen it.

- `interface/screen.gd`: `Screen.point()` is the one answer to how many pixels a point has, and `Screen.density` sets it for a test or a capture. `legend.gd`, `lesson_card.gd`, `marks.gd`, the clock, the notices and the subtitles take it too. The paper was too wide because its tools stood in one row. Upright they break into rows, and the settings have their pages above them.
- A window down to 195 by 422 points has a layout of its own: less room around words, letters of 11 points or more, buttons of 44, and no word broken into letters.
- `staging/cinema.gd`: a talk in a picture narrower than 1.3 to 1 is framed again, further back or with the speaker alone. `camera/view.gd` takes the shape of the picture and stands less to the side of somebody who walks.
- `story/screens.gd`: buttons, clock, strip, tip, keys, notice and marks are laid out in one order, each clear of those before it and of a notch. The clock and the notices have a plate. Lines of a subtitle are about equally long.
- `interface/touch.gd` and `touch_arrange.gd`: the player moves the buttons and makes them larger or smaller, by finger, mouse, keys or gamepad, with either hand. The settings keep it, and Reset goes back.
- Repaired on the way: the settings leaked a container each time they were drawn, and their row of pages did not scroll to the open one.
- `tests/anka_screens.gd`, `anka_journal.gd`, `anka_story_host.gd`, `anka_scenes.gd`, `anka_touch.gd` and `anka_camera.gd` measure six shapes of window at one, two and three pixels a point. 17 faults put in by hand are caught. The starter was drawn and looked at in seven windows.
- Not judged: a real phone, a real gamepad and a real Retina screen. A touch on glass was sent as an event, and all pictures come from Lavapipe.

Everything went into Atum World. `starter/story` keeps only its words and its capture, which takes `--scale`, `--notch`, `--pad`, `--lang` and `--only`.
## Harder place-package mounts, updates, mirrors and Godot helpers · 2 January 2027

Hardened `tools/play/place.py`, `tools/play/store.py`, `tools/play/engine.py` and `addons/anka_world/place.gd` for large multi-pack place packages (80–190 MB across thousands of files).

- **`tools/play/place.py`:**
  - Reuses verified unchanged packs on update via hard links (`os.link`) instead of re-fetching, decompressing and copying every pack, and fixes `_rmtree_ro()` so removing the backup tree on POSIX does not strip `0444` read-only permissions from reused files.
  - Deletes each downloaded `archive.tar.xz` immediately after `store.unpack()` and moves unpacked files into staging with `os.replace` instead of `shutil.copyfile`, cutting peak temporary disk usage during a first mount from ~2.5× to ~1.15× final size and during a single-pack update from ~3.5× to ~1.15× final size.
  - Preserves Godot `.import` and `.uid` sidecars across place updates for files whose path and SHA-256 did not change, while dropping stale sidecars for changed or removed files.
  - Adds `--mirror`, `--cache` and `--offline` options to `place.py take`, forwarding them to `store.bring()` and allowing mirror/cache/offline mounts without `--store`.
- **`tools/play/store.py` & `tools/play/engine.py`:**
  - `store.unpack()` hashes extracted files on the fly in 1 MiB chunks instead of re-reading every extracted file from disk.
  - `engine.scan_files()` streams SHA-256 via `digest_file()` instead of reading entire files into RAM with `read_bytes()`.
- **`addons/anka_world/place.gd`:**
  - `read_json()` now reports malformed JSON via `push_error()` with path, line and parser error instead of silently returning `null`.
  - Added `has(id)`, `exists(id, rel)`, `resolve(id, rel, overlay_path = "")` and `load_layers(id, rel, overlays = [])` for multi-layer game overrides over read-only place packages.
- **Measured cost (3 alternating/repeated turns on shared Linux SSD):**
  - 190 MB invented 4-pack fixture (95 MB packed): first mount peak disk `446.99–470.91 MB` -> `217.80–219.89 MB` (`1.16–3.27 s` -> `1.74–2.97 s`, shared-host noise); check peak RSS `53.9–54.4 MiB` -> `28.1–28.2 MiB`; 1-of-4 pack update (20/190 MB) peak disk `645.58–660.98 MB` -> `217.11–220.01 MB`, peak RSS `54.2–54.5 MiB` -> `39.3–39.5 MiB`.
  - Real 79.45 MB / 2,155-file 4-pack place (41.55 MB packed): first mount peak disk `196.86–199.66 MB` -> `91.94–93.99 MB` (`3.20–4.86 s` -> `2.81–3.52 s`); check peak RSS `48.8–49.2 MiB` -> `31.3–31.8 MiB`; 1-of-4 pack update `4.91–5.44 s` -> `1.53–1.62 s` and peak disk `274.14–277.44 MB` -> `85.88–87.71 MB`.
- **Tests (`tests/place.py`, `tests/store.py`, `tests/circles.py`):** added invented-data tests seen failing before the changes for unchanged-pack reuse (with unchanged archive removed from shelf), `.import` sidecar preservation/invalidation, `--mirror`/`--cache`/`--offline` without `--store`, `place.gd` helpers, v1->v2 overlay survival and malformed-JSON error reporting. All pass; Web/Mac Godot binary exports remain `SKIP` on Linux without export templates.

Everything went into Atum World (`tools/play/{place,store,engine}.py`, `addons/anka_world/place.gd`, `tools/play/README.md`, `tests/place.py`).

## The cart harness and the mirrors drawn on a Mac · 2 January 2027

Merged the harness of driven animals, and Novino's walls, shops and mirrors as settings. Both were drawn again on an Apple M2 with Forward+.

- The rings sit on the pad and the yoke, the shafts hang in their loops and the reins sag without a corner.
- Shops, wet streets and lakes at 1280x720 in two invented towns, by day, dusk and night. The frame rate was held at 120 pictures a second, so most views only show that they stay under 8.3 ms with everything on. The lake with its mirror took 10.1 to 10.5 ms. Drawing calls went from 117 to 149 in the street and from 106 to 156 at the lake. No town of full size was measured.
- `tests/anka_walls_and_water.gd` said OK without its data. It refuses now, and `tests/run.sh` runs it.
- Nobody has seen either of them in a game or a browser.

## Driving harness, mounted terrets and smooth long reins · 2 January 2027

Fixed the three visual faults seen on the Mac review of driven animals (`pony` cart, `ox` carriage and pair team): floating terret rings, mid-air rein corners behind the ring, and a riding saddle with stirrups remaining on a horse in shafts.

- **Skinned driving harness & mounted terrets (`horses/harness.gd`, `horses/horse.gd`, `horses/tack.gdshader`)**:
  - Added `horses/harness.gd` extending the existing hide-fitted `tack.gdshader` mesh pipeline (same `Skeleton3D`, `Skin`, `COLOR.a` material encoding and optional per-instance `leather`/`cloth`/`metal` colour uniforms, zero extra draw calls).
  - When hitched (`cart.hitch()` -> `horse.set_harness(true, colors, pair)`), horses, ponies and mules put away the riding saddle, blanket, stirrups and model reins, keep the bridle, and wear a fitted driving pad with felt lining, mounted brass terrets, bellyband/girth, shaft tugs (omitted for pair teams on a central pole), breast collar with wither strap, and breeching with hip strap and backstrap/crupper; `cart.unhitch()` restores the riding tack. An ox keeps its wooden yoke (with dangling static rear stub ropes stripped when hitched) and wears brass guide rings mounted directly onto the sampled top surface of the yoke beam.
  - `horse.terret(side)` and `horse.terret_foot(side)` are skinned from the exact same rest-space surface definition and bone weights that draw the pad or yoke (`terret_foot` within `0.04 mm` of the drawn pad/yoke surface across `pony`, `mule`, `courier`, `war` and `ox` in every gait, against `130–236 mm` floating gaps before).
  - Reference proportions (reference only, nothing copied): [Wikipedia: Horse harness](https://en.wikipedia.org/wiki/Horse_harness), [IVC Carriage](https://www.ivccarriage.com/), [Harness Stuff](https://www.harnessstuff.co.uk/), [Tillers International](https://www.tillersinternational.org/) and [Ox Hill Devons](https://www.oxhilldevons.com/). Open 3D models on Sketchfab/BlendKit/Free3D/Thingiverse were considered and not used because none matched the 39-bone rig or separated bridle from saddle cleanly.
- **Shafts in tugs & live traces (`horses/cart.gd`)**:
  - Single-hitch shafts now aim directly from the cart frame through `horse.tug(side)`; live leather traces run from `horse.trace_anchor(side)` (breast-collar buckles or yoke ends) to the cart crossbar / splinter bar, plus pole straps on a team of two. Moved the cart footboard/front-board forward (`z = -1.36`) so the driver's shoes stay behind the board.
- **Smooth long reins without corners (`horses/reins.gd`)**:
  - Replaced the flat-ceiling `_horse_lift` with a posed 6-point bent-spine `horse.spine_profile()` and a 2D upper-convex-hull + bounded-sag envelope, removing the `43.70°` mid-air corner behind the ox's yoke ring (now `1.90°`) and lowering the pony-cart max bend from `20.25°` to `8.88°` with zero hide or front-board intersections across 20, 60 and 144 Hz, hard turns, low hands and pair teams.
- **Proof, faults, pictures & cost**:
  - `tests/anka_horses.gd`: 4,824 checks covering all five animals across every gait, terret foot `<= 5 mm` (`0.04 mm` worst), max rein bend `< 12°` (`8.88°` worst pony, `1.90°` ox), hitched/unhitched saddle-vs-harness swap, hide penetration no deeper than riding tack, and pair teams.
  - 9 hand-injected round-2 faults (`H1`–`H7`, `B3`, `B4`) each seen failing: floating pad terret, floating ox yoke ring, mid-air rein corner, riding saddle staying when hitched, harness staying when unhitched, harness buried in hide, pair mate unharnessed, body clearance disabled, front-board clearance disabled.
  - 20 close Lavapipe renders (`1000×625`, side/front/above for pony cart, ox carriage and pair team standing and turning, plus close-ups of pad/terrets and ox yoke rings) inspected visually; caught and fixed a front-span spike over the pony's withers, empty shaft tugs on pair teams, thin top-view traces, and shoes peeking past the cart front board. Packed to 20 small JPGs (`711 KiB`) on orphan branch `pictures/two-wheels` (never merged).
  - Headless CPU cost on shared Linux (Godot 4.7.2, 4 alternating turns × 800 steps): `reins.update()` pony cart `282.6–320.8 µs` before -> `466.3–548.8 µs` after, ox carriage `215.5–255.9 µs` -> `253.8–341.8 µs`, pair team `560.0–595.4 µs` -> `1033.6–1220.5 µs`, `cart.follow()` `4.8–5.2 µs` -> `5.6–8.9 µs` (ranges include shared-host load noise; driving harness meshes themselves add zero per-frame CPU or draw calls).
- **Unproven**: live interactive motion on Mac/GPU hardware, Compatibility/WebGL rendering of the new `tack.gdshader` `leather`/`metal` uniforms, and independent review.

All of it went into Atum World.

## Opt-in walls, shop windows, planar mirrors, wet streets and reflective lakes · 2 January 2027

Moved everything *Novino* (`8d5a894`) obtained by runtime shader text patching (`shops.gd`, `walls.gd`, `mirror.gd`, `skyline.gd`, `water.gdshader`, `shore.gdshader`, `spill.gdshader`, wet-street lines of `turf.gd`) into opt-in settings of `fronts/`, `paving/`, `lagoon/` and `environment/`, all off by default so existing shaders compile unchanged.

- `fronts/` (`fronts.gd`, `front.gdshaderinc`, `cell.gdshader`, `shell.gdshader`, `spill.gdshader`): added `shops` (`ANKA_SHOPS`: lit daytime shop interiors, clear shop glass, ceiling tubes, reflective tile floors, softer opposite windows, sharper goods mip bias), `trading(share, lamp)`, `weathered_paint` (`ANKA_WEATHERED_PAINT`), `dull_glass` (`ANKA_DULL_GLASS`), `occlude_panes` (`ANKA_PANE_OCCLUSION`), `sparing` + `watched` + `_flat` (`ANKA_FLAT_SHELL` frustum/backface cell culling with flat shell fallback for mirrors/probes), `upper_walls` per-trade room-wall overrides, `named()`, `Fronts.sign_row()`, `shop_strips()`, `strip_place()`, and `spill.gdshader` uniforms (`anka_spill_reach`, `anka_spill_lift`, `anka_spill_strength`, `anka_front_trading`).
- `environment/` (`mirror.gd`, `mirror.gdshaderinc`, `skyline.gd`): added level planar mirror SubViewport for water and wet streets (auto-disables `use_hdr_2d` under `gl_compatibility`) and threaded 1D horizon skyline and waterside/street lamp rings (`picture`, `lamps`, `over_streets`, `open_to()`, `hidden()`).
- `paving/` (`paving.gd`, `laid.gdshader`): added `mirror` (`ANKA_PAVING_MIRROR`, 8 samplers) and `wet_film` (`ANKA_PAVING_FILM`, 9 samplers with both on) with `street_lamps()`, `car_lamps()` and `mirror_turn()`.
- `lagoon/` (`lagoon.gd`, `still.gdshader`, `strand.gdshader`) and `shore/sand.gdshaderinc`: added `reflections` (`ANKA_LAGOON_REFLECT`, 8 samplers: planar mirror or skyline/lamp open-air fallback, Cox-Munk sun/moon path, daylight-gated caustics, night desaturation), `detailed_shore` (`ANKA_SHORE_BEACH`, 3 samplers: uneven wet-wash waterline, shining film, optional trodden sand), `water_places()`, `set_water_layer()`, `bind_rig()`, `bind_skyline()`, `bind_sand()` and `light()`. Renamed local `level` in `shore/sand.gdshaderinc` to `mip_level` to avoid shadowing `strand.gdshader`'s `level` uniform.
- Compatibility while *Novino* switches: kept every search string used by Novino's runtime patchers in `front.gdshaderinc`, `cell.gdshader`, `shell.gdshader`, `laid.gdshader` and `roadside/pool.gdshader` intact and verified by `tests/anka_walls_and_water.gd`.
- Verification (`tests/anka_walls_and_water.gd`, `tests/anka_walls_and_water_views.gd`, `tests/walls_and_water_data.py`, `tests/walls_and_water_compare.py`, credited fixtures in `tests/fixtures/`): off-by-default vs `9bef384c` baseline **0.000/255 (max=0)** across 12 views in both Forward+ and Compatibility; Novino fixture vs new settings **0.000/255 (max=0)** across 15 views in both Forward+ and Compatibility; second unlike place (55.9° N brick market town with granite quay and choppy dark lake) rendered cleanly in both renderers; 13 visual faults + 3 anchor faults injected and caught. Alternating-turn Forward+ Lavapipe cost (relative software comparison only): same 7 unique 3D shaders and 25 surface / 22 specialization pipeline compilations off vs on; `sparing` cut draw calls 31–35% and primitives 32–66%.
- Not judged: real GPU hardware timing, live *Novino* switch, `tests/anka_finish.gd` (`tools/streets/node_modules` absent here), or independent review. See [docs/plans/novino-walls-and-water.md](docs/plans/novino-walls-and-water.md).

Everything went into Atum World (`fronts/`, `paving/`, `lagoon/`, `environment/` and `shore/sand.gdshaderinc`).

## Thin heels, and a tray on both hands · 2 January 2027

Compared the shared person again with *Novino* after its release seven (`8d5a8945`, `game/place/feet.gd`, `gestures.gd`, `actor.gd`). Three things had changed. The height of a table was here already as `table_at`.

- `people/feet.gd`: the rim of a heel thinner than two centimetres counts as sole, so that it does not stand inside the edge of a stair. Flat shoes and broad heels stay as they were.
- `people/controller.gd`: `serve(tray)` carries a tray with both hands, standing and walking. Novino lays it at a fixed height. Here it lies on the palms, so that it also fits a short body, and it goes back into the right hand without a jump.
- `tests/anka_person_contacts.gd` and `tests/anka_gestures_two.gd`, both body sizes. Five faults put in by hand are caught. Nobody has looked at it in a game yet.

Everything went into Atum World. Novino drops its copies when it switches.

## Shared story game host (`addons/anka_world/story/`) · 2 January 2027

Moved the story-game wiring out of `starter/story/game/main.gd` (788 lines -> 89 lines keeping only `--capture`) into a new top-layer module [addons/anka_world/story/](addons/anka_world/story/README.md) (`story_game.gd`, `screens.gd`, `cast.gd`, `saves.gd`), so a story game keeps only its data, place, custom player/steps or extra UI.

- Read: *Veil* (`game/main.gd`, `game/story.gd`, `game/talk.gd`) and *Novino* (`game/place/story.gd`, `game/place/place.gd`). Carried over their clean seams — separating data/place/player from shared story wiring, data-driven card rows and notices, and refusing saves mid-conversation — with no names, coordinates, languages or game content from either or from the sample.
- Shared seams added with tests: `staging/cinema.gd` gained `speaker_tag` and `line_changed(shot, line, tag)` (`tests/anka_staging.gd`, `tests/anka_scenes.gd`); `people/controller.gd` gained `feels()` beside `mood()` (`tests/anka_person_talk.gd`); `interface/journal.gd` gained `card_prepare` so mission cards replayed from the journal resolve dynamic rows (`tests/anka_journal.gd`, `tests/anka_story_host.gd`).
- Data-driven story tables & static checks (`tools/story/check.py`, `tests/story_check.py`: 3 clean settings, 68 fault cases): dynamic card rows (`{"standing": "<id>"}` and `{"first": [[conds, text], ...], "else": text}`), `missions.json` `notices`, `place.json` `wait` and `map`, `manifest.json` `languages`/`language_names`/`placeholders`/`moods`/`acts`, `people.json` `cast` `when`/`knows`, `choices.json`, and dialogue `mood`/`act` validated against `people/face.gd` and `people/gestures.gd`.
- Real dialogue animation, journal, touch and versioned saves: `cast.gd` drives `people/face.gd` moods/talking and `people/gestures.gd` acts per spoken line and ends them cleanly on hurry, skip and abort; `screens.gd` wires `interface/journal.gd` (missions, met people with standing, papers, lessons, map, `J` key, pause row, saved seen state) and `interface/touch.gd`; `saves.gd` adds v2 versioned saves, `v1 -> v2` migration, partial/junk field recovery, strict refusal of campaign-less or non-finite/truncated-position or future saves before touching live state, mid-conversation save refusal, and safe `continue`/`load`/`new` while any screen or cinema scene is open (including `presenting.cancel()` and abort cleanup from `cd3e8f82`).
- Second unlike proof (`tests/anka_story_host.gd`, wired into `tests/run.sh` `things`): winter glacier relay station in French and German, 3 people, 3 missions with a losable step and fallback, no opening hours, custom tracked-rover player (no walker), custom `calibrate` step kind, custom `battery_ok`/`drain`/`charge`, extra key/setting/menu page and per-frame hook, played through in every branch by `lab/walker.gd` (86 checks; 12 host faults + 4 `cd3e8f82` interruption faults each seen failing). `tests/starter.py` passes all 8 parts on the shrunk sample.
- Pictures looked at (36 Vulkan software renders via `tools/play/draw.py`, kept out of Git): both stories at `1280x720` and upright phone `390x844` with touch controls. Caught and fixed from pictures: lesson cards showing literal `{move}` (key action IDs were mistakenly added to `Loc._variables`), phone viewport scaling (`stretch/mode="disabled"`), lesson card overlapping top-right touch buttons, and 3-line German subtitles clipping at the bottom on upright phones.
- Frame cost (headless Godot 4.7.2 on Linux, 4 turns × 300 walk / 120 talk frames on the sample): walk `1,165–1,179 µs` before -> `1,274–1,424 µs` after; talk `576–640 µs` before -> `1,013–1,214 µs` after (cinema speakers now animate `Face` + `Gestures` every frame).
- Not judged: real phone/touch hardware, real gamepad hardware, browser/Web export, GPU frame timing (only headless CPU step time and Lavapipe software renders), real-place swap in *Veil* or *Novino*, or independent review.

Everything went into Atum World (`addons/anka_world/story/`, `tools/story/check.py`, small seams in `staging/cinema.gd`, `people/controller.gd`, `interface/journal.gd`, and `starter/story/`).
## Somebody on two wheels and long driving reins · 2 January 2027

Row 15 of `docs/BACKLOG.md`. Brought two-wheel riding for `people/controller.gd` and `people/actor.gd` (ported and generalised from Novino `8d5a8945`, `game/place/astride.gd`) together with a shared mount/dismount/ejection state machine, and added long driving reins for carts to `horses/reins.gd`.

- **Shared boarding (`people/boarding.gd`, `horses/rider.gd`)**: extracted the reversible, interruptible two-sided mount/dismount and ejection state machine (`IDLE/MOUNTING/RIDING/DISMOUNTING`, clear-spot picking with fallback, `tree_exiting` and vehicle-freed release, `eject(at, kick)`) into `people/boarding.gd`. `horses/rider.gd` now extends `people/boarding.gd` with its API and horse tests unchanged.
- **Somebody on two wheels (`people/astride.gd`, `people/seat.gd`, `people/controller.gd`, `person.gdshaderinc`, `performer_hair.gdshaderinc`)**:
  - Rider poses from `sheet.rider` (`hip`, `feet`, `grips`, `bar`, `lean`, `knees`) with hands closed round the bar turning with `car.gd`'s fork, leaned back and upright head; works with whole `vehicles/car.gd`, `streets/ride.gd` (connects `fell(at, kick)` automatically to `eject`), and light street copies (`set_frame(at, speed, sheet)`). Accepts `Controller` (setup or `spawn()`) and bare `Actor` (wrapped and restored on `give_back()`).
  - Data-driven road foot when slow (`sheet.rider.stand`: `side`, `out`, `speed`, `rate`, `lift`, or properties on `Astride`), lowering smoothly from board/peg to real `floor_at` ground height without sinking; short legs that cannot reach flat-footed from a high saddle stand on the ball of the foot (`Seat.lacks()`, `Seat.tiptoe()`, and separate ankle/foot/toe bases in `controller.gd` `_sit()`), keeping the toes within 5 mm of the road, the leg unstretched and the heel lifted.
  - Pillion passengers from `sheet.pillion` with cupped hands (`hand_shape = "cup"`) at the rider's hips, or closed grips round a grab rail when `sheet.pillion` gives `rail` / `grab`.
  - Reversible, interruptible step-through (scooter) and rear-of-saddle (motorcycle) mount/dismount (`Seat.climb()`), boxed-in dismount spot fallback, and clean release on ejection or freed bike/person.
  - Optional helmet (`set_helmet()`: procedural half-shell stand-in or game `Node3D`) on `Head` with `covered` and `shell` uniforms wired to `person.gdshaderinc` and `performer_hair.gdshaderinc` to press grown/strand hair under the shell.
- **Long driving reins (`horses/reins.gd`, `horses/horse.gd`, `horses/cart.gd`)**:
  - Passing `cart` (or `long_reins = true`) to `Reins` routes driving reins from each bit through the harness terret rings (`horse.terret(side)` at the collar/saddle pad or ox yoke) to the driver's palms with natural sag, moving with gait and shaft steering, clearing the animal's posed neck/back/croup (`horse.body_clearance()`) and the cart's front board (`cart.front_board()`), and putting the reins and terrets away when nobody drives.
  - `cart.gd` now supports hitching a team of two abreast (`hitch(left, right)` with central pole and `mounts` array), and `reins.gd` draws four driving straps (two outer + two inner coupling reins) through four terret rings for a pair.
- **Proof & measurements**:
  - `tests/anka_two_wheels.gd` (wired into `tests/run.sh` `things`): 12,125 checks across two invented vehicles (right-hand electric scooter on level ground and left-hand tall motorcycle with opposite road foot and grab rail on a slope) at 20, 60 and 144 Hz, plus light street copies, short-rider tiptoe (toes on road within 5 mm, heel up, leg unstretched), pillion hips and grab rails, reversible/interruptible boarding, boxed-in dismounts, `streets/ride.gd` `fell(at, kick)` and direct ejection, freed bike/person, helmet hair pressing, bare `Actor` borrow and stock `vinfast_evo200`. Worst measured errors: hip `0.00 mm`, palm-to-grip `5.58 mm`, sole-to-board `0.00 mm`, sole-to-ground `3.00 mm` (`0.00 mm` sink), largest per-step net jumps hip/hand/foot `79.5 / 236.2 / 283.5 mm` (at 20 Hz step-through swing).
  - `tests/anka_horses.gd`: 4,676 checks including long reins on a pony cart and an ox carriage at 20, 60 and 144 Hz (with low-hand body-clearance and high-splashboard clearance checks) and a pair team of two ponies. Worst rein endpoint error `0.000 mm`, zero hide or front-board cuts.
  - 13 hand-injected faults (`A1`–`A9`, `B1`–`B4`) each seen failing: fork turn ignored, foot never lowers, sole sinks into road, wrong foot side hardcoded, grab rail ignored, helmet hair not pressed, blocked dismount ignored, eject does not release, tiptoe disabled, long reins not put away, terrets skipped, body clearance disabled, front-board clearance disabled. Two (`A6` null shader parameter cast and `B3` normal-height hands clearing croup) were missed at first and caught after tightening the checks.
  - 19 Lavapipe pictures inspected from side, front and above (riding, foot down, tiptoe, passenger, halfway on, pony cart, ox cart and pair team). First pass exposed a high swinging leg clipping the torso during scooter boarding (`Seat.climb` now splits step-through vs rear-saddle swing), floating terrets, an abrupt rump-clearance shelf, edge-on top-view ribbons and a too-close cart front board; all fixed and re-verified visually.
  - Headless CPU cost on a shared Linux host (Godot 4.7.2, 4 alternating turns × 800 steps): `Seat.pose` baseline `217.6–288.3 µs/step`, `Astride` riding + helmet `264.8–366.8 µs/step`, `Astride` foot-down `296.0–362.2 µs/step`; `Reins` riding `104.7–157.3 µs/step`, long reins pony `284.1–391.4 µs/step`, ox `210.0–235.6 µs/step`, pair team `579.3–628.4 µs/step` (ranges include shared-host noise).
- **Deletable once games switch**: `addons/anka_world/people/player.gd` `"astride"` branch (lines 239–248), `_point()` (lines 281–282) and `_astride()` (lines 285–336); and Novino's `game/place/astride.gd`. `people/seated.gd`, `vehicles/scooter.gd` and `streets/ride.gd` carry no duplication and stay.
- **Unproven**: motion in a live interactive game on real hardware, Compatibility/WebGL rendering of the pressed-hair uniforms on a full skinned cast with `person.gdshaderinc`/`performer_hair.gdshaderinc`, real phone timing, and independent review.

All of it went into Atum World.
- Found while looking at it on a Mac with two real bikes, a pony cart and an ox carriage: somebody from `People.spawn()` was told to be seated on a horse or a cart and stood inside the animal, because such a figure has no rig yet. The two-wheeler gave it one, the horse did not. `people/boarding.gd` does it now for all of them (`tests/anka_horses.gd`, seen failing without it).
- Still wrong there, and being repaired: the rings of the long reins float above the shoulder without touching the harness, the rein turns a hard corner behind the ox's ring, and a horse in a cart still wears a riding saddle.
## Respect pursuit limits when loading · 2 January 2027

Went into Atum World. A save made with a higher star count could restore a level beyond the last patrol or fine the game defines. Pursuit now applies the same optional maximum to saved peaks as to new alerts. The gameplay test failed with a four-star save under a three-star limit, then passed on Godot 4.7.2 with that limit and with no limit. The save format is unchanged.

## Bring far walls and lighter bikes to the shared foundation · 2 January 2027

Atum World keeps the shared window tones for both near and far rooms, together with the optional far wall details, second set of guests and advance layout of shop names. The asset checks cover horses and the same 90,000 triangle limit for every bike. No new settings are required.

## What the review of the second round changed · 2 January 2027

- An older save could remember stops, facts and lessons from the game that was open. A line now starts clean when it reads a slot. An empty scene token cannot hold up the queue.
  A bad time in a save no longer costs the player the next errand, meeting or piece of news. A damaged list of people or rumours can take new entries again.
- A late skip could finish the same scene in a newly loaded game. Each showing of the queue now has its own callbacks. The story starter closes the old paper without opening the next card,
  brings both people back when a conversation is cut short, and resumes without scheduling the same reminder twice. It checks the campaign and the player's position before leaving the live game.
- A person who leaves the world frees the pipe, the horse or the other hand in a handshake. A rope that comes loose lets its climber fall to the ground.
  If the horse disappears, the rider can get down at once. If a subject or a film camera disappears, the player's camera carries on.
- A driver finishes placing the car before telling the game the turn is over. The game can move it again straight away, even when already in the right bay.
  Putting a bow away and taking it out again no longer loses the next arrow when it hits.
- Each fault seen first in a failing test. Headless Godot 4.7.2 on Linux, including both ways through the starter. Four turns of 600 pictures took 150–160 µs per walking camera step before
  and 149–151 after, 274–302 and 272–274 in a fight. Noise on a shared computer. No browser, phone or judgement of the motion here.

The fixes went into Atum World and its story starter.

## A journal for stories · 2 January 2027

Atum World gained [a journal](addons/anka_world/interface/README.md#the-journal), `interface/journal.gd`: a book that the player opens during a story, with missions, people, papers, a map and lessons. Row 8. Off until a game adds it.

- Read: Veil `b904774bf96641cd735c638a4bce5ddfb75e11d7`, `ui/book.gd`, `ui/lesson_page.gd` and `ui/portrait.gd`, and Novino `6d14387a3fd987d353d53ddd926ccd06e0af8bed`, `game/ui` and `game/place/story.gd`. Taken over as ideas from Veil: a list beside one thing, one of the two
  on a narrow screen, missions in the order now, open, done, the initials of somebody without a picture, papers that open as papers, a pin that leads to its mission. Novino has no book, but its story notes which papers were looked at and which moves were learnt: `found()` and `learnt()` read the same out of a line. Written anew, no names, words, colours or sizes of either.
- New against Veil: marks for what is new and a plain table that remembers what was seen; a list of any length, of which only the rows near the window exist (`long_list.gd`); ways that nobody went are never told; letters at 150 %; upright phones; gamepad, keys and two fingers on the map.
- `line.gd` is used as it is. It counts each step of an ended stop as done, also a way nobody took, so the journal listens and keeps its own record of what began.
- `screen.gd` got `lay_over()`, one screen over another, and `here()`, the tab that is open, out of the menu and the settings, which now use them. `chart.gd` can be the large map of a book: `bare`, `north`, `aside`, `larger`, `extent()`, `pin_at()`. Without them it is the small
  chart that it was. Quiet letters are now made readable on a row that has the light too: they had 4.48 to 1. `words.gd` has the English words and the tests French and Vietnamese ones.
- `tests/anka_journal.gd`, in a harbour with a handful of everything and a desert race with three hundred of each: 169,352 checks. 300 pages on five screens, with letters at 100 and 150 %: nothing lies over anything, is cut off or leaves the safe area, no target is under 48 points, no words under 4.5 to 1.
  Keys, gamepad, mouse, wheel, two fingers and a held stick in lists of three and three hundred.
- 36 faults put in by hand, each seen failing. Spoilers: a stop or a step told before its turn, every step of an ended stop told, the record not saved, no record and every way counted, `when` not asked or held without a line, papers that only wait, a tab without anything in it.
  Marks: gone at once, never gone, a change that is no news, a standing that is, unknown sections dropped, junk taken out of a save. Hands: a passing mouse that chooses, its own key that does not close it, a held key that does, back that leaves the book, a wheel that leaves the light behind or is pulled back,
  the end of a list missed, a row freed under a finger, a stick with nothing to move. Map: made with every page, looked at beyond its ground, not centred on its pin. Lists: all rows at once, measured too late, heights forgotten. Looks: tabs measured too early, all names without room, the notch not asked, buttons of 40
  points, "New" in a narrow row, quiet letters for a resting button only. Five went unseen at first, and the test was made better for each: it pointed at the row that was already chosen, asked only where a wheel ended, held a row that had the light as well, and moved the stick only on a narrow screen. The fifth found a
  check in the journal that `keys.gd` already makes, which is gone.
- Found by the test or the pictures in the first versions: tabs over each other, since words have no width before they are in the tree; End that stopped a few rows short; a list pulled back by the light after the wheel; rows that jumped when built anew; a fourth button of the map cut off on a phone; "New" that squeezed long names;
  `see_all()` that left all marks; everything read twice on opening, which took half of the time.
- 94 pictures of both games, drawn with OpenGL in software on Linux, each compared with the bare place. They are not in Git. Contact sheets were looked at: a calm sheet with the list at the left and one thing at the right, one of the two at a time on an upright phone and on a flat one at 150 %, names on the tabs as
  far as there is room, Vietnamese marks whole, pins with their letters over a dark and a light map.
- Cost, headless on a busy Linux computer: a book with 302 missions and 300 each of people, papers and lessons opens in 30 to 31 ms in a quiet minute and in up to 101 in a busy one, turns a section in 16 to 67 and costs 0.01 ms in a picture where nothing happens. No more than 40 rows exist.
- Not proven: no real phone, thumb, gamepad, browser or screen reader, nothing from right to left, no game plays with it yet, and nobody else has reviewed it.
- `lesson_card.gd` could not be used for the lessons: one width, one size of letters, and "Hide tips" on it. Veil can delete from `ui/book.gd` the lists, the leaves of missions, people and papers and their scrolling, and `ui/portrait.gd` once its faces are pictures. It keeps
  tracking, options, the search on the map, opening hours and how far somebody trusts the player, until a second game asks for them. Novino deletes nothing and gains a book.
## Far country, sea mist and far blocks: what the merge changed · 2 January 2027

Read again, tested with doubts first and looked at in both renderers before the three parts below came in:

- **The mist moved the clock of the clouds.** `sea_mist.follow()` advanced `rig.time`, which the game already does, so clouds flew at twice their speed. It is the game's clock alone now.
- **Houses stood on hills that are not drawn.** The far plane has cells of hundreds of metres, and a house stood by the height function between its corners: metres in the air or in the ground on hills of 60 m.
  `far_country.surface_height()` is the ground that is drawn, houses and trees stand on that, and a house on a slope goes down to its lowest corner.
- **A hole for the place's own ground** (`hole`), or the coarse hills come through it.
- **Far trees were floating diamonds** at 400 m. A crown is round now, comes down to the ground and has a shape of its own for each tree: 30 triangles for 12.
- **A block turned far too early.** Godot counts a visibility range from the middle of the box (measured in both renderers), so a house at the edge of a 64 m block turned at 65 m when 110 was asked for. Half the
  diagonal is added. Near houses are drawn that much longer.
- **Every copy of a house lit the same windows.** Each has its own now, and no window is half lit.

Found on the way: Godot's Compatibility renderer shows any sky without the last curve on a Mac ([lessons](LESSONS.md)). Nobody has looked at these parts in a browser, in motion or in a game.
Back into Atum World: all of it.

## Play tools: GDScript lint, screenless Vulkan pictures, fast engine checks, used-module export lists and offline mirrored stores · 2 January 2027

Moved the remaining build and test helpers from *Veil* (`b904774bf96641cd735c638a4bce5ddfb75e11d7`, `tools/workshop/{draw,suites,lint}.sh`), *Novino* (`6d14387a3fd987d353d53ddd926ccd06e0af8bed`, `tools/godot.sh`, `engine.py`, `tools/all.sh`) and *Mirasa* (`faf7e45da734d9dff939b1e64cf1e808d9247ad0`, `foundation/assets/fetch.py`) into `tools/play/`, working in both root-project repositories (as *Veil*) and `game/`-subfolder repositories (as *Novino*) without changing existing calls or lock files:

- **`tools/play/lint.py`**: checks every GDScript of a project with Godot 4.7.2's own `--headless --check-only` and high-signal GDScript warnings (`unassigned_variable`, `unassigned_variable_op_assign`, `unreachable_code`, `unreachable_pattern`, `standalone_expression`, `standalone_ternary`, `assert_always_false`, `confusable_identifier`, `confusable_local_usage`, `get_node_default_without_onready`, `onready_with_export`), in a temporary symlinked view so it never touches `project.godot` or runs autoloads, finishing a clean project in one Godot startup (`1.76 s` uncontended on an invented project). Skips `addons/` and enables `gdscript/warnings/exclude_addons=true` in games (`--include-addons` overrides). Evaluated **gdtoolkit** (MIT) and did not use it: its standalone Lark grammar lags behind Godot 4.x syntax and has no project context (`preload`, `extends`, `class_name`, engine APIs or Godot's type checker), whereas Godot 4.7.2 is already required.
- **`tools/play/draw.py`** (with `verify_views.py` `check_image`/`verify_folder` reuse and opt-in `"draw": true` rows in `check.py`): wraps Godot with `xvfb-run` and Lavapipe software Vulkan (`lvp_icd.json`) + `--audio-driver Dummy` on Linux when `DISPLAY` and `WAYLAND_DISPLAY` are unset, prints which graphics card drew, refuses speed/benchmark runs (`numbers.gd`, `*bench*.gd`, `--draw-speed`, `--benchmark`, `--speed`) on software rendering, and checks written pictures with `verify_views.py` so blank, flat or missing frames fail. On macOS it calls Godot directly. Tried on Linux without `DISPLAY` (`46.47 s` cached / `153.38 s` cold shader compile under host load on a 3D Forward+ scene) and inspected the rendered PNG.
- **`tools/play/engine.py`**:
  - `engine.py check [--engine CLONE] [--allow-deferred-assets]`: fast offline commit check (`334–529 ms` on ~669 pinned files) verifying the pinned engine copy is whole and unchanged, equal to or newer than `places.lock.json` (and optional `try.json` `"engine"`), and contains every `res://addons/anka_world/...` file referenced by the game's code. First-time `engine.py update` also detects root `project.godot` vs `game/project.godot`.
  - `engine.py modules [--exclude-filter | --json | --apply PRESET] [--extra MOD,...]`: traces static `preload`, `load`, `extends`, shader `#include`, `.tscn`/`.tres` and `project.godot` references transitively through `addons/anka_world/`, warns about runtime-assembled addon paths and dynamic `load(...)`, and emits or applies a Godot `exclude_filter`. Proved on an invented 3-module game (`camera`, `journey`, `spatial` + `matter.gd`/`matter.json`) in both layouts using Godot 4.7.2 `--export-pack Web` (27 PCK entries / 13 source files packed out of 664 addon files) and opening the `.pck` in an empty Godot project.
- **`tools/play/store.py`**: adds `--offline` (`ATUM_OFFLINE=1`), `--mirror` (`ATUM_STORE_MIRROR`, local folder or `https://` address) and `--cache` (`ATUM_STORE_CACHE`, default `~/.cache/atum/store`), reusing unpacked files and local cache offline with the same byte-size and SHA-256 verification, failing immediately on a tampered mirror or cache file, and naming every checked source when a pack is missing.

Verified in `tests/play_tools.py` (wired into `tests/run.sh` `light`), `tests/store.py`, `tests/starter.py` and `tests/circles.py`, with hand-injected faults each seen failing: changed engine file, older engine than `places.lock.json`, missing addon file referenced by game code, missing module in export list failing when opening the `.pck`, blank rendered picture rejected by `verify_views.py`, software speed measurement refused, wrong hash in local and `https://` mirror, script parse/type/warning errors, and addon warning ignored in a game. At the merge the linter was run over this repository and told 285 problems. 13 were worth a change and are changed (a value that is
given none at the start, a type taken from a Variant), the rest were a name used again further down in a function, which is no fault and is no longer asked for (`--warning
confusable_local_declaration` does), and the scripts that use a script with a fault, now told only when nothing else is. The repository is clean, 681 scripts in 5 s, and `tests/run.sh light` keeps it so. `tests/play_tools.py` passes on a Mac.
**Unproven:** real game switch in *Veil*, *Novino* and *Mirasa*. The hosted machine installs `xvfb` and `mesa-vulkan-drivers` for the part `light`, and the test skips drawing where they are missing.

What each game can delete after switching:
- *Veil*: `tools/workshop/lint.sh`, `tools/workshop/draw.sh`, and its hand-maintained `addons/anka_world/*` exclusions in `export_presets.cfg`.
- *Novino*: its root `engine.py` light-checkout wrapper (using `engine.py check --allow-deferred-assets`), keeping its local `tools/godot.sh` disk-space/lock guard.
- *Mirasa*: `foundation/assets/fetch.py` once its `manifest.json` assets move onto `store.json` + `tools/play/store.py --offline --mirror --cache`.
## A playable story game from one command (`starter/new.py --story`) · 2 January 2027

Added row 10 of the foundation backlog: `python3 starter/new.py my-game --story` (and `starter/new.py "Title" FOLDER --story`, keeping the existing place starter and its options unchanged) creates a complete, journal-free, playable story game from JSON data files plus one short glue script (`starter/story/game/main.gd`): title menu, courtyard walk, conversation (`Cinema.talk`), branching choice, marked spots, readable paper, mission card, second mission gated by choice and opening hours (17:00–22:00), end card, pause, settings with live key rebinding, saves that load, and English/Vietnamese with live language switching.

- **Given back to Atum World** (four small single-module seams, each tested):
  - `addons/anka_world/people/standin.gd`: rigged stand-in `People` library (`figure()`, `spawn()`, configurable height and garment colours, `Idle`/`Walk`/`Run`/`Sit` clips, attached `Face`) so story games start without private cast files or downloads (`tests/anka_standin.gd`).
  - `addons/anka_world/lighting/clock.gd`: monotonic `day`, `total_hours()` and `advance_hours()` for `journey/line.gd` and `regard/schedule.gd` (`tests/anka_lighting.gd`).
  - `addons/anka_world/journey/step_host.gd`: `"kind:<kind>"` fallback in `_handler_for()` so data-driven steps register once per kind (`tests/anka_campaign.gd`).
  - `addons/anka_world/interface/marks.gd`: optional `font` property matching `legend.gd` so marks draw Vietnamese and other scripts via `Look.PLAIN` (`tests/anka_story_shell.gd`).
- **Proof:** `tests/starter.py` and `starter/story/tests/story.gd` verify clean headless boot with zero error or leak lines, `tools/story/check.py --strict` (0 errors, 0 warnings), `lab/walker.gd` across both choice branches, opening hours and mid-run save/restore, EN/VI parity, glyph coverage and live switching, synthetic keyboard and gamepad input plus key rebinding, and five hand-injected faults (missing word, impossible step, unreachable spot, forgotten choice on save, mission opening outside hours).
- **Views:** 8 screenshots drawn on Mesa llvmpipe (`gl_compatibility` via `xvfb-run`) and inspected visually; caught and fixed back-to-back cinema speakers (switched `_cinema_actor` to `People.spawn()`), 1-character collapsed subtitle panel, lingering HUD hint under modal screens, and notice overlap under the short mission banner. Kept out of Git.

## Climbing and the bow: low walls, places without physics, many arrows · 2 January 2027

Read and looked at while merging row 16. Each was seen failing first (`tests/anka_climbing.gd`, now 569 checks, `tests/anka_bow.gd`, 168):

- At every wall lower than somebody hangs, 1.7 m and less, the body went through the floor: by 1.44 m at a wall of 0.5 m. They now
  stand on the floor, bend to the edge and push up. Somebody small could not climb down any wall, for want of room that they do not need.
- No arrow ever landed where the ground is not in the physics. It now sticks in the floors and meshes of `ground.gd`, also on a slope
  and at -430 m, and flies on under a bridge.
- Twelve arrows over 4,000 walls took 16 ms a step, since they shared one list of the walls nearby and threw it away for each other.
  Now 0.56 ms.
- How long a ladder is kept free was written by one climber's clock and read by another's. Somebody new waited 20 s for 0.05.
- Somebody idle kept the walls of the last district and climbed one that was gone.
- New: `walking/near.gd`, one definition of "the walls round about" and of what a line meets, instead of three copies in climbing,
  the bow and horses. A step of climbing in 4,001 walls fell from 114 to 18 us.
- Seen and left: at half of a pull-up the knee of somebody small goes up to 5 cm into the edge.

## Gestures for two: what a game would have met first · 2 January 2027

Read and looked at while merging row 12a. Each was seen failing first (`tests/anka_gestures_two.gd`):

- Two people right under the root of the tree could do nothing together: the parent had to be a `Node3D`, and a window is none.
  The pictures found it, the tests all had a room.
- Somebody who walked away while the other came closer was pulled back for up to 4.5 s, at 0.8 instead of 1.4 m/s. Now they are
  let go within 0.3 s. After a walk that nobody finished both kept staring at each other.
- A thing that changed hands or was caught turned at once, by up to half a turn in one picture, and lost its size. It now keeps
  both and comes to lie in the new hand within 0.28 s. The hand changes after the arms are posed: before, the thing was for one
  step where the arm hangs at rest.
- `Controller.hold()` forgot how a game had laid the thing in the hand. It and `lays()` keep that, and a hand that gave its thing
  to the other one no longer grips air. New: `grasp(hand)`, the palm with the way it is turned.
- A second gesture began under a thing in flight and left it hanging at 1.25 m. Now `start()` answers `busy`.
- Left open: two pairs with the same person, things in the way between the two, walls and ceilings in the way of a throw.

## The same keys under the fingers · 2 January 2027

Atum World gained [controls for the fingers](addons/anka_world/interface/README.md#fingers), `interface/touch.gd`: a stick, a picture to look about with and buttons that change with what goes on, made out of a game's own
`keys.gd`. Touch half of row 34.

- Read: Veil `b904774bf96641cd735c638a4bce5ddfb75e11d7`, `ui/touch.gd`, `ui/touch_icons.gd`, `tests/game_touch.gd` and the phone notes in `docs/WEB.md`. Taken over as ideas: a finger owns what it touched first, also over another
  button; a finger that holds a button turns the view; running over the rim; a touch whose end the browser lost; asking for the notch again after a turn; fewer buttons when there is less to do. Written anew, since Veil's reads its game
  in some hundred places. Its colours, places and numbers stayed there.
- New against Veil: one table for all devices, a stick that never covers a button, a double tap and a hold, left-handed, letters at 150 %, words that stay readable however much shows through, upright phones, and the end of a lost finger told
  apart from a lifted one.
- `keys.gd` knows `"touch"` as a third device. Only with the node: then Godot's mouse out of a finger no longer counts as a mouse button. `screen.gd` gives its size of a point and its notch to others (`point`, `cut_off`), `settings.gd` has four
  rows more with `{"touch": touch}`, `words.gd` their words, and the tests French and Vietnamese ones.
- `tests/anka_touch.gd`: 2,384 checks in two invented games. Every button in every state at three sizes acts once and is long enough for a game that only asks. Fourteen ways to lose four held actions leave none. 672 layouts on eight screens,
  both hands, three sizes and two sizes of letters: nothing overlaps or leaves the safe area, the smallest target is 46 points.
- 26 faults put in by hand, each seen failing: a cancelled touch taken for a lifted one, an opened screen, a lost focus, a turned screen, a lost end, a button that goes away, a removed layer, another device and a tree that stands still not noticed;
  the end told only in its own state; Godot's mouse counted as a mouse, or let through to the game; a first finger that presses what nobody saw; a tap too quick for a game that asks; a second finger not counted; a third tap as a double tap; a rim
  without slack; a view turned by pixels; a stick that walks on landing; the notch not asked; buttons too close or too small; a stick under other buttons; plates too clear; a drawing for every move; measuring when nothing changed.
  Six of them went unseen at first. Two needed the other invented game, two another way to put them in, and two a better test.
- Found by the test in the first version: a third tap was a double tap again, and a game that had changed its state never heard the end of a press.
- 70 pictures of both games in every state, at rest and in use, on two phones, an upright one, a dense one and a tablet, drawn with OpenGL in software on Linux, each after a forced draw and compared with the bare place. They are not in Git.
  Contact sheets of the phones, the upright phone and the tablet were looked at: words can be read on sand and at night, nothing lies over anything, left-handed is a mirror of right-handed. Seen and mended: Vietnamese marks touched the icon over them.
- Not proven: no real phone, no real thumb, no browser, no iOS, no screen reader. The time of a step was measured on a busy Linux computer and not on a phone. Nobody has reviewed it yet.
- Veil can switch once its actions are rows of `keys.gd` (row 7). Then it deletes from `ui/touch.gd` (857 lines) the fingers, the stick, `SPOTS` and the five tables of states, the notch and the size, `_layout`, `_hit`, `_send`, `_release` and all drawing, and
  `ui/touch_icons.gd` once its pictures are paths in `Look.icons`, with the touch words and `side` of `game/controls.gd`. It keeps, until somebody else wants them: help with aiming, the quick swipe that dodges, running on without a thumb, the
  second stick, vibration, moving the buttons about, the sheet with more tools and the gestures on its book. Buttons that can be moved are the next thing to bring here, since a second game will ask for them.
## Two-person gestures and shared everyday gesture rows · 2 January 2027

Atum World gained the shared everyday/prop gesture rows and synchronized two-person gesture host for row 12a, drawn from Novino `main` (`6d14387a3fd987d353d53ddd926ccd06e0af8bed`, `game/place/gestures.gd` and `game/place/actor.gd`) with no game names, places or story. Everything new is off or `NAN` by default so callers who do not use it get bone-for-bone identical output.

- **Shared rows and controller hooks (`addons/anka_world/people/gestures.gd`, `controller.gd`):**
  - Added Novino's rows (`arms_crossed`, `laugh`, `hold_phone`, `phone_call`, `stool`, `chair`, `lean`, `handshake`, `fist_bump`, `give`, `take`, `toss`, `catch`) plus a new rhythmic two-hand `clap` row. `Play.add(rows)` stays the way for a game to register its own one-person or paired gestures.
  - Added opt-in caller-supplied geometry on `People.Controller` (`table_at`, `wall_at`, `wall_gap`, all `NAN` by default beside `sits_at`), `"carries": true` support so carried gestures (such as a tray) persist while walking even with indefinite holds, `holding()`, `release()` (detach without freeing) and `is_seated()`.
- **Two-person gesture host (`addons/anka_world/gestures/pair.gd`):**
  - Drives `handshake`, `fist_bump`, `give`/`take`, `toss`/`catch` and custom `"pair"` rows on one shared clock.
  - Solves the meeting point live from both post-lean shoulder positions via exact closed-form sphere-intersection projection, pushes points clear of both torso boxes, settles residual palm offset after `Wrists.limit()`, and supports stepping closer or refusing with a reason (`too_far`, `out_of_reach`, `hands_busy`, `not_facing`, `unknown_gesture`, `same_person`, `no_thing`).
  - Handles left- and right-handed pairs (all four combinations), seated partners (staying seated while standing partner approaches), one-handed carrying (auto-selecting the free hand; refusing two-handed carry), atomic single-step ownership transfer in `give`/`take`, real ballistic gravity throws in `toss`/`catch` with catcher gaze tracking, and gentle interruption recovery (walk off, hit, scene takeover, freed) where mid-flight objects fall to the ground instead of hanging in air.
- **Proof (`tests/anka_gestures_two.gd`, wired into `tests/run.sh`, Godot 4.7.2 on Linux):**
  - **Bone-for-bone parity vs Novino `6d14387a`:** all 13 copied gesture rows compared over 1,560 steps at 60 Hz (780 steps per size across fixture sizes 0.8 and 1.1, 98,280 bone checks): max position difference `0.000000 mm`, max basis column difference `0.000000`.
  - **Two-person checks across two unlike settings** (raised turned courtyard with 10% slope + 0.16 m step at three height differences; turned terrace with all four handedness combos, seated partner, carried objects and custom `"test_toast"` via `add()`), plus interruptions at every tenth (`0.1..0.9`, walk/hit/scene, 27 cases) and 20/60/144 Hz: max palm separation `1.493 mm` (< 10 mm), max bone step `0.0851 m`, max wrist angles `59.4° / 28.3° / 33.9°` (within `68° / 30° / 42°`), `0` chest penetrations, `0` ownership errors.
  - **11 hand-injected faults all seen failing:** offset partner hand (`Bone jump 0.0964 m`), ignoring short partner reach sphere (`Palms missed 95.133 mm`), dropping object into neither hand on transfer (`holders=0`), near-zero gravity toss (`did not finish`), catcher ignoring flying object (`end_y=-0.035`), mid-flight object hanging in air on interruption (`53 errs`), snapping arm on interruption (`Gentle end jumped 0.6747 m`), moving seated partner during approach (`172 errs`), bypassing vertical reach refusal (`3 errs`), ignoring `carries: true` while walking (`2 errs`), ignoring caller `table_at` (`dy=0.0000`).
  - **Headless cost on shared Linux host** (4 alternating turns × 1,200 ticks at 60 Hz, two 1.0-scale fixture bodies): idle pair `531.8–651.9 µs/step`, active handshake pair `1,151.7–1,809.9 µs/step`, `pair.step()` alone `554.4–775.5 µs/step` (noisy shared host).
  - **Pictures inspected (Compatibility/llvmpipe via `RenderingServer.force_draw(false)`, kept out of Git):** side and front walking-distance views of short-vs-tall handshake across a 0.16 m step, tall standing giving a red box to short seated on a 0.34 m stool, toss mid-flight with catcher tracking the arc, clap from the front, and low-wall lean from the side (first render caught low-wall hands dipping into the wall front edge; raised onto the top surface with outward-forward fingers and re-verified visually).
- **What Novino can delete after switching:** the 13 copied rows (`arms_crossed`, `laugh`, `hold_phone`, `phone_call`, `stool`, `chair`, `lean`, `handshake`, `fist_bump`, `give`, `take`, `toss`, `catch`) and table playback boilerplate from `game/place/gestures.gd` (keeping only Novino's story/meal/prop rows registered through `Gestures.add(rows)`), plus manual pair timing/drop-and-hold beats in `game/place/scenes.gd` once cutscenes drive `gestures/pair.gd`.
- **Unproven:** real game cast rigs and cloth/garment clearance, Forward+ renders on real GPU hardware, M2/phone timing, live motion inspection at 60 fps, obstacle avoidance during approach, and independent review.
## Climbing, ladders, rope and bow · 2 January 2027

What went into Atum World (row 16, generalised from `anka-ventures-labs/veil` `main` commit `b904774bf96641cd735c638a4bce5ddfb75e11d7` — `game/player/player.gd` mantle/ladder/rope, `game/player/rope.gd`, `game/watch/climbs.gd`, `game/player/bow.gd`, `game/watch/bolts.gd`, `people/person.gd` rung alignment — with no game, place, faction or currency names and `walking/vault.gd` kept unchanged for jumps and low obstacles):

- `addons/anka_world/walking/climb.gd`: hold discovery (ledges, wall tops, declared ladders with any rung spacing and lean, pipes, and ropes) across `walking/ground.gd` `blocks` (spatial 18 m near-cache for 4,000+ walls), Godot 3D physics (`space` with collision exceptions), and declared holds at any elevation (`-400 m`, `0 m`, `+2000 m`). Plain numeric input, explicit refusal reasons (`too_high`, `too_low`, `too_steep`, `blocked_overhead`, `no_room`, `low_stamina`, `occupied`, `cooldown`, `forbidden`, `can_climb`), low-headroom crouch mantles (`ended_crouched`), top and bottom ladder entry, smooth reversal on mid-pull-up / mid-climb-down cancellation, safe wall-clear drop, and `people/controller.gd` `person.seat` contacts placing hands and feet on the actual hold.
- `addons/anka_world/walking/rope.gd`: upward grappling-hook throw (`WHIRLING -> FLYING -> ANCHORED`) and downward rappel anchor discovery (overhead swing clearance, eaves, landing room, mid-span rope clearance), plus fixed/free-hanging ropes with catenary sag from length (`sqrt(3/8 * (L^2 - d^2))`), pendulum swing, live curve queries for hand contact, and procedural 3D rope + 3-claw iron hook visuals.
- `addons/anka_world/weapons/bow.gd` and `addons/anka_world/weapons/sheets/recurve_bow.json`: hand bow (`nock`, `begin_draw`, full-draw sway and `hold_stamina` tiring, `loose`, `let_down`, `cancel`) and crossbow winding/raising (`wind`, `raise`, `loose`, `cancel` on existing `sheets/crossbow.json`), reusing `weapons/flight.gd` directly with no second projectile integrator. Published recurve arrow ballistics with sources (`450 gr` at `58.0 m/s`, `G1 BC 0.0485` matching `Cd*A = 1.6e-4 m^2`), flexed 3D bow/string/arrow rig, `archer_pose()` contacts for `person.seat` where bow hand, draw hand, string nock and arrow nock meet, between-ends wall and torso checks, sticky arrows that ride moving bodies or `ground.blocks` walls, and pickup (`nearby_arrows`, `pick_up`).

Verified in `tests/anka_climbing.gd` (417 checks) and `tests/anka_bow.gd` (130 checks), both wired into `tests/run.sh` part `things`, plus `tests/circles.py` and `tests/weapon_roster.py`:
- Two unlike contexts: a stone house courtyard (`ground.blocks` only: ledges, low headroom, overhangs, leaning ladder across 0.22/0.29/0.38 m rung spacings on both `Fixture.SIZES [0.8, 1.1]`, drainpipe, occupancy/cooldown, climb-down) and a `-400 m` / `+2000 m` cliff & mountain ridge (physics-only walls with player collision exception, grappling rope throw/sag/swing, thin-air crossbow and `ground.blocks` targets), at 20, 60 and 144 Hz including full-speed (`6 m/s`) entry and mid-action cancellation.
- Independent bone contact errors: ladder hand/foot `10.25 / 0.00 mm`, ledge hand `0.54 mm`, rope hand `0.75 mm`, bow hand `2.06 mm`, draw-hand/string/arrow `1.08 mm`.
- Faults seen failing before fix or by hand injection (4 caught on first run: short-figure wide-rung reach, roof hiding low-headroom ledge, `climb_down` probing below floor, reversed archery stance clipping chest; plus 9/9 hand-injected faults caught: crossbow `require_raised`, ignored player collision exception, `-8 m` absolute floor clamp, 4,000-wall full scan at `9,481 us`, skipped arrow wall guard, skipped shimmy wall guard, 6 cm climbing hand detach, 6 cm draw-hand detach, and full-speed approach snap).
- Rendered and inspected 8 Forward+ stills on Apple M2 with `tests/person_fixture.gd` figures (ladder side/back, ledge hang, mid pull-up, rope climb, bow brace, bow full draw side/back + stuck arrow). Visual inspection caught and fixed two issues before final capture: pull-up shins clipping the wall edge (now hands press the top edge while legs stay clear outside the wall) and a high chicken-wing draw elbow (now level behind the arrow shaft, with draw-hand error dropping from `4.22` to `1.08 mm`).
- Measured headless M2 CPU cost (Godot 4.7.2, 6 alternating turns): `Climb` shimmy `9.7–11.0 us/step` (1 wall) and `92.6–112.6 us/step` (4,001 walls); ladder + `people/controller.gd` pose `81.3–127.9 us/step`; swinging `Rope` `45.7–48.0 us/step`; `Bow` + `Flight` arrow `52.9–57.8 us/step` (1 wall) and `66.6–70.4 us/step` (4,001 walls).
- **What Veil can delete once switched:** `game/player/rope.gd`, the mantle/ladder/rope discovery, climbing state and occupancy/cooldown boilerplate in `game/player/player.gd` and `game/watch/climbs.gd`, and the bolt flight/wind/drop/pickup state machine in `game/player/bow.gd` and `game/watch/bolts.gd` (replacing Veil's custom bolt integrator with `weapons/bow.gd` over `weapons/flight.gd`). **What stays in Veil:** watchtower/story rules (`only_by_ladder`, mission/lesson gates, `city_lesson.return_line`), thrown-knife combat/takedowns (`reach.gd`), guard AI climbing decisions (`guard.gd`), inventory/shop/noise/damage hooks, and key bindings.
## Far fields, tree lines and villages to the horizon · 2 January 2027

What went into Atum World (backlog row 21, second half; built from `anka-ventures-labs/novino` commit
`6d14387a3fd987d353d53ddd926ccd06e0af8bed`, `game/place/delta.gdshader`, `village.gdshader`,
`rim.gdshader` and `around()`/`villages()` in `ground.gd`, generalised with zero game, place or
story names):

- `addons/anka_world/landscape/far_country.gd`, `fields.gdshader`, `villages.gdshader`,
  `far_trees.gdshader` and `horizon_rim.gdshader`: draws the far countryside beyond a mapped town
  or road out to the horizon in **at most 4 draw calls** — warped crop parcels with configurable
  palettes/shares, farm tracks and reflective water ditches (plus optional unloaded town-plan
  pass-through via `paving/lies.gdshaderinc`, guarded by `anka_finite`/`anka_bounded`), far villages
  from rules and/or open-data `centres`/`records` with configurable roof/wall palettes, facade
  window grids and warm night glow (`set_night()`), far tree lines and village shelterbelts from
  rules and/or open-data `lines`/`points` (`far_trees.gdshader`), and an eye-following horizon haze
  band (`horizon_rim.gdshader`, `follow(eye)`).
- Generalisations and fixes over the source:
  - Replaces hardcoded `y = 0` ground/village/rim elevation with configurable `ground_y` and
    optional `height_fn(x, z)` terrain displacement with analytic slope normals; fixes horizon rim
    placement to span `ground_y .. eye.y` (instead of `0 .. eye.y`).
  - Replaces hardcoded `1660 × 1300` exclusion box with arbitrary `exclude: Array[Rect2]`.
  - Adds the missing 1-draw-call tree-line/shelterbelt layer and night window glow, and fixes
    backwards `smoothstep` calls in `delta.gdshader` to pass `tests/shader_names.py`.
- Verified in `tests/anka_far_country.gd` (105 checks, wired into `tests/run.sh` `country`): flat
  low wet river plain (`ground_y = -6.5`, two exclusion rects, open-data + rule clusters/lines) vs
  rolling elevated dry-grain upland (`ground_y = +50`, `height_fn` hills, zero water ditches),
  outward crown mesh winding, `Simple.turned()` compatibility, 72-village stress test (18,361 houses
  + 3,436 trees in 4 draw calls, 55.7–105.3 ms one-time build), and 4/4 hand-injected faults caught
  before revert (`hardcoded_rim_y_zero`, `ignore_exclude_rects`, `hardcoded_house_y_zero`,
  `flat_upland_normals`), plus `tests/circles.py`, `tests/shader_names.py`, `tests/shader_places.py`
  and `tests/shader_pictures.py`.
- Rendered and inspected 4 fixed countryside views (`tests/anka_far_country_views.gd`) in both
  Forward+ (GTX 1650) and Compatibility (Mesa llvmpipe): river plain day & night (8,249 houses +
  1,660 trees, 4 draws, 122,462 tris) and rolling upland day high & low (2,910 houses + 951 trees,
  4 draws, 53,724 tris). Parcels, ditches, villages, night windows, tree lines and horizon haze
  matched cleanly; at ~400 m in low view the 12-triangle tree domes read as visibly faceted low-poly
  diamonds (documented limit for views closer than ~300 m).
- What *Novino* can delete once switched: `game/place/delta.gdshader`, `game/place/village.gdshader`,
  `game/place/rim.gdshader`, and `around()` / `villages()` in `game/place/ground.gd` (keeping its
  parcel/village palette numbers in `data/surfaces.json` and town land/drift textures).

## Coastal sea mist / marine layer · 2 January 2027

What went into Atum World (backlog row 21, first half; built from `minhnkn22/wanderlust` commit
`84ced6236f32e9b784f48015bc184134d1222f51`, `places/bixby/game/story/pacific_light.gd` and
`pacific_veil.gdshader`, generalised with zero game, place or story names):

- `addons/anka_world/weather/sea_mist.gd` and `addons/anka_world/weather/sea_mist.gdshader`:
  full-screen 4-step depth-aware marine layer lying over the sea and reaching ashore with height
  (`base`, `top`), thickness (or WMO/Koschmieder `visibility`), `wind`, `reach` and solar `hour`
  as direct settings (`tell_local()`), plus optional geographic coastline + climate stations mode
  (`read_coast()`, `shore_at()`, `reading()`, `tell()`, `follow()`, `settle()`, supporting both
  `sea_side: "right"` and `"left"`). Documented with published sources (Koschmieder 1924 / WMO
  Meteorological Optical Range, USGS Torregrosa et al. 2016, Clemesha et al. 2016) in
  `addons/anka_world/weather/README.md`.
- Fixes and integration over the source:
  - Composes **with** `lighting/light_rig.gd` and `weather/` instead of beside them: never
    overwrites `rig.cover` (rain/overcast stays intact), combines `base_haze` by union and
    `terrain_sun_access` multiplicatively, and shades the bank with `anka_overcast`,
    `anka_overcast_light` and `anka_distance()` so sea mist turns overcast grey in rain and
    blends into scene fog.
  - Fixes Compatibility (WebGL 2) sky depth detection (`raw_depth >= 0.99999` vs Forward+
    `<= 0.00001`), removes hardcoded latitude `36°` (uses the coastline's mean latitude) and
    hardcoded `sea = 0.9` (defaults to `sea_level = 0.0`), and clamps downward sea rays only when
    the eye is above `sea_level`.
- Verified in `tests/anka_sea_mist.gd` (89 checks, wired into `tests/run.sh` `picture`): cold
  high-latitude west coast at dawn vs warm southern-hemisphere east coast at noon, direct settings
  mode, 1,200-step diurnal middle continuity, overcast/rain composition, `Simple.turned()`
  Compatibility adaptation, `veiled = false` cheap fallback, 1,000-point coastline cost
  (0.59–0.82 ms/reading, 12 h drive sky LUT updates 573 vs 572 clear), and 4/4 hand-injected faults
  caught before revert (`clobber_rig_cover`, `hardcoded_ref_lat_36`, `hardcoded_sea_09`,
  `compat_sky_depth_bug`), plus `tests/circles.py`, `tests/shader_names.py` and
  `tests/shader_pictures.py`.
- Rendered and inspected 4 fixed coastal views (`tests/anka_sea_mist_views.gd`) in both Forward+
  (GTX 1650) and Compatibility (Mesa llvmpipe): clear dawn reference, dense dawn sea mist rolling
  ashore past three headlands/lighthouses, warm noon lifted offshore stratus bank, and overcast
  rain composed with sea mist. Mist shapes, depth occlusion and overcast tint matched across both
  renderers (raw Compatibility without `display/simple_files.gd` is darker and higher-contrast, as
  expected for linear shaders before browser sRGB conversion).
- What *Wanderlust* can delete once switched: `places/bixby/game/story/pacific_light.gd` and
  `places/bixby/game/story/pacific_veil.gdshader` (keeping its California coastline/stations data
  in `places/bixby/game/data/story/pacific_light.json`, cloud deck assets and story wiring).

## Far merged blocks of authored kit houses · 2 January 2027

What went into Atum World (backlog row 23, built from `anka-ventures-labs/veil` `main` commit
`b904774bf96641cd735c638a4bce5ddfb75e11d7`, `city/kit/plain.py` and `world/city.gd`, generalised with
zero game, place or story names):

- `tools/houses/far_blocks.py`: offline baker turning authored kit buildings (`.glb` with `mesh`/`solid`
  nodes, `RealMesh` geometry or declarative recipes) into a compact gzip-packed `plain.bin` (14 float32
  per vertex: position, normal, UV, UV2 surface/window channel, linear RGB + baked sky occlusion) and
  `plain.json` index. Drops thin solids (`min_solid_dim`), culls interior faces and computes baked sky
  occlusion via 40 Fibonacci hemisphere rays, probes the near mesh inward (9 samples per face, skipping
  glass) for wall/roof linear colours, and cuts axis-aligned window openings directly out of each facade
  polygon (exact 2D Sutherland-Hodgman polygon clipping, zero coplanar overlap / zero z-fighting).
  Uses `embreex` when available and falls back automatically to pure NumPy raycasting. Generalises
  `ground_y` (default `None` instead of Veil's hardcoded `-0.1`).
- `addons/anka_world/architecture/blocks.gd` and `addons/anka_world/architecture/blocks.gdshader`:
  runtime block merger and single-surface shader (3 samplers total with `environment/field.gd` and
  `lighting/light_rig.gd`, cut-in windows with deterministic warm night emission). Merges buildings into
  one `ArrayMesh` / draw call per `block_size` cell (or 1 draw call total when `block_size <= 0`),
  transforms normals by the inverse-transpose for non-uniform `stretch`/`scale`, flips winding
  automatically on negative scale, keeps tall landmarks near via `tall_limit`, wires pop-free
  `visibility_parent` + `VISIBILITY_RANGE_FADE_DEPENDENCIES` cross-fades via `attach_near()`, and
  scales switch distance via `zoom()`.
- Verified in `tests/far_blocks.py` (53 checks: dense low town at `base_y=-18.5`, tall towers at
  `base_y=+42.0`, L-shaped courtyard occlusion, GLB round-trip, `embreex`/NumPy parity, determinism,
  5/5 hand-injected faults caught before revert) and `tests/anka_far_blocks.gd` (91 checks: both
  contexts, landmark exclusion, stretched normals, mirrored winding, `attach_near`/`zoom`, 2,400-building
  stress test, 4/4 hand-injected GDScript faults caught before revert), wired into `tests/run.sh`
  (`things`), plus `tests/anka_architecture.gd`, `tests/circles.py`, `tests/shader_names.py` and
  `tests/shader_pictures.py`.
- Rendered and inspected 6 fixed views in both Forward+ (GTX 1650) and Compatibility (Mesa llvmpipe):
  near left vs far right in low town (day & night) and towers (day), and live `visibility_parent`
  switch at 45 m / 60 m / 75 m. Outlines, roofs, facade colours and cut-in windows matched cleanly with
  no z-fighting or popping; ground shadows end when far blocks (`cast_shadow=OFF`) take over inside
  the shadow range (documented in `addons/anka_world/architecture/README.md`).
- Measured cost on shared Linux (Godot 4.7.2): offline bake ~91 ms/form (`embreex`) or ~133 ms/form
  (NumPy), 5 forms = 16.2 KB gzipped; 2,400 buildings across 64 blocks = 64 draw calls, 259,200 tris,
  728.8 ms one-time build.
- What *Veil* can delete once switched: `city/kit/plain.py` and the `_plainly` / `_form` / `_plain`
  block-merging loader in `world/city.gd` (keeping Veil's own building catalogue, `looks.py` material
  table and city layout data).

## Turning round and parking: asked for at speed, broken down, and at each stop · 2 January 2027

Read while merging rows 24 and 26. Each was seen failing first (`tests/anka_manoeuvre.gd`, now 90 checks):

- A car asked at 54 km/h to turn round or to park stood still in one picture. Now it brakes as by hand and begins when it stands.
  A key pressed meanwhile ends it, and `manoeuvre_finished` is said once.
- A car that had broken down went on with its manoeuvre.
- At the end of each move the car came in at 2 to 4 km/h and stood at once, the harder the fewer pictures a second. It now
  brakes for where the step ends, and the turn takes 9.5 to 9.7 s at 20, 60 and 144 Hz (8.9 to 9.3 before).
- Found by the whole suite, not by the tests of the module: `walking/ground.gd` had got a `_surface()` of its own, and so had
  `streets/footing.gd`, which extends it. Venues no longer compiled. A private name in a class that others extend is not private.

## Horses: getting off at a gallop, low country, big places, reins round the neck · 2 January 2027

Read and looked at while merging row 15. Each was seen failing first (`tests/anka_horses.gd`, now 553 checks):

- Who got off at a gallop was dragged 13 m through the air to where the horse had been. Veil reins in first, and that had been
  left behind. Now the horse is held until the rider is down (`mount.halt`).
- Getting off looked for walls in `ground.blocks` only. With walls of the physics world one got off inside them.
- Below -9 m every jump ended in a reset: a height of Veil's map. Now 40 m under the last firm footing. After `put()` a
  reset no longer goes back to the place before.
- Every step asked every wall of the ground: 236 ms in a district of 4,000. Now only those nearby: 0.4 to 1.7 ms with the
  horse, against 0.2 to 1.4 ms in an empty field on the same busy M2.
- Live reins ran straight through the neck, beside the reins of the model. The test measured their two ends. Now there is one
  pair, it follows the line of the model, and the test cuts it against the skinned hide in all gaits of four kinds.
## Narrow-road turnarounds, bay parking and ground under shoes from any mesh · 2 January 2027

What went into Atum World (built from `minhnkn22/wanderlust` commit `84ced6236f32e9b784f48015bc184134d1222f51`, generalised with no game, place or car names, and old callers unchanged):

- `addons/anka_world/vehicles/manoeuvre.gd` (with an opt-in seam in `streets/driver.gd`: `turn_round()`, `park_in_bay()`, `leave_bay()`, `manoeuvring()` and `corridor()` reporting in `driver.seen()`): low-speed turnarounds in as many moves as road width, wheelbase, axle places, overhangs and steering angle require, plus perpendicular, angled and parallel bay entry/exit. Integrates circular chords about the caller's `rear_axle` with zero rear-wheel lateral scrub (`< 0.5 mm`/step) and Ackermann front wheel angles, combines fast analytic connectors with time-budgeted binary-heap Hybrid A* (adaptive bisected arc steps up to walls), works on both driving sides and on slopes (4-wheel surface projection plus downhill speed/braking adjustment), yields to dynamic blockers with replanning, exposes swept corridor poses so approaching traffic yields, cancels immediately on manual player input, and gives up cleanly (`no_room` / `blocked` / `timeout`) when there is no room.
- `addons/anka_world/walking/surface.gd`, joined into `walking/ground.gd` (`add_mesh()`, `add_faces()`, `add_node()`, `move_mesh()`, `remove_mesh()`, `clear_meshes()`, `surface_at()`, `sole_at()`, `normal_at()`, `kind_at()`) and inherited by `streets/footing.gd`: returns height, outward normal and surface kind from one or many meshes alongside legacy rectangle `floors` as one unified ground definition. Uses Godot's C++ BVH `TriangleMesh` (benchmarked against chunked `TriangleMesh`, XZ-bucketed `Geometry3D.ray_intersects_triangle` and GDScript 2D barycentric on 20,000 triangles) with a 16 m XZ coarse AABB grid for > 4 meshes, slope filtering (`min_up`), transparent-surface skipping, multi-storey vertical windowing, shoe-length joint bridging (`sole_at`), and O(1) `move_mesh()`. Documents when physics rays are the better choice in `walking/README.md`.

Verified post-merge in `tests/anka_manoeuvre.gd` (61 checks, `skipped=0`, 8/8 hand-injected faults caught), `tests/anka_parking.gd` (83 checks), `tests/anka_footing.gd` (273 checks, `skipped=0`, 8/8 hand-injected faults caught), `tests/walking.py` + `tests/anka_walking.gd` and `tests/circles.py`. Measured on this shared Linux host (Godot 4.7.2 headless): narrow 5 m turnaround planning 1.95–11.96 ms (median 2.55–5.16 ms), execution 10.7–58.3 µs/step (median 12.9–22.2 µs); 200 foot queries/frame (100 people × 2 feet) on 20,000 triangles + 20 slab meshes 1.13–6.64 ms (median 1.60–1.82 ms, 8.0–9.1 µs/foot under shared load; raw `TriangleMesh` 0.42–0.45 ms quiet), with zero allocation/regression for rectangle-only `Ground`.

Stays in *Wanderlust* (and any game): vehicle spec sheets, parking-lot stall layouts and scene wiring, material-to-kind tables, and route-specific build-time baked footing if still desired for web startup before meshes load; *Wanderlust* can delete its bespoke turnaround/bay logic in `godot/malibu/motor.gd` / `recovery.gd` and its custom mesh-ray footing builders in `godot/footing.gd` and `godot/malibu/soil.gd` once switched.

## Signs on the line of a road · 2 January 2027

Read while merging `tools/streets/furniture.py`. Each was seen failing first (`tests/street_furniture.py`):

- Maps put STOP, GIVE WAY and speed on the line of the road, where both directions are as near. The sign went to either, so it
  could turn its back on the drivers it is for. Now `direction` decides, and without it the nearest end of a lane.
- A junction that the map has signed got a derived GIVE WAY beside it, and a street with a mapped limit a second one.
- Each try of a spot counted as a dropped thing, also when the next spot was free. Now one thing is dropped once or not at all.

## The camera after a scene and after a slow picture · 2 January 2027

Read while merging `camera/view.gd`, each seen failing before it was mended (`tests/anka_camera.gd`, 111 checks):

- A game that opens with a scene had no camera place in the picture after it, and no smoothing of height from then on.
- A player whom a scene put more than 4 m away got a cut of 5 m and not the smooth way back.
- One slow picture at 137 km/h counted as a jump to another place: the lens went from 72.5 to 66 degrees in one picture.

## Pictures of screens that show the screen · 2 January 2027

`tests/anka_screens.gd -- --pictures` saved black, empty and half faded pictures without a word: macOS does not draw
a window that is covered or on a display that sleeps, while the game runs on. It now forces a draw for each picture,
waits by the clock for a screen to fade in, compares each picture with the place behind it and fails when nothing was
added. Seen failing with the screens hidden by hand (6 of 6). All 126 drawn again on an M2 and looked at.
Stays in the test: nothing a game runs changed.

## Horses and riding · 2 January 2027

Atum World gained the shared horses and riding module ([addons/anka_world/horses](addons/anka_world/horses/README.md)),
stock CC BY 4.0 animals ([assets/horses/stock](assets/horses/stock/README.md)) and asset builder
([tools/horses](tools/horses/README.md)) for row 15 of the backlog. A game supplies plain numbers
(`go`, `turn`, `spur`, `walk_only`) and optional `walking/ground.gd` or 3D physics terrain; the module
handles procedural gaits, pinned-hoof IK, coats, tack, slope grading, fence jumping and refusal, wall
sliding, cliff/deep-water guards, optional tiring, `people/seat.gd` rider contacts with two-sided
mount/dismount and mid-mount cancellation, live reins, hitched carts (`cart.gd`) and road companies (`troop.gd`).

- Sources ported from Veil `main` commit `b904774bf96641cd735c638a4bce5ddfb75e11d7` (`animals/`,
  `animals/make/`, `people/ride.gd`, `game/riding/`). Both Objaverse base meshes (`horse` by
  DinoReplicas and `ox` by felipepresenza) verified `CC-BY-4.0` directly from source GLB headers and
  recorded in `SOURCES.md` and `assets/horses/stock/CREDITS.md`.
- Driven on the same 600-step path against Veil's original `horse.gd` across all 5 kinds (`pony`,
  `courier`, `war`, `mule`, `ox`, 117,000 bone checks): worst horse-frame bone position difference
  `0.000000 mm`, worst basis difference `0.000000`.
- `tests/anka_horses.gd` (499 checks, wired into `tests/run.sh` `things`): covers all 5 kinds and `-Z`
  facing, gait footfall orders, 3D physics ramp/wall, two unlike contexts (narrow stony pass with
  steps, walls, 0.85 m fence, 2.2 m refusal wall and 4.25 m cliff drop; open sloping beach at gallop
  with deep water and tiring on/off) at 20, 60 and 144 Hz, independent bone checks (worst rider
  hip/hand/foot `0.01/0.01/0.01 mm`, worst bearing hoof slide `0.87 mm`, worst rein endpoint `0.000 mm`),
  two-sided mount/dismount, mid-mount cancel, boxed-in dismount fallback, `audio/bank.gd` hoof hook,
  `cart.gd` and 3-horse `troop.gd`.
- Seven faults injected by hand and seen failing before revert: sliding bearing hooves (`23.3–177.5 mm`),
  disabled wall collision (passed through 2.2 m wall), disabled cliff/water guard (fell off cliff),
  6 cm rider hand offset (`60.0 mm` caught independently of `rider.pose()`), snapped mid-mount cancel
  (`0.530 m` hip / `1.129 m` limb jump), 5 cm bit detach (`50.0 mm`), and missing `reset_feet()` after
  teleport (`116–124 mm` rider hand error).
- Inspected 17 rendered views in both Forward+ and Compatibility (standing, walk, trot, gallop from
  side/front/behind, all 5 kinds, mid-mount, cart). Visual inspection caught and fixed two bugs:
  `_process` double-stepping after `add_child` (fixed with `auto_step = false`) and sideways leg stretch
  on small teleports (fixed with `reset_feet()` and `_last_origin` jump reset). Observed limits: stock
  tack still includes baked resting neck reins beside live `Reins`, and stock `mule` keeps its saddle in
  a cart.
- Headless M2 cost (Godot 4.7.2, 8 alternating turns): close (LOD 0 + rider + reins) `0.222–0.265 ms/step`
  quiet (`0.579–1.009 ms/step` under host load); far (LOD 2 + throttled rider) `0.119–0.157 ms/step`
  quiet (`0.278–0.448 ms/step` under load). Added repo size: 122 KB engine, 230 KB builder, 7.13 MB stock
  assets.
- Stables, ownership, prices, quests, dialogue, camera and Veil-specific road/folk spawning stay in Veil.
  Full `tools/horses/build.py` regeneration (`embreex`, `fast_simplification`), real-time motion video,
  mobile/WebGL cost, and independent review remain unproven here.

## A person on a moving seat · 2 January 2027

Atum World gained the engine half of [slice 5](docs/plans/one-person.md#slice-5-seats).
A host supplies a `seat()` and may pose bones in `perform(dt)` before wrist limits and the face.
[Seat.pose](addons/anka_world/people/seat.gd) takes a rider or passenger sheet, the already sprung
machine and the local fork transform. A host with wrist and ankle targets can supply them directly.
The same skeleton, player and limb solvers serve both. Only a partial weight needs both poses.

- Sources read on main, Novino `6d14387a3fd987d353d53ddd926ccd06e0af8bed` (`game/place/astride.gd`)
  and Veil `b904774bf96641cd735c638a4bce5ddfb75e11d7` (`people/ride.gd` and `people/person.gd`).
  Compared Novino's original `_sit` through the face step against the shared step on the same
  fixture controller and solvers. No helmet, clothes, wind or foot on the road. Same clocks and
  seed 1341321469, 600 ticks per size at 60 Hz with yaw, pitch, 0.3 rad bank and ±0.7 rad fork.
  All 75,600 figure-relative bone positions within 0.063 mm, worst at the left little finger.
  Largest basis column difference 0.000739. The shared step applies the head before the hands.
- Godot 4.7.2 on M2. In Forward+ and Compatibility, 14 moments on the taller body from both
  sides and behind. Of 42 pairs per renderer, 20 and 12 respectively matched pixel for pixel.
  Largest Godot image metric mean difference 0.000215 and 0.000333. In the views inspected,
  the rider banks with the seat, shoes stay over the board and hands follow the bar. The rigid
  boxes show little of the back bend and cannot show finger wrap or garment clearance.
- One seated body, headless, old/new/new/old twice, 200 warmup then 2,400 ticks each run.
  Mean step before 0.159–0.208 ms, after 0.162–0.240 ms. The new path includes the callback and
  sheet conversion. Paired means increased by 0.003–0.032 ms. Two earlier rounds without separate
  warmup per run were noisier (0.160–0.333 and 0.194–0.776 ms). Equal cost remains unproven.
- Picture, unchanged walk, gestures and module checks passed. Two sizes, turned parent, sprung
  scooter lock to lock and high saddle, with hips and ankles within 0.001 mm and palms or wrists
  within 8.51 mm. The first invented bar (42 cm wide, 27 cm ahead of hips) missed by 29.3 mm
  on the taller body at lock, also on the original solver. The test fits a 46 cm bar 35 cm ahead.
  Reversing halfway and going all the way back held at 20, 60 and 144 Hz. The pose at draw time
  matched the return from the step. Removing a provider restored both feet on the next tick.
- Faults inserted and removed. Double suspension missed a hand by 74.7 mm, local answers missed
  an ankle by 7.06 m and ground planting by 751 mm. Missing bank gave a vertical dot of 0.955.
  Asking twice failed all 484 call counts. Snapping to the seat jumped 678 mm. Keeping its frame
  slid a shoe 12.3 mm. Late performance bent a wrist sideways 127°. A displaced passenger grip
  missed by 112 mm.
- Novino still owns the loan, helmet, clothes and foot on the road. Replace its solve after the pin
  and compare the two rider views there. Row 15 supplies saddle points, reins and the path on and off.
  No game build, real rider, phone or WebGL measurement, live motion judgment or independent review here.

## One step for a person on foot · 2 January 2027

Atum World gained the engine half of [slice 4](docs/plans/one-person.md#slice-4-the-step).
`People.figure` supplies a still library actor. Give it and fitted clips to `People.Controller.setup`,
move the −Z root and call `step(dt)` once. On return the bones are final. Visitors still run themselves.
The gesture table moved beside wrists, with the previous path inheriting it. The only new input to
`feet.step` is the optional `joining` share after a crowd change.

- Godot 4.7.2, M2. Compared against Novino `6d14387a3fd987d353d53ddd926ccd06e0af8bed`
  with its original actor, feet, wrists and gestures. A minimal wardrobe figure wrapped the mannequin.
  A clip provider supplied the fixture library with a walk copy for the required, unused run.
  Seed 1341321469, 600 steps at 60 Hz per size, walk, quarter turn, stand, look, wave, hold,
  talk and point. All 75,600 figure-relative bone positions and bases matched exactly.
- Front and side at 16 moments on the taller mannequin, neutral material and game shoe shadows hidden.
  Old and new pixels matched in Forward+ and in Compatibility. The feet alternated, the body turned
  through profile and the raised right hand rocked and came down. The clip has no arm swing.
- Headless CPU cost for one talking figure, with shoe shadows on both via a temporary game subclass,
  two old/new/new/old rounds of 2,400 steps each run after warmup. Before 0.175–0.300 ms per step,
  after 0.180–0.280 ms. Both drifted up together. No clear difference.
- `tests/anka_person_walk.gd` on sizes 0.8 and 1.1 at 20, 60 and 144 Hz under a turned parent.
  Flat and 4% uphill, 12 m in ten seconds, 9.958–10.031 strides, max bearing slide 0.271 mm.
  At all 24 phases the first step after `goes_on` stayed within 11.429 mm of a separately sampled
  distant clip. Peak slide over the next 0.2 s was 1.713 mm. The complete pose at `skeleton_updated`
  equalled the pose on return, with palm error below 0.001 mm. Picture, gestures and module checks passed.
- Faults injected and removed. Two steps per tick produced 11.802–13.730 strides. Moving late missed
  the first walk tick at all rates. Dropping the half turn gave a toe dot of −0.956. Omitting pose
  reset bent the back by 0.243–1.765 rad. Ignoring the incoming phase missed by up to 635 mm.
  Blending whole leg poses failed 133 handoffs. A late contact solver changed bones even when the
  palm stayed put. Returning the wrist missed the palm by 68–88 mm. Solving with poses off and
  leaving a held sit frozen after release also failed.
- The game still owns its wardrobe, clips, shoe shadows, words and caller migration. Compare again
  after release seven for the tray and table changes. No game build, private assets, actual crowd swap,
  phone/WebGL timing or independent review here.
## One multi-mode camera and opt-in night face light · 2 January 2027

`addons/anka_world/camera/` now holds a single data-driven camera rig (`view.gd`) and an opt-in night face light (`face_light.gd`), adapted from *Veil* (`b904774bf96641cd735c638a4bce5ddfb75e11d7`, `game/player/view.gd` and `people/v25/camera.gd`) and *Novino* (`6d14387a3fd987d353d53ddd926ccd06e0af8bed`, `game/place/shoulder.gd` and `game/place/faces.gd`), with zero game names, places or people, zero dependencies outside `camera/` (`tests/circles.py`: `camera needs nobody`), and all existing `boom.gd`, `shoulder.gd` and `sight.gd` callers untouched:

- `addons/anka_world/camera/view.gd`:
  - **Modes as data:** built-in `"walk"`, `"fight"`, `"ride"`, `"drive"`, `"aim"` and `"talk"` specs plus `add_mode()` / `mode_spec()` / `set_mode()`. Critically damped mode parameters (`distance`, `height`, `side`, `fov`, `down`, `eye_lift`, `tilt` and `arm_tilt` limits) transition smoothly without cuts, pitch snaps or FOV jumps, including when interrupted halfway.
  - **Fighting (`"fight"`):** weighted focus between player and 1 or several opponents, oblique yaw scoring for silhouette separation, wall clearance and keeping all nearby foes in front of the lens, plus projected-point distance/FOV adaptation so player and multiple opponents stay framed even in narrow streets.
  - **Riding and driving (`"ride"`, `"drive"`):** trails behind moving mounts/vehicles with heading-rate feedforward plus `turn_lead` so the camera looks into the turn rather than lagging behind it, widens distance/FOV gently with speed, and filters slope.
  - **Aiming (`"aim"`):** over either shoulder (`set_shoulder()` / `swap_shoulder()`), probing shoulder offset inward via `_aim_shoulder_clearance()` so the aim ray (`aim_origin`, `aim_direction`, `aim_distance`) clears near corner walls instead of crossing them.
  - **Talking (`"talk"`):** smooth handover into `staging/cinema.gd` (`Cinema.talk()` and scripted scenes, preserving internal shot cuts) and seamless take-back via wall-clamped cylindrical orbit interpolation (`_orbit_lerp`) so front-to-back returns arc around the player instead of passing through them; also supports standalone speaker framing without `cinema`.
  - **Walls, ground, crowds, stairs and moving decks:** uses existing `camera/boom.gd` through a zero-allocation `_Clearance` adapter combining `sight.gd`/callables, ground height, bystander body/head exclusion and opponent eye exclusion, with hard non-penetration, bounded `wall_grace` (`0.08 s`) and gentle `boom.let_out`. Critically damped vertical focus smooths discrete stair risers; horizontal anchoring and `platform_velocity.y * dt` vertical advance eliminate lag and jitter on moving decks.
  - **Input, `interface/keys.gd` and comfort:** per-device rates/multipliers for mouse, stick (`turn_from_keys()` reading `keys.way()` and `keys.stick_deadzone` via duck-typing) and touch, FOV turn scaling, `invert_x`/`invert_y`, and `manual_hold` so the player's hand always wins over auto-turns. `shake_scale`, `sway_scale` and `fov_scale` (`0..1`) scale shake/jolt/knock (including optional `fighting/eye.gd` `eye_fx` and `weapons/jolt.gd` `jolt_xform`), walk bob/turn roll, and FOV changes down to zero. Closed-form springs plus `MAX_SUBSTEP = 1/60 s` keep 20, 60 and 144 Hz aligned. Reads `subject.eyes()` and `-Z` facing (`docs/plans/one-person.md`).
- `addons/anka_world/camera/face_light.gd`: opt-in `Node3D` (`enabled := false` by default) placing one weak shadowless short-throw `OmniLight3D` (`throw_range := 3.2 m`, `max_energy := 0.48`) on an isolated light layer (`1 << 21`) with `mark(node, on)` so only marked speaker faces take the light at night and walls/streets take none.
- Considered and left out (documented in `addons/anka_world/camera/README.md`): Godot `SpringArm3D`, `Tween`, `CameraAttributes`, and MIT **Phantom Camera** (`ramokz/phantom-camera`).

Checked headlessly in `tests/anka_camera.gd` (96 checks, wired into `tests/run.sh`) across two unlike invented settings — a narrow walled street with 1v1/1v3 swordfights, corner aiming, stairs, bystanders and a `Cinema.talk` conversation; and an open coast with hills, rider, car, moving ferry deck and custom `"lookout"` mode — alongside `tests/anka_craft.gd`, `tests/anka_staging.gd`, `tests/anka_scenes.gd`, `tests/anka_keys.gd` and `tests/circles.py`. All 14 hand-injected faults failed (straight-line cinema return, hard pitch clamp, instant distance cut, disabled aim near-wall clearance, disabled fight framing, inverted turn lead, auto-turn overriding manual input, ignored `fov_scale`, ignored `sway_scale`, disabled wall-grace pull-in, disabled bystander exclusion, disabled moving-deck compensation, Euler lerp frame-rate drift, and face light enabled by default). Headless cost on the shared Linux host (4 alternating turns × 600 steps at 60 Hz): baseline `shoulder.eye()` `135–197 µs/frame` vs `view.step()` walk `274–595 µs/frame` and 1v3 crowded fight `515–1,058 µs/frame`. **Unproven:** nobody has watched it in rendered motion or tested mouse/stick/touch feel on real hardware.

Stays in *Veil* and *Novino*: *Veil*'s rifle/scope/first-person arms glue, screen-space shockwave shader pass, takedown closeup, title overlook and `veil_part` prop parting; *Novino*'s player wardrobe/actor dressing and shadow-only mesh wiring. Once switched, *Veil* can delete the third-person follow, brawl framing, riding pullback, shoulder aiming, standalone talk, input turn/invert/comfort plumbing and `_night_fill` from `game/player/view.gd` and `people/v25/camera.gd`; *Novino* can delete `game/place/faces.gd` and replace its `Shoulder` camera plumbing in `game/place/shoulder.gd` with `camera/view.gd`.
## Street furniture and road signs for any country · 2 January 2027

Moved general street-furniture placement, procedural sign atlas rendering and runtime MultiMesh drawing from *Wanderlust* (`feat/ocean-park`, `6834201bf4`) into Atum World with country rules as data:

- `addons/anka_world/streets/furniture_standards/{vn,us,gb}.json`: data-driven country rule files for Vietnam (QCVN 41:2024/BGTVT, right-hand, km/h), the United States (FHWA MUTCD 11th Edition, right-hand, mph) and the United Kingdom (TSRGD 2016 / DfT Traffic Signs Manual, left-hand, mph), each number tagged `published`, `estimated` or `stand-in` with its source.
- `tools/streets/signs.py` and `tools/streets/furniture.py`: reads OSM/Overture `map.osm` plus built `town.json`/`network.json`/`levels.bin`/`walls.bin`, places mapped furniture (`"source": "map"`), derives missing rule-mandated items (`"source": "derived"`: minor-junction give-way/stop, post-junction speed limits, one-way exit no-entry, crossing signs, street nameplates, bus stop poles/plaques, street lighting, hydrants, benches, bins, drainage), enforces clear lanes (`envelope.Way`), crossings/ramps, driveways, doors, minimum pedestrian width, no overlaps and unobstructed driver sightlines, counts and names every drop, and packs procedural signs into one lossless WebP atlas (`signs.bin`) using bundled SIL OFL 1.1 fonts (`assets/finish/common/fonts/`) or stroke-letter fallback.
- `addons/anka_world/streets/furniture.gd` (with `Kit.hydrant`, LHT `arm_side` on `Kit.signal_post`, style-aware `Kit.post`, and `Spread.lay` `from_dist`/`block_side`/`slot_map`): one near mesh and one low-poly far silhouette mesh per kind in block MultiMeshes, single sign atlas (`plate.gdshader`), night lamp pools (`lamps.gd`), exact `footing` solids matching drawn obstacles, and opt-in breakaway knock-over via existing `roadside/furniture.gd` and `blow.gd`.
- Tested in `tests/street_furniture.py` and `tests/anka_street_furniture.gd` (wired into `tests/run.sh`, plus `tests/circles.py`) on a dense right-hand old quarter (`vn`) and a wide left-hand boulevard with driveways (`gb`), plus `us` sign rules and 9 hand-injected faults seen failing. Verified visually in Metal Forward+ at walking height by day across VN, GB and US (catching and fixing an `oswald` `.notdef` ASCII subset bug and `GIVE WAY` inverted-triangle text margin). Cost on an invented 4x4 town (529 items, 84 signs, Apple M2): build `697–807 ms`, `+65` draw calls (`111 -> 176`), `+1.5–1.9 MB` VRAM, `+3.2–3.6 MB` static RAM.
- Stays in places (*Wanderlust* / *Novino*): bespoke site hoardings, tower cranes, bus depots, beach huts/loungers and sports-court layouts until a second place shares them.

## Somebody who is hit may face -Z · 2 January 2027

- `reacting/body.gd` takes the front of its character as a last argument, `Vector3.BACK` unless said. It decides two things: which way a walker turns, and whether the clip plays forwards. Old callers change nothing.
- `tests/anka_reacting.gd` walks, pushes over and gets up both of its bodies with either front, and reads the drawn toes. Three faults seen failing: the turn left out (toes at -1.00), the direction of the clip left out (clip at -1.00), the model not turned under the character (toes at -0.99). Headless only. Novino's fighters turn with its next pin.
## Feet, wrists, words, faces and everyday gestures · 2 January 2027

Moved the engine halves of slices 2 and 3 of [One person for all games](docs/plans/one-person.md) from
*Novino* (`6d14387a`) into Atum World, with zero game names, places, cast names or spoken languages in
shared code:

- `people/feet.gd` and `people/wrists.gd`: copied from *Novino* with only comment references updated.
- `people/words.gd`: turns sound rows into deterministic mouth shapes, brow lift and head nod at any
  moment `t`, separated from language spelling rules by a `reader(text)` callable and `pace` parameter.
- `people/face.gd`: replaces parent/grandparent lookups with plain `says` and `talking` fields, makes
  `near` (8 m) and `seen` (22 m) configurable settings, supports both bone-based (`LIDS`) and
  shape-based (`LID_SHAPES`) eyelids, and skips mood shapes absent from a mesh.
- `gestures/play.gd`: moves key playback and the 10 everyday gestures (`talk_a`, `talk_b`, `talk_c`,
  `nod`, `shake_head`, `shrug`, `point`, `hands_up`, `sit_kerb`, `wave`) in source order and names,
  and adds `add(rows)` (warning and preserving the existing entry on duplicate ids).
- Parity against the *Novino* `6d14387a` originals on both made-up body sizes (0.8 and 1.1): largest
  difference was `0.000000000000` m and `0.000000000000` basis across 75,600 bone checks (600 steps of
  walk, kerb, turn, stand, wrist reach/shape/limit), `0.000000000000` across 400 speech moments (200 in
  each language), `0.000000000000` across 240 face ticks, and `0.000000000000` across 4,835 gesture
  pose key checks.
- Checked in `tests/anka_person_contacts.gd` and `tests/anka_person_talk.gd` (wired into `tests/run.sh`,
  plus `tests/circles.py`) across both sizes and two invented languages (`Kora` and `Veln`), at 20, 60
  and 144 Hz. All 7 plan faults were injected by hand and seen failing: person transform instead of
  figure (−0.0720 m / −0.0900 m backward shift at kerb edge), `feet.step()` before clip (0.1388–0.2547 m
  slide and 0.1509 m kerb penetration), skipped `reset()` after jump (0.2105 m / 0.1258 m hip lag and
  0.46–0.48 m stranded feet), swapped elbow sides (elbow X inverted to ∓0.8187), speech line advanced
  twice per tick (mouth delta up to 0.9000 at 1.2 s), broken gesture keeping weight (weight 1.0000 and
  hands 0.5787 m / 0.7950 m off idle after 0.5 s), and duplicate `add()` without warning.
- Stays in *Novino*: Vietnamese and English text readers, cast name list, and story/prop/stall/fight/two-person
  gestures (until a second game needs the same language pack or gesture set). Unproven here: game-side
  *Novino* switch/pin, release-seven `heel`/`TRAY`/`HIGHER` additions, phone/WebGL frame timing, and
  visual motion inspection.

## One visitor facing −Z · 2 January 2027

Atum World gained `People.spawn(look)` and a two-size test mannequin with Godot humanoid bones.
Close visitors keep the same front as their distant selves. Their +Z figure turns once under the new
root and plays in place. `person(look)` and visitors using older libraries keep the previous behaviour.
Sitting and boarding remain outside the new root because the actor can move itself when it leaves a seat.

- Godot 4.7.2 on an M2, sizes 0.8 and 1.1, under a raised, turned parent. One visible body and one block
  through loading, a ten-second turn and idle, hiding, eviction and return. Leaving the old turn on the
  root gave −0.997394 for each heel-to-toe direction against forward. Allowing the figure to walk moved it
  0.449997 m off its root. Removing knee flexion failed the walk check. The second stand-in caught
  visitors ignoring `spawn`. All faults removed.
- Front and side views of the mannequin at size 1.1 matched byte for byte before and after in both
  Forward+ and Compatibility. Headless frame time for one idle visitor, 1,200 frames per run in
  old/new/new/old order, ranged from 74–90 µs before and 82–84 µs after. No clear difference.
- No private collection, game pin, phone measurement or in-game motion review. The game-side test
  changes wait for the next pin as described in [the plan](docs/plans/one-person.md#slice-1-one-visitor).
## Places as packages (`place.package.json` and `tools/play/place.py`) · 2 January 2027

Places can now live in their own lightweight Git repositories (text data in Git, heavy built binaries in `store.py` packs, `CREDITS.md`, no storyline) and be mounted read-only into any number of games under `res://places/<id>/`, replacing ad-hoc unpacking into `game/data/`:

- `tools/play/engine.py`: extracts shared Git pinning helpers (`normalize_repo`, `reader`, `check_ancestor`, `read_tree` batched via `git cat-file --batch`, `scan_files`, `diff_files`) while staying self-contained for standalone `<game>/engine.py` copies.
- `tools/play/place.py`: `take`, `check`, `drop`, `list` over `place.package.json` (format 1) and `places.lock.json` (version 1). Uses `engine.py` for commit/origin/tree pinning and minimum Atum World ancestry checks (`atum.lock.json`), and `store.py` for verified pack downloads/unpacking. Mounts files read-only (`0444`/`0555`) inside writable directories (`0755`) — measured in Godot 4.7.2 so `--import` writes local `.import`/`.uid` sidecars and `.godot/imported/` cache with zero errors while `check` catches changed, missing, extra (including orphan `.import`), and symlinked files. Idempotent on repeat `take`, stages beside the target and rolls back atomically on failed downloads or interruptions, and refuses path escapes, symlinks, and overwriting unmanaged game directories.
- Naming decision: the package manifest is named `place.package.json` rather than `place.json` so it never collides with `starter/place/game/data/place.json` (town geography/finish config read by `starter/`, `tools/streets/build.py` and `tools/finish/dress.py`) or Node's `package.json`.
- `addons/anka_world/place.gd`: small zero-dependency loose helper (`root`, `path`, `manifest`, `merge`, `load_data`) for layering a game's own JSON overrides (locked doors, cast placement) over read-only `res://places/<id>/` data via RFC 7396 JSON Merge Patch without mutating base files.
- Exports: `tools/play/package_mac.py` now targets named presets (`macOS`, `Web`), adds `--check PRESET [--notices FILE]` for Web export preflight and combined `NOTICES.txt` generation, and tracks custom `credits` paths declared in mounted `place.package.json` files; `starter/place/game/export_presets.cfg` adds `places/*.bin,places/*.txt`; `tools/play/web/{pack,serve}.mjs` handle `.txt` notices cleanly.
- Docs: added format reference, measured Godot 4.7.2 import notes, "how to take a place" and "how to make a place package from an existing game" to [tools/play/README.md](tools/play/README.md), and a row in [PLAYBOOK.md](PLAYBOOK.md).

Checked in `tests/place.py` (wired into `tests/run.sh` `light` beside `store.py` and `starter.py`) across two unlike invented places (one with `store.py` packs + scene/texture/data, one text-only) in two unlike invented games at two different commits, plus real Godot 4.7.2 `--import`, `place.gd` overlays, real Mac `.app` export (`package_mac.py`), real Web export (`tools/play/web/{pack,publish}.mjs`), and four hand-injected faults (changed file, broken download, path with `..`, wrong engine) each confirmed failing.

Stays in each game: its `places.lock.json`, game-specific overlay JSON files, and story/mission/cast content.

## The road goes on without a line · 2 January 2027

Somebody drove Wanderlust's coast until the computer that serves it stopped, and stood before bare ground 5 km on: a road that comes in pieces was fetched only 3 km ahead.

- `later.keep_ahead(paths)` [fetches what lies further on](addons/anka_world/onward/README.md#files-that-come-later) into the browser's store while nobody waits for anything, and `road.files_ahead(id, step, count)` names it. It takes none of the game's memory, never goes before what is wanted now and rests ten seconds when there is no line. In `tests/anka_browser.gd` and `tests/anka_profile_drive.gd`.
- `chart.show_place()` takes the time of day for the map's lower right corner. In `tests/anka_panels.gd`.

Stays in Wanderlust: how far ahead, which road follows at the end of one, and the words for somebody who waits.

## Two stops in a browser · 2 January 2027

Wanderlust played its new build in a browser before the release, and it stopped after nine seconds. Both faults are in no headless test of a game, since there nothing is turned for the simple renderer or put away:

- A pack that is put away once all in it is read no longer stops the game when somebody asks for one of its pictures again. Whoever holds the picture has it, and its file is not looked for. Hedges that grow later did so. In `tests/anka_pictures.gd`.
- A shader with its `render_mode` in one half of an `#if` gets the functions for the browser's colours behind the `#endif`. The dark at the foot of cars, posts and trunks did not compile there, and there was none. In `tests/anka_browser.gd`.
## Somebody at arm's length · 2 January 2027

`people/performer.gd` [draws a person who holds up at a metre and a half](addons/anka_world/people/PERFORMER.md), in Forward+ and in a browser: a pictured face that blinks, looks and speaks, hair of single strips, woven clothes that take a dye. `people/player_close.gd` lays one over `player.gd`, which goes on doing all the work. `tools/people/performer.py` makes the packs. Wanderlust has them as the host, as the traveller and at a café.

- Trees and scrub read pictures again that a build has packed for the graphics card. That had been lost in a merge, and Wanderlust stood without plants.
- `ride.restore()` opens the car anew since it can carry more than one. The [streets README](addons/anka_world/streets/README.md) says what that takes away. Wanderlust crashed on its dash.
- A ride that begins without models can dress its fleet later again. Its fleet did not know the traffic then, so no car was drawn on Wanderlust's highway. In `tests/anka_ride.gd`.
- No head comes with the engine, and none may be added here. `tools/people/made_up.gd` writes people of balls, and `tests/anka_performer.gd` checks everything on them.
- On an M2 at 1080p in the browser's renderer one person costs 1.8 ms at 1.5 m and 0.3 ms at 12 m. From three metres on `standing.gd` and `seated.gd` remain the cheaper choice.

## A speed of one's own, a way on foot, and panels put away · 1 January 2027

Wanderlust's players asked to set a cruising speed, to be shown the way on foot, and to put parts of the screen away. What any place can use is here now. All of it is off until a game asks for it:

- `driver.cruise` [holds a speed of one's own](addons/anka_world/streets/README.md) whatever the signs say, and still slows for bends and stops for lights and others. Cars ahead go along. `network.bends()` is the pace of a bend without the sign. On an invented country road of 6 km a trip took 348 s by the signs of 20 m/s, 556 s at 12 and 171 s at 60, with at most 18.5 m/s in a bend of 90 m and 3.3 m/s² of braking. In `tests/anka_cruise.gd`.
- `walking/footpath.gd` [finds a way on foot](addons/anka_world/walking/README.md#without-a-grid) over any ground, without a grid made beforehand, and `walking/arrows.gd` lays arrowheads along it. Checked up a stair to a second storey and round a slanted wall in a yard 700 m from the origin, in `tests/anka_footpath.gd`.
- `interface/tuck.gd` puts any panel away to a tab on the edge of the screen. Its button lies across the panel's corner: inside, it covered words in Wanderlust. `card.gd` without a count keeps some room below its last line. `chart.show_route()` changes the way on the small map and leaves its ground, and `pace.gd` marks the speed that the car holds. In `tests/anka_tuck.gd`.

- `player.gd` can [dress a figure in other colours](addons/anka_world/people/PLAYER.md#other-colours): skin, hair and clothes, with the folds and the shading of the scan, for no more shaders or draws. `spin` turns it on the spot, and `glow()` lights it from one side without a lamp. In `tests/anka_looks.gd`.
- An independent review found eight faults in these before any game had them. A car at 60 m/s ran over somebody who stood in the road, since it looked only 3.5 s ahead. Cars that went along hurried the next ones for ever, all round a ring. A goal just behind the beginning of a lane was passed by up to 283 m, a bay taken with a drop from 45 to 16 m/s in one picture, and both were older faults that speed made worse: without a speed of its own a car passed such a goal by 13 m. A lower speed made everybody brake at the limit on short lanes. A panel that was away lost its tab. Cars in a ring stayed in memory after their town, in every game. The last call of a long way on foot asked the ground 820 questions. Each has a check now in `anka_cruise`, `anka_tuck` or `anka_footpath`: the car stops 3.7 m short of somebody at 69 m/s, brakes at no more than 3.5 m/s² for a lower speed or a bay, and no step of a way asks more than 17 questions.
- `tools/play/web/serve.mjs` names films, styles and fonts as what they are, and hands out [a part of a file](tools/play/README.md) when a browser asks for one. Without that Safari plays no film at all, and others cannot jump in one. In `tests/page.mjs`.

Veil has arrows of its own, over a grid that is baked for its city. They stay there. Stays in Wanderlust: the keys, what is the next thing to do, and who walks by themselves.

## Campaign, controls and web export review · 2 January 2027

These fixes went into Atum World.

- A repeatable reward gets a fresh token after a save, including saves from before the counter was stored. A newly current stop plays its start beat before a step that is already ready. Removing an interaction target wakes the waiting step, and a dead callback can no longer claim the nearest prompt.
- Rebinding, resetting or loading controls keeps all four walking keys and D-pad directions usable. A guard reports a catch once per sustained hold.
- The story walker checks the alternative that actually fired, the final blocking presentation and delayed results across saves. The checker intersects hour conditions and lets deadlines fire outside opening hours.
- Web packs keep pieces in numerical order past 99. Repacking a lean export stops before deleting its only files. Downloads keep a complete chunk across a disconnect and stop retrying a repeated short response.

## The shader check reads `res://` · 2 January 2027

- `tests/shader_names.py` and `tests/shader_pictures.py` took the `//` of `res://` for a remark. They never followed the 47 includes written that way, and with Python 3.13 they stopped with an error. Now they follow them. Eleven pictures is still the most.
- What it then found was harmless, and the rule was too wide. Measured in both renderers: only a *local* loses against a uniform that comes after it, and only in Forward+. A parameter keeps its value. The check says exactly that now.

## Relationships, memory, delayed word-of-mouth and meetings by the hour · 2 January 2027

`addons/anka_world/regard/` now carries the shared relationship and hourly schedule machinery that *Veil* and *Novino* had each rebuilt on top of custom counters, keeping all existing callers and older saves unchanged and holding no game names, places, prose or scene nodes:

- `addons/anka_world/regard/regard.gd` (additions only; existing `Regard.new(rules, state)`, `move()`, `bond()`, `chapter()`, `visit()` and `act()` callers unchanged):
  - Standing as named steps from data (`rules.steps` with `from`/`through`/`chapter`/`scale`/`when` and `override: true` states via `step()` / `step_id()`).
  - Structured next-step guidance tokens (`next_step(day, progress, holds)`) returning `blocked`, `amends`, `story`, `bond`, `wait`, `visit`, `milestone`, `grow` or `max` for localized display without hardcoded English text, plus optional `uncap_when` and post-story visit pacing (`post_story_when` / `post_story_days`).
  - Feelings on additional named scales (`rules.scales`, `feeling()`, `feelings()`, `shift()`, `min_scales`/`max_scales`) alongside `bond`.
  - Gifts and dialogue/world choices (`act()`, `choose()`) with `default_gain` for non-favourite items, `limit`, `per_day`, `cooldown_hours`, `bonus`, and diminishing returns via `wear` with `wear_days` or `wear_hours` recovery.
  - Memories (`remember()`, `knows()`, `memory()`, `forget()`), bounded reason logs (`reasons()`, `last_reason()`, `reason_limit`), and `Regard.circle(rules_by_id, state)` for delayed word-of-mouth (`spread()`, `tell()` cancelling pending rumours, `advance()` / `tick()` with `heard` signal and `unless` cancellation) — with caller-owned JSON state and legacy v1 save loading.
  - Plain-word `ask()` and `perform()` (`bond`, `feeling`, `standing`, `chapter`, `knows`, `remember`, `forget`, `tell`, `spread`) plugging directly into `journey/line.gd` without glue.
- `addons/anka_world/regard/schedule.gd`: pure `RefCounted` hourly whereabouts and arranged meetings (`Schedule.new(data)`, `bind_line()`, `bind_trip()`), reading the same schedule JSON format as `tools/story/check.py` (over midnight, day lists and `days_per_cycle`, `when`/`unlock` conditions, `away` slots, priority overrides, and conditional `do` activities). Supports `where()`, `who_at()`, `activities()`, `can_do()`, `next_open()`, `claim()`/`release()`/`sync_claims()` so missions override daily schedules and yield active meetings without blaming the player, arranged meetings (`arrange()`, `arrive()`, `cancel_meeting()`, `meeting_status()`) handling early, on-time, late (`late_by`, `on_late`) and stood-up (`meeting_stood_up`, `on_stood_up`) outcomes, plain-word `ask`/`perform` (`at`, `available`, `can_do`, `claimed`, `meeting`, `claim`, `release`, `meet`, `cancel_meeting`), and JSON `snapshot()`/`restore()`.
- `tools/story/check.py`: extends schedule ingestion and bilocation linting to understand `{days_per_cycle, people}`, `{who: {schedule, when, unlock}}`, `days` (including overnight spillover across days), mutually exclusive `when` slots, conditional `priority` overrides, `away` slots, and condition checks inside schedule `when`/`do` (verified in `tests/story_check.py`, 50 fault cases).

Checked in `tests/anka_regard.gd` (105 checks, wired into `tests/run.sh`) across two invented settings — a fishing village with 7-day market cycles (`Trip` + `Line`) and a night train crew with 4-day over-midnight shifts (custom clock + `Line`) — verified identical at 20, 60 and 144 Hz, across mid-run JSON save/restore and legacy v1 saves, alongside `tests/anka_gameplay.gd`, `tests/anka_line.gd`, `tests/anka_campaign.gd`, `tests/story_check.py` and `tests/circles.py`, with 25 hand-injected faults (all 25 caught).

Read through at the merge, and two faults mended, each seen failing first (now 107 checks): `next_open()` missed the end of a break in the middle of a shift and named the next morning, and a game that answered `meeting_ready` at once, as by `arrive()`, upset the loop that was telling it.

Stays in *Veil* and *Novino*: their own relationship rule tables, localized dialogue/UI formatting of `next_step()` tokens, gift inventories and shops, actor spawning/navigation/seating, and game-specific romance/marriage/jealousy scenes.
## Spatial acoustics in `audio/acoustics.gd` · 2 January 2027

`addons/anka_world/audio/acoustics.gd` adds opt-in spatial acoustics through the existing `voices.gd`, `bed.gd`, `place_sound.gd` and `bank.gd`, completely off until a game creates an `Acoustics` instance and attaches it (existing callers and `tests/anka_audio.gd` remain unchanged, with no game names or scene nodes in shared code):

- **Air-temperature arrival delay:** One-shot sounds farther than `delay_min_distance` (25 m) arrive after `distance / speed_of_sound(temperature_c, humidity)` using the same ideal-gas formula as `weapons/flight.gd`; close sounds play immediately; continuous `Bed`s and looping clips never delay-queue or alter pitch/seek when the listener moves (zero drift for long sounds).
- **Walls, openings and ray budget:** Uses a game-supplied `ray(from, to)` callback (`bool` or Godot hit `Dictionary`, with optional `transmission`/`block`/`hardness`/`material`), probing bent diffracted paths around corners, through openings/arches and over low walls when the direct line is blocked. One per-frame `ray_budget` (default 16) is shared across all active voices, unprobed first then nearest and loudest first, with frame-rate-independent exponential smoothing (`occlusion_rate := 8.0`) and hysteresis across five graduated `AudioEffectLowPassFilter` buses (`20500` to `650 Hz`, because Godot's native `AudioStreamPlayer3D.attenuation_filter_cutoff_hz` is bypassed under `ATTENUATION_DISABLED`).
- **Place echo:** Casts 9 round-robin listener rays (8 horizontal + 1 straight up) to estimate openness, ceiling height and surface hardness, blending smoothly across five presets (`field`, `yard`, `street`, `arcade`, `room`) on Godot's native `AudioEffectReverb` with slow smoothing (`reverb_rate := 1.2`) and a capped predelay slew (`reverb_predelay_slew := 12.0` ms/s) to prevent pumping, disabling the effect when dry. Also provides `configure_reverb_area()` to wire Godot's native `Area3D` reverb zones and leaves panning and Doppler to Godot's native `AudioStreamPlayer3D`.
- **Close blast response with comfort toggle:** Arriving sounds above `blast_threshold_db` (96 dB(A)) — or explicit `blast()` — briefly duck (`blast_max_duck_db := 14.0` dB) and dull (`blast_min_cutoff_hz := 900.0` Hz) the air bus with exponential recovery and no tinnitus tone; setting `blast_effect = false` immediately clears and disables both.
- **Guard and player agreement:** `stealth/senses.gd` now shares `Acoustics.WALL_ATTENUATION`, `is_clear()`, `wall_reach_factor()`, `probe_occlusion()` and `travel_time()` (one-way `stealth -> audio` within the `Basics` layer, zero cycles in `tests/circles.py`). Passing `acoustics.occlusion_cfg()` to `Senses.hear_ray()` and `Senses.sound_delay()` makes guards and the player agree on walls, openings and air temperature.
- **Web export degradation:** Under Godot's default web `Sample` playback (where bus effects are bypassed), `Acoustics` degrades quietly — keeping propagation delay, smooth wall level attenuation, voice-level blast ducking and ray budgeting while skipping reverb ray probing and filter buses (`capabilities()` reports active features). Setting `web_use_stream = true` opts acoustic voices into `AudioServer.PLAYBACK_TYPE_STREAM` for full bus DSP.

Checked in `tests/anka_acoustics.gd` (102 checks, wired into `tests/run.sh`) on invented data in two unlike settings (a tight stone lane with an arch, side rooms, open field and far thunderclap; an open dock with timber sheds, courtyard quay, continuous ship's horn and moving listener) at 20, 60 and 144 Hz, with real offline mixes captured through `AudioEffectCapture` verifying RMS/peak levels and Goertzel 5400/260 Hz spectra, all 18 hand-injected faults caught, and 32-voice tick cost measured at median 0.41–0.67 ms / mean 0.43–0.94 ms / p95 0.63–2.23 ms at 60 Hz on the shared host. **Nobody has listened to it yet** — subjective tuning by ear remains to be judged. Steam Audio Godot bindings (Apache-2.0 SDK + MIT wrappers) and `spatial-audio-extended` (MIT) were evaluated and left out in `addons/anka_world/audio/README.md`.

Read through at the merge, and one fault mended, seen failing first (now 105 checks): a player taken over by a sound that asks for no walls kept the muffling of the sound before it. Nobody has listened to any of it yet.

Stays in *Veil*: its `cues.json` cue table, speech/barks/subtitles, watch beats, `town.gd` schedules/crowd/lamps/music moods and `world.indoors()` / `world.surface_at()` callbacks. Once switched, *Veil* can delete its duplicate delay queue (`_later`, `SPEED`), `behind_wall()` + `Blocked`/`BlockedVoices` buses, `_listen_to_walls()` + `ROOMS` + `Air` reverb loop, `stunned` tracking and `_evict_unused_streams()` from `sound/sound.gd`.
## Screens of a story in `interface/` · 2 January 2027

What a story game stops the world for now comes from `addons/anka_world/interface/`, with one look and for every way of playing. All of it shows data and sends signals. Nothing changes the state of a game.

- `interface/screen.gd`: what the five below have in common, and the base for a game's own. A pile on which only the top one hears keys; the tree, the focus and the mouse are given back as they were, in whatever order the screens close; built anew from data when the size, the language, the device or the type changes, with the focus and the place in a list kept; insets of a notch; the two buttons of a gamepad that Godot binds to nothing.
- `interface/choice.gd`: two to four answers, by number, arrows, mouse, finger or gamepad, with a limit of time and what happens then, and a reason at an answer that is shut.
- `interface/story_card.gd`: cards of a mission, an act and a result, held or as a strip that goes by itself, one after another.
- `interface/paper.gd`: letters, photographs, tickets and documents with pages, zoom and the same words as plain large text.
- `interface/menu.gd`: title and pause menu as a shell with pages as data: rows, save slots through `interface/keep.gd`, credits and own screens. It asks before something is lost.
- `interface/settings.gd` and `settings_screen.gd`: settings as rows of data with a standard set for picture, sound, words, motion, the hand and keys. What is kept is plain data, holds only what differs from the default and survives rows that come and go. What could make a screen unusable goes back by itself unless it is confirmed.
- `interface/presenting.gd`: shows the presentation queue of `journey/line.gd` with these screens and the game's own scenes, without either module loading the other.
- `interface/words.gd`: the one table of default words. A game's `loc.gd` overrides each of them by its key.
- `interface/look.gd`: one theme for all of it from the colours and faces that are there already, the builders from the `kit.gd` of *Novino*, a measure for contrast, the size of letters and less movement. What was there is unchanged for who used it.

Checked in `tests/anka_screens.gd` (in `tests/run.sh`) on two invented games, a French ice cream round by day and a Vietnamese weather station at night with letters at 150 %, with nothing but events of keys, mouse, fingers and gamepad. Every screen is measured at 1280x720, 2560x1080 and 844x390 with a notch, with the smallest and the largest letters: all within the safe part, buttons of at least 44 points, a contrast of at least 4.5, no word broken, every button brought into view. 49 faults put in by hand are each caught. With a display it also checks that a held mouse is given back. With `-- --pictures FOLDER` and a display it draws all of them.

Not tried: a real gamepad, a real phone, a screen reader, writing from right to left.

*Maaack's Menus Template* (MIT) was read and not taken: it is scenes, autoloads and a config file of its own, which the addon does without, and its settings write where a game cannot put them into its own save.

Stays in *Novino* and *Veil*: their pages (outfits, arenas, chapters), which answers and cards exist and what follows from them, colours and faces, phone chats and other papers with a layout of their own, and the change of old saved settings.

## Gamepad, mouse and rebinding in `interface/keys.gd` · 2 January 2027

`addons/anka_world/interface/keys.gd` now handles mouse buttons, gamepad buttons, triggers and analogue sticks alongside keyboard keys, tracks the last-used device for UI caps, and provides the rebinding/persistence/listen calls that a settings screen needs — keeping every existing row and caller unchanged:

- `interface/keys.gd`:
  - Optional row fields (`mouse`, `pad`, `triggers`, `axes`, `stick`, `shows_pad`, `locked`, `deadzone`). `pressed()`, `released()`, `held()`, `strength()` and `way()` answer for keyboard, mouse and gamepad.
  - Analogue sticks use a radial dead zone (`stick_deadzone := 0.2`) with smooth rescaling and diagonal length clamped to `1.0` (while four-key keyboard rows keep `[-1..1]` per axis for existing callers). Triggers and bound directional axes use press/release hysteresis (`trigger_on := 0.5`, `trigger_off := 0.3`).
  - Multiple pads, hot-plug and unplug via `Input.joy_connection_changed` (weak static registry, zero leak on teardown) and `joy_changed()`; unplugging immediately clears all held buttons, triggers and sticks.
  - Last-used device (`device`, `using_pad()`, `pad_family`, `changed` signal) ignores stick drift (`pad_switch_threshold := 0.5`) and small mouse jitter (`mouse_switch_px := 48.0`). `Keys.detect_family()` identifies Xbox, PlayStation, Nintendo and generic controllers from desktop SDL GUID vendor bytes and browser Web Gamepad API names, using pure-ASCII text caps (no trademarked icons). `cap()` returns `""` quietly for unknown IDs so `keys.cap` passes straight to `Legend`, `LessonCard`, `Spots` and `Loc`.
  - Rebinding (`rebind`, `conflicts`, `reserved`, `reset`, `reset_all`, `is_changed`, `groups`) honours existing `in` and `shift` clash rules with `"refuse"`, safe `"swap"` and `"take"` modes; `changes()`/`restore()` persist sparse physical-keycode diffs as plain JSON-safe data that survive rows being added or removed later; `listen()`/`capture()`/`listening()`/`cancel_listen()` provide the press-capture flow with cancel. Backed directly by Godot's `InputEvent` and `Input.get_joy_*` (not `InputMap`, documented in `interface/README.md` alongside G.U.I.D.E and Godot's official input-mapping demo).
  - Browser character-key fallback (`?`, `$` when `physical_keycode` is absent or shifted) works alongside `Keys.code()`.
- `interface/spots.gd`: adds optional `more.action` on `offer()` and `hint(at, seated, cap_of, action)` to merge the active device's cap without coupling to `keys.gd`.
- `interface/marks.gd`: widens multi-character caps (mouse/gamepad labels) into a rounded pill and adjusts `plate_of()` while keeping single-character caps circular and unchanged.

Checked in `tests/anka_keys.gd` (wired into `tests/run.sh`) across two invented games (Harbour Courier and Alpine Observatory) with synthetic events, plus 18 hand-injected faults (all caught). No real hardware gamepad or browser export was tested; real-pad smoke testing remains to be done.

Stays in *Veil* and *Novino*: their own action tables, settings UI screens, touch layouts (`touch.gd`) and game-specific legacy save migrations.
## Story static checker and automated play-through walker · 2 January 2027

Every story game can now lint its story data before running and play its `journey/line.gd` campaign from end to end automatically, with zero game names, places, languages, or currencies in shared code:

- `tools/story/check.py` (Python standard library only, see [tools/story/README.md](tools/story/README.md)): validates a story folder through a game-supplied manifest (`cast`, `scenes`, `places`, `languages`, known condition/result verbs, file layout, optional `spoilers` and `schedules`). Catches duplicate JSON keys and IDs, dangling stop/step/scene/cast/place/lesson/line references and speaker mismatches, circular and unreachable `when`/`requires`/`step` conditions, facts read and never set, missing translations and `{placeholder}` mismatches across languages, step `open` hours disjoint from their stop's (modulo `hours_per_day`, over midnight), delayed `in` consequences dropped by nothing (warning) or self-rescheduling with `in 0` (error), missing audio/asset files, early **spoilers** (forbidden words or facts before a target stop or inside an episode's `must_not_spoil`), and cast **bilocation** (one person in two places in the same stop, across concurrent steps, or in overlapping hour windows). Keeps errors and warnings separate, supports plain sentences and `--json`, and exits `1` on errors (or warnings under `--strict`).
- `addons/anka_world/lab/walker.gd` (see [addons/anka_world/lab/README.md](addons/anka_world/lab/README.md)): headless `RefCounted` harness that plays a `journey/line.gd` story through game callbacks (`make_world`, kind-dispatched `handlers` / `do_step`, `lose_step`, `present`, `verify_closed`, `ledger`, `hear`). Supports six modes — `straight`, `ways`, `hours` (a day late plus closed-hour rejection and opening-hour completion), `lose` (losing each losable step and completing via its fallback), `save_restore` (JSON round-trip into a fresh world at every step boundary and before/during/after every queued presentation, asserting identical end state and zero double payments), and `branches` — reporting reached stops/steps/ways, spoken vs unspoken lines, counted skips (never hidden), and exact stuck diagnostics naming the blocking token or step and unmet conditions.

Checked in `tests/story_check.py` (2 clean settings, 44 fault cases) and `tests/anka_walker.gd` (34 checks across all 6 modes and 7 broken-game fault tests) on two invented settings unlike earlier games (an English/German alpine weather station with `StepHost` and a custom clock, and an English/Spanish botanical seed vault with `Trip` and a four-item presentation queue), wired into `tests/run.sh`, with every test verified failing on hand-injected implementation faults.

Stays in *Novino* and *Veil*: each game's own manifest, story files, 3D navigation/combat/driving step callbacks, and game-specific schema rules (such as Novino's quiz/activity counts or Veil's region-specific world-geometry reach checks).
## Guards who see, hear, search and can be fooled · 2 January 2027

The shared guard perception, group hunt, disguise evaluation, data-driven zones and offences, and single-guard state machine moved out of *Veil* and *Novino* into `addons/anka_world/stealth/`, with no game names, scene nodes, animation, or combat:

- `stealth/senses.gd`: pure sight cone (narrow core, peripheral edge, close-range front/side check, distance, light, posture, speed, alert) and cover via a game-supplied ray (`see()`, supporting single points and multi-point partial cover), hearing with loudness, distance, wall attenuation, rain masking, surface loudness tables (`step_loudness()`), sound travel delay, localisation spread, and frame-rate independent noticing/forgetting (`advance()`).
- `stealth/pursuit.gd`: stays the single authority for stars, heat, and cooling with all existing callers unchanged (`tests/anka_gameplay.gd` untouched). Adds `cooling_scale` to `tick()`, keeps an already-expired pursuit cold on passing sightings, compiles data-driven zones (`polygon` or `box`, `min_y`/`max_y`, midnight-safe `hours`/`open_hours`, `allowed_outfits`, `allowed_passes`, `weight`, `priority`, and game-defined properties such as `cover`, `allow_vehicle`, `foot_give_up_seconds`), adds data-driven offences with windowed sprees and per-pursuit escalations (`report_offence()`), and extends `evaluate()` with crowd/company pace blending (`blend_in()`), finite-range weapon visibility (`score_at()`, `verdict_at()`), and heaviest-first `{id, weight, why, help}` display tokens so guards and UI share one answer.
- `stealth/hunt.gd`: group knowledge working alongside `pursuit.gd` — last seen position and velocity, search radius expanding with time, non-overlapping search point claims across shot sectors / hiding spots / expanding rings, shot lines and bangs (muzzle vs supersonic crack, roof perches, narrowing error on repeated shots, decaying origin memory), oddities (open doors/lamps with optional undo, grouped bodies discovered as one incident, one-time missing-colleague reports), distance-delayed guard-to-guard telling, giving up when pursuit cools, and JSON-safe `state()`/`restore()`.
- `stealth/guard.gd`: callback-driven 7-state machine (`PATROL`, `CURIOUS`, `INVESTIGATE`, `LURED`, `SEARCH`, `CHASE`, `RETURN`) using game callbacks (`ray`, `floor`, `path`, `move`, `say`, `zones`, `noises`), optional vehicle slot with automatic dismount before no-vehicle zones, roadblock layout helper with guaranteed clearance gap, fair warning time, wall-ray occlusion, sustained catch windup (no instant loss), tiered stuck recovery, and JSON-safe `state()`/`restore()`.

Checked in `tests/anka_guards.gd` (123 checks, wired into `tests/run.sh`) across two invented settings — a sunny daytime campus with polygon zones, passes, offences, thrown lures, roadblocks, and patrol vehicles; and a rainy night walled yard with footsteps, roofs, shot lines, oddities, delayed relays, crowd pace blending, and concealed weapon ranges — verified equal across 20, 60 and 144 Hz, mid-action JSON save/restore, 18 hand-injected faults (each caught), and 50-guard cost (median 1.72–2.05 ms, mean 1.69–1.94 ms, p95 2.08–2.38 ms at 60 Hz on the shared lab machine). LimboAI and direct `NavigationServer3D` coupling were considered and left out (pure GDScript, no editor plugin/GDExtension, navigation supplied through `path` callback).

Stays in *Novino* and *Veil*: actor meshes and animation (`people`), melee/ranged combat (`fighting`, `weapons`), vehicle bodies and street routing (`vehicles`, `streets`), alarm drums, evidence chests, fines, dialogue/bark lines, and story-specific curfew or witness rules.
## Opt-in phone speedups in the browser pipeline · 2 January 2027

The general parts of *Veil*'s phone speed work (`b904774`, PR #14) are now in `tools/play/web/` and `addons/anka_world/display/`, all **off by default** until a game asks for them (since they have only been measured in a slowed Chrome and not yet on a real iPhone):

- `tools/play/web/renderer.js`: folds in zero-allocation WebGL 2 state deduplication and sync IPC query caching (`window.atumWeb.glCache: true | 'mobile'`) plus honest non-blocking shader compilation (`window.atumWeb.parallelShaders: true | 'mobile'`). Unlike *Veil*'s copy — which returned `true` for every shader without asking — `renderer.js` polls `KHR_parallel_shader_compile` (`COMPLETION_STATUS_KHR`) asynchronously, defers `deleteShader`/`deleteProgram` until checked, queries real `COMPILE_STATUS`/`LINK_STATUS`, and reports any broken shader loudly in `console.error`, `window.atumRenderer.shaderErrors`, `atum-shader-error` and a `#atum-shader-error` alert on the page. Synchronous strict checks remain the default and can be forced via `window.atumWeb.strictShaders = true` or `?strictShaders=1`. Also fixes uniform caching across duplicate `getUniformLocation` handles, tracks 3D/array FBO attachment invalidation, and resets cached state cleanly on `webglcontextlost`/`webglcontextrestored` and `isContextLost()`.
- `tools/play/web/horizon.js`: adds opt-in wall-horizon rebuild throttling (`horizonStep` / `{ step }` in metres, default `0`) and wider frustum padding (`horizonPad` / `{ pad }`, default `0.05` m or `max(0.05, step + 0.1)` when `step > 0`), exposing `.rebuilds`.
- `addons/anka_world/display/rehearsal.gd`: extends the existing shader warm-up (leaving old `Rehearsal.of(root, eye)` callers unchanged) with `WARM_LAYER` (`1 << 18`), `Rehearsal.materials(parent, items, eye, options)` and optional `options` on `Rehearsal.of(...)` so temporary warm-up `SpotLight3D` / `OmniLight3D` nodes (with omni shadows off by default and downward Euler rotation) warm only the temporary quads without compiling light variants on surrounding world meshes.
- `addons/anka_world/display/ladder.gd`: brings *Veil*'s adaptive phone quality ladder (7-rung ladder, pixels-vs-geometry probe, busy/combat scale deferral, `< 20 FPS` emergency fast-path, hold-break, 30 Hz lock detection, thermal drift watch, optional `ConfigFile` persistence and optional `window.atumPace`/`atumPacePin`) behind a clean callback/signal seam, off by default (`enabled = false`). `interface/pace.gd` stays untouched as the car speedometer HUD.

Checked in `tests/web_phone_speed.mjs` (state/draw equivalence on a recorded 554-call GL sequence with 381 calls saved, honest parallel broken-shader reporting, strict switch, lost/restored context, `ahead.js` coexistence, and horizon rebuild throttling) and `tests/anka_phone_display.gd` (37 checks across two unlike invented games), with 16 hand-injected faults all caught. Measured on an invented 400-mesh Godot 4.7.2 Web export in headless Chrome 159 (Metal/ANGLE, 4× CPU throttle, uncapped vsync, 3 alternating turns): 4,104–4,106 redundant GL calls skipped/frame, 228 boot shader stalls skipped, uncapped mean frame time 8.17–14.96 ms OFF vs 6.65–13.74 ms ON (wide Mac host noise; real iPhone measurements still needed), and verified live broken-shader detection in Chrome 159.

Stays in *Veil*: its scene/set shader list and face/dress asset preloads in `game/web_warm.gd` (which can delegate its quad/light stage to `Rehearsal.materials`), its world/crowd/fight bindings for `display/ladder.gd`, and its gameplay/tree/rock occlusion wiring in `world/`.
## One person · 2 January 2027

Atum World gained a [migration plan](docs/plans/one-person.md) for a shared person controller, with the facing conversions, compatibility steps and tests for each switch.

## Missions as data and coded step host · 1 January 2027

The shared campaign machinery built by hand in *Novino* and *Veil* now lives in `addons/anka_world/journey/`, leaving games with data, assets and domain verbs:

- `journey/trip.gd`: adds `total_hours()` and `advance_hours()` so a campaign shares the existing clock without creating a second one.
- `journey/line.gd`:
  - Opening hours on stops and steps (`open: [from, to]`, wrapping cleanly over midnight), `open_window()`/`is_open()`/`opens_in()`/`is_shut()` and built-in `hour` conditions over the bound host or `Trip` clock (from *Veil* `game/missions.gd` and `game/state.gd`, without hardcoded English strings).
  - Delayed consequences (`in <h> [unless <cond>:] <res>`, `drop <target>`, `schedule_later()`, `run_later()`, `time_left()`) persisted across saves and dropped immediately when a condition holds (from *Veil* `game/story.gd`).
  - Steps that can be lost with another way on (`lost`, `else`, `step_lost`, `is_step_lost()`, `is_step_over()`, `lost`/`past` conditions; from *Veil* `game/missions.gd`).
  - Declarative `beats` on stops (`at: "start"|"end"`, `after`, `after_lost`) and one token-gated blocking presentation queue (`enqueue()`, `presentation()`, `blocked()`, `finish(token)`) so scenes, cards, papers and rewards run in order and pay exactly once across skips and mid-queue saves, removing hardcoded override tables (from *Novino* `game/place/story.gd`).
  - Old saves and old data without the new fields load and behave unchanged; `tests/anka_line.gd` stays green untouched.
  - One thing changed for old data: a step's `on` results and `step_entered` now wait until the stop's own `when` holds. They used to fire at once, before the stop could be played. A stop whose `when` comes and goes does not begin its step twice.
- `journey/step_host.gd`: generic runner for steps written in code — one active run at a time, `clear()` cancels all waiting coroutines and spots, waiting words `near`, `press` (through `interface/spots.gd`), `talk`, `barks`, `rest` and `later` returning `false` if the step ended meanwhile, `dispose()` for clean teardown (from *Novino* `game/place/missions.gd`), and `resume()`/`standing_lines()` to put standing world setup back after a load (from *Veil* `game/missions.gd`).

Checked in `tests/anka_campaign.gd` on invented data across two unlike settings (a harbour night watchman on a custom host clock and a bilingual French/English baker's week on `journey/trip.gd` and `interface/loc.gd`) and 22 hand-injected faults (each caught).

Stays in *Novino* and *Veil*: their own stories, dialogue, cast, places, legacy save migrations, combat/pursuit/activity rules and custom `ask`/`perform` domain verbs.
## Scenes that film talks and stay out of walls · 1 January 2027

The general parts of *Novino* `game/place/scenes.gd` and *Veil* `game/cinema.gd` / `game/sets/cutaways.gd` moved into `addons/anka_world/staging/`, all off or zero by default so existing callers see unchanged behaviour:

- `staging/talk.gd` and `Cinema.talk()` (from *Novino* `game/place/scenes.gd`, generalised for any cast height and layout): builds a `cinema.gd` scene with an establishing wide shot and speaker reverse shots, keeps all cameras on one side of the 180-degree line, holds consecutive lines by the same speaker on one shot to avoid jump cuts, adds `eyes` gaze marks, and frames faces by each actor's `eye` height (sitting, standing or mounted) with eyes in the upper part of the letterboxed frame.
- Reading time and beat remapping in `staging/cinema.gd` (from *Novino* `game/place/scenes.gd`, with no language names): opt-in `fit_reading`, `reading` (`{base, per_char}`) or `read_time` callback keep each line up long enough for whatever language `resolve()` returns, move timed marks and `insert` windows piecewise-linearly with stretched lines, and extend remaining time on live `refresh()` without restarting the shot clock.
- `hurry()` with `hurry_guard` (from *Veil* `game/cinema.gd`): advances line by line or to the next shot while firing intermediate marks and advancing walks; double-press `request_skip()` and `skip()` stay unchanged.
- Wall clearance (`clear`, `wall_margin`) in `staging/cinema.gd` (from *Veil* `game/cinema.gd`, using the `camera/boom.gd` contract): accepts a `camera/sight.gd`-style `.reach` object, a 1-arg `clear(point) -> bool` callable, or a 3-arg `reach(from, ray, most) -> float` callable, pulling the camera to this side of any wall between `look` and the eye. Untouched when `clear` is null.
- Deterministic `drift` (zero by default, frame-rate independent and repeatable in tests) and returning moving `insert.to` (from *Veil* `game/cinema.gd` and `game/sets/cutaways.gd`).
- End-of-scene standing transforms (`left` dictionary and `placed(left)` signal, from *Novino* `left_at` extended to all placed cast members and yaw): fast-forwards remaining `put` and `go` moves on `skip()` so the host gets the same end poses after a skip as after a natural finish, and nobody jumps back or ends inside another.

Checked in `tests/anka_scenes.gd` (138 checks) across two invented settings — two people of unlike height at a narrow kitchen table with a wall behind one in two languages, and three people on an open hillside with one on horseback, hurried and skipped — plus 18 hand-injected faults (all caught) and 12 rendered frames inspected directly.

Stays in *Novino* and *Veil*: game-specific sets, props, wardrobe, mood/DOF grading, `staging.json` production overrides, voice-lip-sync harnesses, bystander hiding, character intro cards (`ui/intro.gd`) and story transitions.

## Story shell parts and Vietnamese/Latin-extended type · 1 January 2027

Four small parts moved out of *Novino* and *Wanderlust* into `addons/anka_world/interface/`, generalised as data, together with matching Vietnamese and Latin-extended font cuts:

- `interface/spots.gd` (from *Novino* `game/place/spots.gd`): one key, one label, one thing at a time where the player stands, with `Node3D` tracking, seated/walking filters and priority.
- `interface/marks.gd` (folding in *Novino* `game/place/marks.gd`, including the two-degree behind-camera dead band from commit `691beb1`, backlog row 2a): opt-in `edges = true` arrows with vertical clamping when looking away from a goal ahead, order preservation, `taken` panel avoidance, `plate_of()` and static `beside()`. Callers that leave `edges` false and `taken` empty see unchanged behaviour.
- `interface/loc.gd` (from *Novino* `game/place/loc.gd`): languages, table paths/folders, variable and money lists, per-language digit grouping, fixed key caps, player name pattern/default and `keep.gd` trouble keys all passed as config. Keeps the live `changed` signal and single-pass token rendering so inserted text and missing variables never become bindings.
- `interface/lesson_card.gd` (from *Wanderlust* `places/bixby/game/story/lesson.gd`): the small optional key card, with `"Look"` and `"Hide tips"` as parameters with today's English words as default, refreshing when remapped keys or labels change.
- `interface/look.gd`: Fontsource Vietnamese and Latin-extended cuts for Barlow, Barlow Condensed and Inter (193,984 bytes across ten `.res` resources made with `tools/fonts.gd`, credited with SHA-256 hashes in `interface/fonts/CREDITS.md`) attached as fallbacks, with `wght` variations applied to Inter fallbacks and `Look.add_fallback(font)` for games that bring another script. Latin text renders unchanged.

Checked in `tests/anka_story_shell.gd` on invented data across two unlike settings (a bilingual Vietnamese/English town errand and an English/French coast walk), including all 134 composed and 132 decomposed Vietnamese letters in every `Look` font, real damaged `Keep` saves, the two-degree behind-camera dead band, and 19 hand-injected faults (each caught).

Stays in *Novino* and *Wanderlust*: their own language tables, currency/grouping rules, name patterns, `Keep` message keys and lesson schedules, because those belong to each game's language and story.
## One browser and phone pipeline · 1 January 2027

`tools/play/web/` now carries one browser and phone pipeline combining the engine's shader warm-up and versioned publishing with *Veil*'s proven iPhone delivery and *Mirasa*'s texture-family probe. Everything phone-specific stays off until a game turns it on, and no game names, pack names, folders or texture patterns appear in the shared code:

- `tools/play/web/pack.mjs`: adds *Veil*'s Godot 4.7.2 `trackFailures` (broken streams no longer hang `startGame`) and `connectAudio` (`window.atumAudio?.(ctx)` unlocks iOS sound in a user gesture), wires `heap.mjs`, and cuts BOM-safe pieces so synchronous `x-user-defined` reads never corrupt on a leading UTF-16/UTF-8 BOM. Keeps `own.mjs` and incremental Brotli rebuilds.
- `tools/play/web/renderer.js` and `horizon.js`: adds *Veil*'s non-WebGL2, unique `void main() {` and 75%-width buffer guards to `renderer.js`, and a phone setting (256 bins + `Float32Array` via `window.atumMobile` or `{ mobile: true }`) to `horizon.js`.
- `tools/play/web/steady.js`: combines *Veil*'s bounded sliding window (6 desktop / 2 phone), single pre-sized `readPack()` buffer, and versioned Cache Storage (`atumSteady.piece`) with the engine's `once()` short-deadline fetch and mid-piece resume on dropped streams (discarding clean short EOFs so truncated responses never pollute retries). Keeps `tools/play/web/courier.js` untouched as the worker for `onward/later.gd`.
- `tools/play/web/shelf.js`, `lighten.mjs`, `regions.mjs` and `tools/play/thin.gd`: brings *Veil*'s phone memory tools over behind opt-in flags and JSON configuration (`--mobile`, `--volumes FILE`, `--lighten`, `window.atumWeb = { phone: true }`), with `own.mjs` dispatching `atumMount` for disk-backed IndexedDB packs.
- `tools/play/web/shell.html`: unifies *Veil*'s phone behaviour (DPR cap ≤ 2, safe areas, landscape lock, `audioSession='playback'`, Android fullscreen, audio unlock banner, pointer-lock refusal guard, CSS progress bar + rolling percent wheels, watchdog, and chapter volume fetch/evict) with the engine's `ahead.js` / `programs.json` / `boot.pck` warm-up, taking title and plain-English text overrides from `$GODOT_PROJECT_NAME` and `window.atumWeb`.
- `tools/play/web/publish.mjs` and `serve.mjs`: adds *Veil*'s `--shared` `p/<20-hex>` piece pool with `versions.json` reference-counted clean-up (never removing a piece still used by any kept version) and immutable serving rules.
- `tools/play/web/pack-select.js`: brings *Mirasa*'s real WebGL 2 4×4 compressed block decode probe (`window.atumPack`) with `#pack=portable` fallback on failure.

Checked in `tests/page.mjs`, `tests/web_speed.mjs` and `tests/web_phone.mjs` (wired into `tests/run.sh`) on invented data in two unlike settings: an open world that streams (`boot.pck`, `parts/`, `programs.json` warm-up) and a chapter game on a phone (`shelf.js`, `lighten.mjs`, `regions.mjs`, `thin.gd` run in Godot 4.7.2, `shell.html`, `pack-select.js`), with every new check seen failing on the old code or an injected fault. See [tools/play/README.md](tools/play/README.md#desktop-and-phone-pages). Real iPhone memory ceilings, mute-switch audio, background IndexedDB survival and real GPU drivers still need a real phone.

Stays in each game: its volume split JSON, texture cap rules, title/copy overrides, and any game-specific dual-route server or telemetry.

## One foundation again · 1 January 2027

- `integrate/ocean-park`, the engine that *Novino* plays on, comes into `main`: `fighting`, `staging`, `stealth`, `regard`, `spatial`, `finish`, `paving`, `lagoon`, scooters and their riders, people in crowds, shop goods, the VinFast fleet. The branch lives on, and what it gains later comes the same way in small merges. Nobody has to stop for it.
- Five files were changed by both sides. Drivers keep both gifts: `Seated.know` reads them beforehand, a cabin with its own wheel gets a driver without one, and all of it is given back when nobody holds it.
- Git saw no clash where there was one: in `streets/fleet.gd` both sides had a `_known`, one for what people are made of and one for the numbers of cars. Put together, each redraw forgot the drivers. They are `_people` and `_known` now. `tests/anka_car.gd` found it.
- `stealth/pursuit.gd` could show a star nobody gave: three stars over 119.9 seconds came out a hair above three and rounded up to four, and a second alert then kept it. 346 of 3,000 search lengths did it. *Novino* had caught it with a clamp of its own and read private fields to do so. The limit is here now, with `recognised(outfit)`, and that clamp can go.
- [docs/BACKLOG.md](docs/BACKLOG.md) is the one list of what a game solved better than the engine, what moves, and who switches first. It replaces the table under "Not here yet" in the playbook, where parking, charging, people, lakes and lamps were still listed as missing.
- The checks run their parts on four machines instead of one. Together they had come to fourteen and a half of fifteen minutes.

## A long coast road, drawn for less and worn by use · 1 January 2027

Wanderlust's California drive was slow in Big Sur, its asphalt looked flat, and its towns repeated five buildings. What any place can use is here now. All of it is off until a look asks for it:

- `land.farther` draws [land coarser in the distance](addons/anka_world/landscape/README.md), within a stated number of metres, twice that where large cells meet fine ones, without gaps between pieces or beside a road. An invented cliffed shore goes from 177,744 triangles to 57,909 at half a metre and 16,071 at two. `tests/anka_far_land.gd` fails when corners, rims or the height limit are left out.
- `road_age` lays [wheel tracks, oil, repairs, cracks and worn paint](addons/anka_world/landscape/README.md#a-road-that-has-been-driven-on) on scanned asphalt, by rule. It works on a profile road and, through `streets/middle.gd`, on a road out of a network's meshes. A network without a main road uses its streets. `tests/anka_middle.gd` checks the second on a winding road, on the left and on the right.
- Styles of `fronts` hold [several tones, tenants, hipped and tiled roofs, arches, boards and heights](addons/anka_world/landscape/README.md#a-town-from-a-few-styles), and `growth.yards` plants beside houses. Broken copies of the code fail `tests/anka_profile_land.gd` in nine ways.
- `weather/wettable.gdshaderinc` is the wettable surface for shaders of one's own.

In Chrome on an M2 Air with other work on it, whole builds in turns, median page work a frame before and after the coarser land and without the browser's extra pass for depth: Esalen 30.9 and 19.9 ms, Nepenthe 25.3 and 21.1, Big Sur village 30.1 and 23.7, Point Sur 19.6 and 17.6, Kirk Creek 19.3 and 16.3. Triangles fell to between a quarter and two fifths. Three turns each, so the smaller differences are near the noise. Whole frames, waiting for the graphics chip, six turns: the worn road took 0.4 ms more at Malibu and nothing that could be told from the noise at Kirk Creek. Santa Barbara with the new houses, gardens, road and coarser land took 10.9 ms against 14.6 before. On screen the five views were the same but for the road.

An independent review then found a piece of land that could go missing when somebody was set down elsewhere while it was being made, three middles for a road of four lanes, wear that began anew in each section, and a roof pitch that changed for everyone. Each is mended and has a check that fails on the earlier code.

The first test pages had these shaders in them as they are written, not turned for the browser. Done properly, walls and roofs took the colours of their styles, and the mean of the asphalt on network roads turned out to be read where nothing turns it. That is mended too. `tests/anka_middle.gd` looks for it, and the [lessons](LESSONS.md) say how to patch a page.

Stays in Wanderlust: which styles stand in which town, the tones of its houses and how old its road is.

## What a faster browser game taught · 1 January 2027

Veil of the Mandate went from 45 to 63 pictures a second in a fight and from 723 to 282 MiB held by the page, with the same picture. What any place can use is here now:

- `people/passes.gd` makes figures cheaper in the simple renderer: shapes that never change go into the mesh, surfaces that look the same become one, and somebody who lies still keeps the pose without bones. Off until a game calls it. Checked on invented figures, with eight bones a corner and a channel of their own, and by faults put in by hand, each of which it found. An independent review then found more that the checks did not see: looks that differ only in a second coat or in how they blend became one, and a part freed while others lay still kept those from waking. Both are mended and checked.
- `tools/play/web/own.mjs`, used by `pack.mjs`: packs are no longer held twice. An invented game with a file of 150 MiB held 301 MiB before and 151 after, three runs each. Every page that is packed from now on has it.
- `tools/play/web/horizon.js` hides what stands behind houses, and `tools/play/web/probe.js` says what each kind of drawing costs. Both are checked in `tests/web_speed.mjs`. No place here calls the horizon yet. Veil does, and its streets are where the numbers come from.
- `lab/glyphs.gd` finds characters that a game shows and its fonts lack.
- [Making the browser build faster](PLAYBOOK.md#making-the-browser-build-faster) gives the order of work, what was not worth doing, and how two cuts changed the picture unnoticed.

Looked for here and not found: collision hulls made anew for each stone (stones here stop a body by a circle), lamps with a shadow kind that the browser lacks, and numbers of one thing's own beyond the browser's limit (`Simple.tell` has that already).

Stays in Veil: which pack a file goes into and who stands where, because those are its own places and story.

## Meet the bank beyond the last cable saddle · 31 December 2026

A straight suspended bridge can now have a curved approach at either end. `deck.approach_offsets` in the [bridge sheet](addons/anka_world/streets/README.md#a-suspension-bridge-with-a-curved-approach) fits the steel, roadway, rails, footings and lamps together. The optional conversion uses the existing SciPy dependency at build time. It adds deck cuts at the samples and requires no runtime code or new file format.

The old converter failed the new offset and width assertion. A footbridge and a broad road bridge turn in opposite directions, keep the suspended part straight, and pass checks of strand axes, normals, lamp positions and extents. Godot 4.7.2 read the straight and turning road bridges on the M2 Air. The full engine run passed with the two unrelated Blender-only checks unavailable.

In the first live-world trial a longer approach and four support frames raised the model from 21,586 to 22,920 triangles and from 2,337,548 to 2,470,988 bytes, still five meshes. An alternating build on the Mini took 1.03–1.07 s for the original and 1.06–1.71 s for the new survey. The first curved run includes importing SciPy. The original sheet still produced byte-identical output. The shared tool owns the fit. The game owns the surveyed alignment, estimates of support positions and evidence of contact.

## Resolve overlapping elevation readings before triangulation · 31 December 2026

The first version let an earlier section's extra observation beat a later section's own cross section. A review also reproduced a distant sample landing on the wrong arm of a folded road. Atum World now gives existing readings priority across the whole window, checks the closest centreline stations and accepts empty sets. The optional index costs one two-dimensional tree over the route's stations at build time. Roads without infill skip it. Bare earth under an elevated deck remains an input requirement. A single planar survey cannot represent overlapping layers.

A four-section river crossing verifies that a new bank is shared across windows without losing an original return at the boundary. A dry bend and a sounding under a raised span now run through the native ground reader. On the M2 Air the ground checks passed 9,805 assertions and the drive checks passed 7,915. The original fixture failed when the readings were omitted. The first seam probe fell wholly within the downstream tile. Moving it to the shared edge exercised both windows. Ground and drive compiler tests passed again before this commit.

## Driving after dark on the Compatibility renderer · 31 December 2026

The browser could not project the low-beam texture. Leaving the spotlight aimed as if the projector were present put a hard triangle on the street. A test on a cliff, a four-lane highway and a city block showed that widening it alone washes out upper stories. The fallback now dips the same light, adjusts its falloff and balances its energy. The original projector, kerb direction and power remain in Forward+ and Mobile. See [the calibration and its limits](addons/anka_world/vehicles/README.md#low-beams-in-a-browser).

Running the full car test in Compatibility also revealed a lost material in the cache for seated people. Per-seat uniforms give each person a material copy. The fleet now retains the original skin alongside the meshes until it no longer needs that driver. The test checks chair meshes and shared textures even when the two seat materials are independent.

The simple and detailed profile walls can show [light behind the windows](addons/anka_world/landscape/README.md#windows-at-dusk) using the existing indoor palette. The controls default to zero, use the bound sun and move with each bay. There is no new lamp or mesh per window. The shared renderer owns these options. Each place owns its lighting choices and any genuinely occupied rooms.

The original code failed the low-beam and power checks on both test vehicles and the window option check. The first full run exposed a reference to the previous lamp constant in the shop shader. Restoring that name in the shared include fixed it. Both rendering methods passed the car and 9,809 profile land assertions on the M2 Air. The complete repeat passed all six parts with two unrelated Blender jobs skipped because the app was absent. A browser journey over the last two city sections then reached the hotel without a manual handoff.

## Local elevation readings on a long road · 31 December 2026

Atum World now accepts extra measured ground in `tools.landscape.profile_land.prepare`. A broad survey smoothed away the rock beside a coastal cutting. The optional `infill` callback adds only the missing observations in section coordinates. The existing triangulator, clearance pass and ground reader serve them. A place still owns the map projection, density, vertical fit, cover classification and rights to its data.

The dry hairpin and estuary tests lose their outcrop and sounding when the callback is deliberately ignored. With it they keep both readings, reject an obstructing return and preserve the lane packets. A separate four-section measurement adding 90 readings raised ground storage from 5,972 to 6,366 bytes for the hairpin and from 8,244 to 8,676 for the estuary. A trial on a coastal cutting grew one 52,969 byte ground file to 204,040 bytes and restored the two rock faces in WebGL. The extra triangles cost memory and preparation time, so keep the 65,535 vertex limit in view. The browser and native readers are unchanged.

## Keep optional images behind road downloads · 31 December 2026

A withheld orthophoto could repeatedly occupy a queue slot and count as lost connectivity. Later.ask_optional now defers these extras to ordinary downloads, never takes a required request over and drops an unavailable picture after one attempt. A missing photo leaves the per-vertex colour intact. The new priority assertion failed before the change. Both survey fixtures now pass 7,915 checks on the Air. Rendering the profile uses the same photo derivatives on both sides of its border and accepts a digest in either case.

## Pavement reader shared by streets and landscape · 31 December 2026

The module test caught a circular dependency when the landscape module used the streets reader for its surface. The reader now lives with the shader include in landscape. Existing street clients keep their import path and type. The dependency check passes with 35 modules in three layers. Godot 4.7.2 passes the worn-surface regression on the original street path. The affected country suite passed on the M2 Air, including local and streamed drives.

## Streamed colour on a surveyed road · 31 December 2026

A section can keep its ground usable while loading a georeferenced photograph. The image uses local surface coordinates, even as a drive changes origins. The optional overlay needs no extra sampler or mesh. Its frame, cost, coverage and fallback are described in the landscape README. The new local image assertion failed on the old renderer. The complete local and streamed drive tests now pass 7,910 checks on an M2 Air in headless Godot 4.7.2. Browser comparisons and target timings belong to the consuming build.

## Through drives past side roads · 31 December 2026

An automatic service break could choose the tight loop closest to a restroom, reach it and lose assistance while rejoining. An optional route now limits the search for a bay and its merge point. Default stop choice and explicit bays are unchanged. The regression failed three ways on each traffic side before the change. The M2 Air now passes all 83 parking checks in Godot 4.7.2, including manual takeover and traffic behind a stopped car.

## Photographed pavement across profile boundaries · 31 December 2026

A streamed road can take the existing Worn surface survey in its look. Each section now keeps the same longitudinal alignment even when the local origin and dash coordinates change. The old and new shaders share the marks and finish. The optional sampler affects only the asphalt.

Two section origins near kilometre 713 failed the new checks before the patch. Both pass now, as do the default and explicit asphalt cases. The M2 Air screen test compared both sides of the lane in Forward+ against the existing street material, including the test trench and centre stripe. See the profile notes in addons/anka_world/landscape/README.md. The texture size is the consumer's choice.
## One triangle limit for every bike · 2 January 2027

Went into Atum World. The six near bike bodies are below 90,000 triangles now, so `tests/assets.gd` no longer lists a higher ceiling for each of them.
## Far walls that people live behind, other guests next door, and names without long pictures · 1 January 2027

**Washing, pots, blinds, bars and air conditioners on walls far off.** Cells near by have them as geometry. Past `near` a wall was even squares of dark glass, and on a tower one saw the line. `fronts.lived = true` before `setup()` has the far strips draw the same things by the same dice, in the same places and colours, as shares of a pixel, so that nothing crawls. Curtains are as light by day as the daylight that falls on them, near and far, windows of homes differ in how much they mirror (walls of offices hardly do), and walls have stains as long as a house is high. Blinds fade with the years, near and far, in every place.

**Neighbours have other guests.** `fronts.guests(folder)` takes a second company, `KIND.near.2.bin` and `KIND.mid.2.bin`, and shops side by side take turns. `counter.bin` and `counter.json` bring finer people for the counter at the back wall, another one in each shop of a row. Both are optional, and each picture of 1536 by 768 takes 1.6 MB on the card once packed.

**The names of shops no longer make single pictures long.** `boards.gd` still sets two names a frame, but where each letter goes and what it looks like is worked out beforehand on another thread, all ninety names at once. Cutting letters took up to 20 ms of a picture, and every new letter sent the whole sheet of its font to the card again.

Went into Atum World: all of it, `lived` and the pictures off until a place asks. `tests/anka_fronts.gd` asks for the programs and uniforms, for half a second company, and for a counter without its picture. `tests/anka_boards_views.gd` holds the names against those made in main memory.

## Walls keep the program that a place gave them · 1 January 2027

Went into Atum World. An earlier step of this batch gave panes and far strips another shader when the room pictures were read. A place that writes its own lines into the front shaders (by extending `fronts.gd` and setting them in `_tables()`) lost all of them on those walls without a warning, and the programs were compiled twice. The renderer now decides inside the shader, so no program changes after `setup()`. A test of such a place and pictures of its shops by day and night show it.

## Door fixture in the full vehicle suite · 1 January 2027

Went into Atum World. The earlier panel fixture also calls its points `cloud`. Qualifying the sampling function as `wrap.cloud` keeps both cases independent. The complete vehicle tools script passed, including traced lighting and door reflections.

## Walking over a busy stream · 1 January 2027

Went into Atum World. The starter stream test now holds the key for 60 delivered pictures at the host's 30 fps, with the existing bounded wait. A busy host had advanced the walker just 5 cm during a two-second wall-clock delay. The stream trial passed with its original distance and clock checks.

## Shipped bike and palm costs · 1 January 2027

Went into Atum World. The asset audit reads both planting recipes and compares each near and middle mesh with the counts in its book. Six existing bike bodies and three palm files have individual ceilings at their current counts, listed in [the asset guide](assets/README.md). All other files keep the general limits. Negative checks reject growth in a listed file and an over-budget new file. The headless audit passed. Lighter bike bodies remain to be made and checked against the fitted originals. No bike or palm meshes changed.

## Shop windows within the browser texture limit · 1 January 2027

Went into Atum World. The simple renderer, which is the browser's, has room for eleven textures in a front. Whole rooms and guests are two more, so its programs leave them out (`fronts/rooms.gdshaderinc`) and its shops show the simpler trades. The full renderer keeps both in the program from the start, and `goods()` and `guests()` only hand over pictures. `tests/shader_pictures.py` counts what the simple renderer reads, and checks that the full one still has rooms and guests. `anka_fronts.gd` checks the combined and split walls, their light and paint, and that opening the shops leaves every wall the program it had.

## Two distant cars and the door reflection trial · 1 January 2027

Went into Atum World. Repacked the two affected `plain` files with `far.rows(packed=True)` and `pack.glb`. The writer removed 29 collapsed or sub-threshold triangles on the Defender and one on the Wrangler. Every remaining triangle kept its corner positions, normals and colours. The audit passed on 110 meshes and 118 tyres. The door trial now compares nearest and fitted normals on the same reduced mesh with the original reflection, shade and face limits.

## Dashboard after loading a trip · 1 January 2027

Went into Atum World. Restoring a ride can reopen its car, which frees the old screen and its children at the end of the frame. The starter now gives a replacement screen its own dashboard. The starter trial checks the parent immediately after restore. It passed on foot and at the wheel, followed by both measured views without script errors.

## Repeatable border planting · 1 January 2027

Went into Atum World. `borders.make` retains the full precision and 32-bit indices of the shipped street grove. Other meshes keep their compact encoding. `tests/planted_borders.py` reproduced all six meshes byte for byte, including the original palm crowns. No assets changed.

## Repeatable motorway comparisons · 1 January 2027

Went into Atum World. The crash lab reads the display helper directly. The motorway trials use the wheel settings from the same 12.0 sheets as their crush grids, applied to the trial car and a private copy of its wheel table. The stock sheets stay as they are. The five-car trial broke two panes again, the column strike released the left exhaust and the weight and frame comparisons passed at 60 Hz.

## One upload helper for groves and thickets · 1 January 2027

Went into Atum World. `Thicket` now inherits `Simple` from `Grove`. Declaring it again stopped roads that preload thickets from loading, even where the underfoot trial printed its success marker.

## Stock car panels after repacking · 1 January 2027

Went into Atum World. The three stock bodies had new triangle counts, so the old guards refused to separate the bonnet, bumper and exhausts or fit the compartment. Rejoined corners to 0.1 mm on each shipped body and matched the connected parts to the bounds of the previous ones. The Model Y bumper paint now occupies six runs. `anka_severe_damage`, `anka_parts10` and `anka_bay11` exercise the splits, repairs and independent wear.

## Ordered shader fades and grove uploads · 1 January 2027

Went into Atum World. Nineteen fades on water, paving, people, leaves and roadside objects now subtract an ascending smoothstep from one. The widths and endpoints are unchanged. Grove uploads use `Simple.pour`, which passes ordinary transforms through and supplies white for custom rows on the simple renderer. The shader name and position checks passed.

## Collision bodies in the street trials · 1 January 2027

Went into Atum World. `tests/run.sh streets` checks that one update clears completed jobs for departed blocks and uses the generated town to compare collision bodies with their meshes. Both passed headless. The second car preparation gets its own deadline and must finish.

## Suspension after a hit · 1 January 2027

Went into Atum World. The springs still compressed after a hit but the body ignored that motion. It now rises and falls within the same axle travel as pitch and roll. `anka_repair.gd` checks the travel at each wheel as well as the rebound. The rear impact trial now identifies its car as a four-wheeler, as a real ride does.
## Six lighter bikes close to the eye · 2 January 2027

Went into Atum World. The Honda Vision and Wave Alpha and the VinFast Evo Grand, Klara S, Theon S and Vento S together take 472,124 triangles up close, down from 606,088. Their six bodies take 18.46 MB on disk in place of 22.85 MB. The sheets and both traffic copies stay as they were.

The rims use fewer segments and the springs use fewer steps per turn. The Wave keeps all 36 spokes in each wheel and the flap still touches the back of the plate. The Vision lost the bevel in the honeycomb behind the fan guard. Each finish has its own allowance for thinning. The Vision keeps 85,629 triangles for the reflection along its flank and the piping on the seat. The Theon S keeps 82,648 for the cowl. The Klara S keeps 80,619 to show both rows of stitches at each seat joint. The other three have 74,215 to 74,615 each.

The six recipes take `near` to build the body and sheet alone. Two builds with the CPU tracer at 128 samples gave the same bytes. `tests/special_fairings.py --dense` checked the covers, reflections against the fitted surfaces, plate fit and clearances at 25 steering angles, five stand positions and 15 body poses. At eight headings per bike the largest outline change on switching to the traffic copies stayed at 4.55 pixels at 18 m and 2.65 at 40 m in a picture 1080 pixels high. In four close views of each bike at 960 by 720, the old and new outlines differed over at most 0.54% of the area covered by either body, including the spaces between spokes.

## Collision bodies after rapid jumps · 1 January 2027

Went into Atum World. `streets/solid.gd` now retires completed jobs for departed blocks before attaching one live body per frame. Each job still waits for its worker before releasing the body. Replacing eight blocks per frame for 32 frames left 224 jobs queued before the fix and seven after it on the MacBook. Twelve scene changes left no orphan nodes. `tests/anka_solid_jumps.gd` failed before the fix and passed after it.

## Guests behind shop windows with faces · 1 January 2027

**A place can bring its own people into the rooms behind panes.** Cafés, restaurants, salons and clinics show two rows of guests, drawn at 160 pixels a metre from the coarse crowd. A head is thirty pixels high there, which is enough across a road; from the footway it is a brown oval with black hair. `fronts.guests(folder)` after `goods()` takes finer pictures of the two rows, `KIND.near.bin` and `KIND.mid.bin`, of any size. The walls look them up in place of the coarse ones, at the same two depths, so they still shift against each other and no wall looks up more than before.

They cost memory: eight of 1536 by 768 take 12.6 MB on the card packed by `tools/play/pack.gd`, and 50 MB where nobody has packed them. A picture missing leaves the room as it was, and a `plain` front has neither the pictures nor the room for them in its program, since a browser gives a shader sixteen at the most.

Not done: who stands at the counter on the back wall is still one of the coarse crowd, 5 to 6 m behind the pane. And all shops of a trade have the same guests, turned or shifted.

Went into Atum World: the call, off until a place makes it. The pictures stay with the place. `tests/anka_fronts.gd` asks for guests while pictures are missing, on a plain look, and whether walls and panes have heard of them once all are there. Which guest sits in which shop has to be looked at: without a screen nothing is drawn.

## No white spots before the leaves on a wet road · 1 January 2027

**Litter can keep out of what is mirrored on the screen.** On a wet road by day every fallen leaf had a white spot before it. The spot is not on the leaf: where a ray of the reflections on the screen passes behind a leaf, it finds nothing there, and the road takes the bare sky in its place. With `finish.litter_last = true` before `dress()` leaves and twigs are drawn after the reflections and write no depth, so no ray meets them. They wear `finish.fallen`, which hears of the same lamps and the same shade as `ware`. A place that gives `ware` numbers of its own gives them to `fallen` too.

Went into Atum World: all of it, off until a place asks. `tests/anka_finish.gd` asks what the heaps wear with and without, and whether the lamps reach them.

## Walls and panes with a program each, and what hangs on blind walls · 1 January 2027

**A plain wall no longer pays for the rooms behind its windows.** One shader drew all of a cell, paint and glass, and one drew all strips far off. A graphics card keeps room in every pixel for the longest way through a program, whichever way that pixel takes. Curtains, mirrored houses and relief had made the longest way longer, so every pixel of bare wall got dearer, and turning these things off by their uniforms won nothing back. With `fronts.apart = true` before `setup()` panes and shutters are a surface of their own in each mesh (`Cells.mesh(kind, true)`, surfaces called "solid", "panes" and "clear"), strips without an opening are a draw of their own, and each program leaves out what the other draws (`ANKA_WALLS`, `ANKA_PANES`, `ANKA_BLIND`). The picture is the same.

Measured in *Novino* on an M2 in a street of villas, walls alone, 2560 by 1440 at all lines: 73.8 ms a picture with one program, 67.0 with two, and 67.0 with the programs from before relief and curtains. Draws: 253 in place of 248, and 99 for shadows in place of 89. In the whole picture at half the lines, two programs in turns on a quiet machine: 24.7 ms, and 23.7 before relief, curtains and mirrored houses came in, where one program had taken 2.5 to 4 more.

**Blind walls have rain pipes and the caps of kitchen fans.** `fronts.fitted = true` before `setup()`, and with `carved`: some columns of wall without windows get a pipe on its collars, others a cap in each storey with the run it leaves. Both are drawn in the wall's shader with the shadow the sun gives them, and cost no mesh. Without it, no word of them is in any program (`ANKA_FITTED`).

Went into Atum World: all of it, off until a place asks. `tests/anka_fronts.gd` counts the triangles of each slot with and without, asks every strip for its program, and every part whether it hears what the walls are told.
## Bodies of towns and cars made beside the game · 1 January 2027

**A block of a town that comes in no longer holds its picture.** `solid.gd` asked each new mesh for its triangles, which means to ask the graphics card, and that answers when it is through with the work it has. In a running game this took 20 to 40 ms a block, and sorting the triangles for Jolt 7 to 17 more. With an idle card it is a millisecond, so no test without a game around it ever showed it. `town.gd` now brings the triangles of joined blocks along from the thread that reads them, and the new `sorter.gd` has Jolt sort them on another thread. The town's share of a picture with a new block went from 29 to 36 ms to 1 to 2 ms, and `fill()` from 2.5 to 1.3 s.

**The first car of a kind no longer does either.** It took 50 to 60 ms, 40 of them to ask the card for some fifty small parts. `hulls.prepare(folders)` reads all kinds from their files beside the game. A car within 8 m of the eye does not wait for that: it is read at once, so nobody walks or drives through one. Without `prepare()` everything is as before.

**What a game may have to know:** the body of a joined block comes into the world a few pictures after the block, one in each picture, the oldest first. `solid.whole()` says whether all are there, and `solid.finish()` waits for them. Kerbs of joined blocks had two bodies, one more from the copy that throws their shadow, and have one now. Towns that do not join their sections get their bodies at once, as before.

New: `town.fill_near(at, metres)` and a second argument for `ahead()`, for a jump that has nothing to hide behind. Measured in a game with 27 kinds of cars and blocks of 256 m, on an M2. `tests/anka_bodies.gd` holds prepared bodies against those made at once, corner by corner, lets blocks and cars go while a thread is at work, and fails on the code before.

## Walking around fixed objects · 1 January 2027

Atum World gained `Strollers.avoid_furniture` and `Footing.furniture_near()`. Walkers use the same circles and turned boxes as the town's feet and wheels. They choose a side before reaching a post, slow for a companion and walk back out of a blocked aisle. The option defaults to off. See the streets README and `tests/anka_pavement.gd`.
## Walls with relief from afar, and windows that people live behind · 1 January 2027

**A wall keeps its relief where its cells throw no shadow.** Past `Fronts.shade` metres, and everywhere beyond `near`, piers, ledges and balconies lay on a wall like paint. `fronts.carved(1.0)` has both shaders work out what stands out of a cell and where the sun is: the shadow under a band, a cornice, a sill or a balcony, beside a pier and in an opening, and the dark in the corner behind it. Near by only what is finer than a shadow map is drawn that way. A shadow thinner than a pixel fades and does not flicker. Worn edges are lighter, and a second word, `carved(1.0, "plaster")`, lends the waves of one scan to all walls, so that none is quite flat in a low sun.

**What stands beside a strip has to be told.** A cell knows nothing of the one next door. `python3 -m tools.fronts.beside STYLES FOLDER OUT` reads the records of a town and writes how far the neighbours to the left, to the right and above stand out, six bytes for each strip that has any. Give the file to `fronts.beside` before `setup()`. It uses the fourth number of a strip's colour, which was free, and does not change the records. A file made for other records is refused with a warning.

**Windows are dressed.** `fronts.homely(1.0)` hangs veils, curtains left half open, blinds with slats and shut curtains, in eight colours, and storeys above each other never have the same. If the sun reaches them, they are lit, as far as the reveal lets it. `homely(1.0, 1.0)` also has panes mirror the houses that really stand there, out of the map of heights (`environment/still.gd`), ten looks at most, and holds back the glare round the sun, which the small picture of the sky smears over whole fronts.

All of this is off until a place asks, and a picture without it is as before. A front that is `plain` has none of it in its programs (`ANKA_PLAIN`), whatever is asked for. Both shaders have a `light()` of their own now, Lambert and GGX as the engine has them, since only there can the sun be kept out of a part of a wall without its sky.

Went into Atum World: all of it. What it costs, measured in *Novino*, stands in `addons/anka_world/fronts/README.md`. `tests/beside.py` asks walls turned four ways for their neighbours, `tests/anka_fronts.gd` whether that reaches the cells and whether the wrong file is refused.

## Bars of gates, as those of fences · 1 January 2027

**The leaves of a gate no longer break into dashes when the eye moves.** They have their bars twice now, as the bays of an edge do: as steel near by (`Grounds.leaf_bars()`) and as one pane (`Grounds.pane_of_leaf()`), and a bar changes from one to the other where it is 0.7 pixels wide. `Grounds.leaves()` says where the two leaves of a gate hang, each with its hinge to the left, so a gate that stands open has its bars where it had them. `bars_far.gdshader` knows a third and a fourth rail and a top that rises toward the free end (`CUSTOM1`). Posts, piers, the thick bars at both ends of a crowned leaf and the plate of its lock are steel at any distance, as are gates that slide.

`build()` does this only if it is given the materials of the bars. `finish.gd` gives them, so a place need not change anything. All leaves of one form are one draw for each square of the town.

`tests/anka_gardens.gd` takes a gate apart and holds steel and pane against each other: no triangle more or less than before, each corner where it was, as many bars in the pane as of steel and in the same places. Not done: `kit.gd`'s `fence` and `railing`.

## Bars of fences that stay whole in motion · 1 January 2027

**A fence of thin bars no longer breaks into dashes when the eye moves.** A bar of 18 mm is narrower than a pixel from some twenty metres on. Some lines of the picture hit it and others missed it, and an upscaler that gathers pictures lost what was left as soon as the eye rode past. Each bay of an edge now has its bars twice: as steel near by (`Grounds.bars()`, `roadside/bars.gdshader`), and as one pane (`Grounds.pane_of_bars()`, `roadside/bars_far.gdshader`) whose shader reckons how much of each pixel the bars cover, their front and the side that turns to the eye, each in its own light. A bar changes from one to the other where it is 0.7 pixels wide (`thinnest`), bar by bar, and is never drawn by both. Shadows are always those of the steel. `finish.gd` does this for every edge with bars, so a place need not change anything.

Light that is thrown from the screen (SSIL) darkens thin steel and never reaches a clear pane, which was therefore paler by day. `finish.light()` tells the pane how strong that light is (`thrown`), and the two are now within 4 of 255 of each other.

Cost in a town with 92 bays more to draw: 0.1 ms with MetalFX Temporal at half the lines, with a control between 0.2 less and 0.1 less, and nothing that could be told from the noise with four samples and no such light.

Went into Atum World: all of it. Not done: the bars of gates, which are hinged, and `kit.gd`'s `fence` and `railing`. `tests/anka_gardens.gd` holds steel and pane against each other. It was seen failing with a wrong distance between the bars and with a colour that was not turned into light, a fault which made the first pane too pale.
## Names of shops made on the card · 1 January 2027

**`fronts.signs()` hands nothing over any more.** The picture of the names was drawn whole, asked back from the card, put together in main memory and handed over again, 60 MB for ninety names, and that made one picture of about 0.1 s. `boards.gd` now draws two names a frame on two small sheets, and a compute shader puts them into the picture and makes its smaller sizes there. `Boards.prepare()` reads that shader on another thread, and `finish.dress()` asks for it first. Without a RenderingDevice, as in a browser, the picture still goes through main memory, also in strips (`by_hand`). `tests/anka_boards_views.gd` draws both ways with a screen: they differ by 1 of 255 at the most, and each size is the mean of the one before.

Letters are cut in four sizes (`Boards.CUT`) and scaled, where a size of its own for each of ninety names took 430 MB on the card, and now it is 72 MB. Giving those back makes one picture wait for the card, and that was the last long picture at the hand-over, so they stay until the game calls `fronts.signs_done()`, where its view cuts to another. The labels go with their strip.

In a town at 30 pictures a second on an M2, the picture after the names were hung took 80 to 123 ms before, and now as long as its neighbours. The names hang after 46 pictures, where it was 14 to 20, and those pictures take about 5 ms longer. What this change does not touch: the first three pictures of a start, and two of about 70 ms (the 10th and the 18th) that come with the same town on the old engine.

**A menu board can say which menu it shows**, with a tenth value in its row, after the tint, of `things.json`. Without it the place chooses, as before.

All of this went into Atum World. Which things stand before which shop stays in *Novino* (`place/shopfronts.gd`), because its lists are about one city; a second town with shops and an older dressing would move it here.

## An even start, ninety names and whole accents · 1 January 2027

**A street no longer runs slowly for its first seconds.** A game with twenty makes of vehicle and richer light copies (`mid.glb.bin`) had 45 to 70 ms a picture for five to eight seconds, against 32 to 40 ms after that. `vehicles/distant.gd` read the copies on another thread, but it made a scene of each file to do so. That put 30 to 37 parts on the card, and each was then asked back from it. The card finishes all its work before such an answer, so the game stood still each time. The parts are now read in main memory (`GLTFState`, `ImporterMesh`). `streets/fleet.gd` reads all richer copies in one task and gives them in one frame, because a copy that is put on the card after another one has been drawn waited 26 ms for that picture. After them the bodies come, those of the makes nearest to the eye first.

**`fleet.waits` tells the truth.** It was 0 for a moment between two bodies, so a picture could be taken too early. It now stays above 0 until the last body is there. A folder with a light copy and no body is not waited for.

**`fronts.signs()` takes 96 names** (`Boards.MOST`) and not 48, and warns when a list is longer. The picture has a row of 128 lines for each name as before, so letters are as fine as they were and a short list costs what it did. Ninety names take 60 MB on the card with their mipmaps, 48 took 32 MB. The picture is put together on another thread.

**Vietnamese on boards is whole.** `Boards.fonts()` asked the plain part of a face first. That part has loose marks, so a letter with two marks was set together from pieces that lay on top of each other, and the acute or grave could not be seen. The part with the whole letters now comes first. Marks and dots that reached out of their row were covered by the next board: such writing is moved, and made smaller only if it is higher than the row. Boards whose ink stayed in its row are where they were.

Measured in one place on an M2 with Godot 4.7.2, old and new in turns, five pairs under a load of 5 to 15: the thirds of a second from the fifth to the ninth after the first jump into a street took 49 to 70 ms a picture on average before and 31 to 37 ms after, as many as later in the game. The second third took 191 to 362 ms before and 69 to 111 after, the fourth 52 to 72 before and 39 to 48 after. The nearest car had its finer form after 0.1 to 0.2 s and not after 2.3 to 2.6 s. The time until the first picture is the same within the noise. One picture of 83 to 119 ms is left about a second after the start, when the names are handed over, and one of 55 to 81 ms can come while a late body is read; the old code had pictures of 320 to 360 ms and many of 80 to 115 in the same seconds. New checks in `anka_street_life` (`coming`) and `anka_fronts` (`names`) fail on the old code or on faults put in by hand. Passed headless: street life, fronts, finish, scripts, car, bike and lot. `anka_finish` asked for the letters of Vietnamese in a fallback only and now asks for them anywhere in the face. Not run: the other parts of `tests/run.sh`, the views with a screen, the browser renderer and Vulkan.

## Cutscene staging, cooling and saved searches · 31 December 2026

Atum World gained staged shots with host-supplied actors, frames, words and cues. A stage owns its own lens, bars, curtain and optional three-light rig. Natural completion and confirmed or immediate skip release the controls before reporting the outcome. The shot language and timing come from Veil's game cinema. Portrait lighting is an independent implementation using native lamps.

Living street wrecks share one cooling circuit across road and free chassis. Save data keeps thermal state separate from mechanical power. Heavy blunt damage can stall a car even with `mortal` disabled when the host supplies a threshold. The effect uses white steam only. Pursuit now snapshots searches and outfit memory. Trip accepts optional whole-digit grouping.

Serial Godot 4.7.2 headless checks passed for staging, steam, gameplay, trip (89 checks), vehicle swaps, fighting, scripts (316 scripts and 108 shaders), cooling and street flight. The module scan passed with 43 modules. The additional street6 check failed three bumper-cover assertions on both the original and changed code. The current body paint mesh has 79,103 triangles versus the 109,201 required by the existing fascia split. Keep that separate asset issue open. No rendered judgement or full parallel run.

## Taking and riding vehicles · 31 December 2026

Atum World now swaps a stopped traffic vehicle or a standing one into Ride, with parked returns, livery and damage snapshots. Life suppresses claimed slots across refreshes. The starter supplies returned hulls and restores the model before damage. Cabinless cars, buses and two-wheelers use exterior cameras. Player fits the seat, steering and foot contacts from the scooter sheet. Wrecks keeps the bike on the ground and emits a handoff through Ride for the host's fall controller.

The invented right-hand town preserved two independently dented cars through a swap and reload. The left-hand shared fleet went from a VF 7 to a bus and an Evo200 at 40.08 km/h with 0.177 radians of bank. Additional adapter and pose checks covered the VF 9, EC Van, Klara S and Theon S. Headless checks passed for riding, player, street life, wrecks, bikes, line, gameplay, fighting, scripts and layers. Model opening and parking updates are synchronous. Bike dynamics use estimates. Real-place input, rendered fit and fall recovery still need host testing.

## Wrist orientation · 31 December 2026

Atum World now folds fingers toward the thumb side on the close Bip01 and both normalized rigs. The elbow plane controls the forearm and the middle knuckle follows its length. The 60 Hz baker preserves contact keys, optional roll and blend metadata. The headless fighting test failed against the old curl, then passed on all three rigs, including a deliberately inverted wrist as a negative control. Rendered review remains open.

## Integrated town and impact checks · 31 December 2026

Atum World now loads grouped town sections inline as well as on the worker path. The two paths produce the same triangle counts on the street fixture. Remote loading preserves original section names. Plant export keeps the unrounded coordinates of narrow lagoon triangles, and the wall test executes both trace and name checks.

The 83 kJ rear impact on the Model Y measured 185.57 mm on both the original Ocean Park solver and the merged one, just outside the existing 160 ± 25 mm check. Halving the spacing between samples on long triangles gave 183.39 mm with the same far mesh and no tolerance change. This costs additional samples during the first cached shape build per car. The two-town wreck suite passed. GPU cost and the complete parallel suite remain unmeasured.

Focused verification passed across 42 modules in three layers, 313 scripts, 108 shaders, fight replays, gameplay, spatial queries, journey, player boarding, rides using a shared fleet, vehicles, parking, street life, plant and frontage fixtures. Only synthetic headless runs and builder checks were performed here. Consumer pinning and rendered verification are separate steps.

## Shared town traffic and vehicle impacts · 31 December 2026

Atum World combines the town finish, riders, buses and VF cabins with journey, players, parking, free chassis and wrecks. A Ride can borrow Life's traffic and fleet together. Life keeps ownership of rendering, while Ride advances traffic and exposes the same model indices to collision hulls. The starter passes pedestrians to the physics tick too. Named views and legacy bonnet saves coexist.

The vehicle renderer uses the town's mid and far meshes, shadow hulls and folder inheritance. Kept the six matching Ocean Park far binaries and generator for Defender 110, Model Y, Porsche 930, Volvo S90, VW T1 and Wrangler JK. Generating all six would repeat costly skinning work on a shared 8 GiB machine. Main's plain copies are not an extra rendering tier. The overnight suite and real places still need verification.

Initial local checks passed for the street builder, streets, ride, street life, parking, bike, lot, car, vehicle, VF 7, trip, line, scripts and module boundaries. Extended tests exposed a rear impact measurement outside tolerance and different plant index widths. Follow-up verification is tracked with the integrated revision.
## Unarmed fighting · 31 December 2026

Atum World gained [fighting](addons/anka_world/fighting/README.md) for boxing and Muay Thai, with data-driven clips, host-controlled consequences, shared turns, aimed throws and optional impact effects. Godot 4.7.2 exercised a flat four-opponent fight and two southpaw NPCs on a 6° grade. The first bake exposed different shoulder and hip parents on the close rig. All three rig variants now reach the centreline on a jab. Allow roughly 140–250 ms per library bake on the M2 mini. Rendered motion, per-cast spacing, fall handoff and GPU cost still need in-place verification.

## Live mirrors in a browser · 31 December 2026

A rear-view camera could see the surface sampling the same texture it was drawing. Chrome rejected the draw on a bend in the Fort Point approach. Tracing the active sampler showed the rear view attached to the current 320 × 82 colour target. Live panes now use the separate mirror layer in Surroundings. Returning outside restores the original layer and finish. No new passes, textures or per-frame loops.

The original Model Y and right-hand-drive van failed the layer isolation test. Both passed after the change in Godot 4.7.2 on the M2 Air. The same seated approach with a clean Chrome profile went from 58 WebGL errors in the instrumented run to zero. This correction belongs to all cars with mirrors. Custom driving cameras must include layer 19 when looking through the cabin.

## Narrow strips set into streets · 29 December 2026

- A survey can now specify a strip across several street finishes. The builder cuts the running surface once and keeps its height. A crossing over a raised island still needs the existing flush correction to lower the bed. An optional list of finish names keeps the texture slots steady between partial rebuilds.
- Two test towns check the exported triangles, including a line across a change of level, overlapping strips and a sloping street. They also compare walking levels, walls and lanes with the same towns built without strips. The added work is at build time. There is no new texture or shader.
## Game and playable-show generation playbook · 29 December 2026

- Added `GAME_PLAYBOOK.md` beside `PLAYBOOK.md` to document the 7-stage story-to-game and parallel mini-series workflow (Hero's Journey source story, dual screenplay and mission-graph adaptation with continuity/spoiler ledger and mechanic-intro pacing, visual bible and shared `Camera3D` profiles, asset reuse audit, swappable Slice-1 venue shells and automated mission walker, photoreal upgrade and parallel show production, independent audits and give-back).
- Linked `GAME_PLAYBOOK.md` from `README.md`, `AGENTS.md`, `PLAYBOOK.md` and `starter/place/AGENTS.md`, and added it to `TREES` in `tools/play/engine.py` so every newly scaffolded place pins `atum/GAME_PLAYBOOK.md` automatically without disturbing existing `atum.lock.json` pins.

## A steady view through row-house windows · 29 December 2026

- Atum World now takes the curtain seed, lamp flag and type of glass once per triangle. The window maker already gives every corner the same value. Removing the tiny differences from interpolation keeps a blind in place as the camera moves.
- The rendering check probes two windows from opposite angles. On the local Compatibility renderer, 328 of 576 samples on a lit sash and 197 of 576 on a shop disagreed with their own centre before the change. All now agree in the browser shader conversion and in Forward+. There is no new geometry or texture. Time on a target GPU is unmeasured.

## Surf on bright shoals · 29 December 2026

- Atum World now shows water between moving flecks of foam where a coastal survey caught a white breaker. The existing ripple and wave samples drive those gaps.
- A fixed overhead camera checks 12 cm, 1.35 m and 24 m of water at two times. Both shallow marks lost the solid band in Compatibility and Forward+. Deep water and the oblique breaker test stayed unchanged on the local software renderers. Target GPU timing is still open.

## Stone textures between visits · 29 December 2026

- Atum World now releases stone colour and relief textures when the last user closes. The shared mesh cache keeps its levels of detail for return visits.

## Street fronts, plants and parking beside a profile road · 29 December 2026

- Atum World can now fit regional styles and surveyed roof elevations to mapped buildings. It projects surveyed parking and footways onto walkable terrain, can scatter plants within each cover type and shares a single moving Thicket between loaded profiles. The measurements, palettes, species, scans, and local corrections stay with the place.
- Existing profile and terrain packets stay valid. Without appearance settings, earlier roads keep their simple finish.

## Size key tables from their labels · 29 December 2026

- A fourth group of shortcuts could extend past a three-column legend. The requested widths are now minima. On a change of rows, measure each label with its actual keycap and font. Panels can shrink back to the requested widths when labels change.

## Browser startup errors · 29 December 2026

- Atum World's web shell stops updating progress on failure. It keeps the reason visible when a required loader script is missing or a download fails before Godot starts, including a separate boot pack.

## A shared finish gets one set of sky updates · 29 December 2026

- Rebinding a live material while streaming the next tile no longer adds work to every future sky update. In a headless stress test with two climates and a separate run of 105 visits to nine materials, the latter went from 945 recipients to nine. There is no change to shaders or the render settings.

## Local clocks and solar light · 29 December 2026

- A place can supply the wall clock hour of noon from its longitude and time zone. The sun, horizon crossings, slow time near sunset and the next light to visit follow the same offset. Existing clocks still start on solar time.

## Level floors on surveyed slopes · 29 December 2026

- Atum World's venue tool accepts a bounded correction under a measured footprint. It grades the cells supporting a floor once for feet, wheels, paving and furnishings. The author supplies the footprint and height. The builder rejects work that would displace a deck, stair, water or another floor. The two example places test packed land and Godot footing.

## Water on walking maps · 29 December 2026

- Atum World's chart now derives the wet parts of a height grid from the same water level used by the land. It draws separate channels and islands as one mesh. Each place still supplies its own paths, decks and pins.

## Keep rolling when assisted driving takes over · 29 December 2026

- A driver who is already moving down the selected lane keeps speed, position and heading on a fresh route. Parking, misalignment and a turn that the rear has yet to clear retain the slower approach. Tests use a crossing with and without a signal, an estuary and a hairpin.

## Access to a surveyed site · 29 December 2026

- The streets module can fit two driveable lanes and a parked pose to a surveyed surface, retaining the driving side and clipping each road to the connected loaded terrain. The approach, aisle and departure are world data. A failed replacement leaves the old network intact.
- Roads out of town and streets use the same pavement shader in landscape. The previous include paths still work.

## Grading a long country road · 29 December 2026

- The street compiler now clips work to the area that can touch a road, in small batches. It retains contacts at a corner and preserves the order of the original cells and survey points. Five fixture worlds yielded identical output before and after the change.

## Vehicle poses across road restarts · 29 December 2026

- Keep a still-occupied network valid for the last traffic handoff when a distant jump removes the old stretch. The old lanes free with their final owner.

## Different lengths along one road · 29 December 2026

- `tools/landscape/onward.py` accepts `lengths` by stretch id. Choose a shorter span to keep a village together and limit its transfer size without changing the default for a whole route. No new runtime data or dependency. Downstream cuts can move.
- `tests/road.py` exercises mixed spans on invented eastbound and southbound routes, a return to the default, an unchanged prefix and invalid names and sizes.

## Shared street and impact integration · 29 December 2026

Atum World now coordinates assisted parking with collision and rollover control. A shunt preserves the velocity of a car pulling off the road and releases the parking controller. Airborne cars refuse new parking requests. The compatibility renderer keeps cabin intrusion, driver movement and lighting on the same per-car materials.

The [impact lab](tools/impact/README.md#reproducing-the-contact-grid-after-asset-updates) retains the calibrated motorway grid independently of changes to distant vehicle models. The ordinary street keeps the foundation's current vehicles, glass measurements and handling options. Structural vehicle physics remains opt-in.

## WebGL integer inputs · 29 December 2026

- First-visit preparation now reads the linked program's active vertex inputs. For a disabled vertex array it temporarily supplies a matching float, signed or unsigned constant, restoring the game's original value and type after the draw. Incompatible enabled arrays are skipped.

## Local photographs · 29 December 2026

- `interface/shutter.gd` reads one frame while the overlays are hidden. A stopped renderer gives the player the screen back within two frames.
- `interface/prints.gd` stores a bounded album beside a save using `Keep`. Stamps survive when newer photos take the place of older ones. The picture suite covers both modules.

## Directions on a town's lanes · 29 December 2026

- `streets/directions.gd` reports distance to a driver's stop and the next turn. `Driver.route_to()` uses the same search as driving, with no extra vehicle or second routing graph.
- `tests/anka_directions.gd` follows a four-way crossing and a shallow fork after a bend. The streets suite runs it before the map tools.
## Data-driven line of stops and contextual lessons (`feat/next-stop`) · 29 December 2026

- `addons/anka_world/journey/line.gd`: added a pure `RefCounted` stop/step/lesson engine driven by plain-word conditions and results answered by the caller (`ask` / `perform`). Evaluates all playable stops and active steps in any order of arrival so work done early is never asked again, supports dormant data for unbuilt stops (`playable: false`) and capability-gated steps (`requires`), shows one contextual lesson at a time with `{action}` placeholders (zero key names or drawing), and persists progress and `lessons_enabled` in `snapshot()`/`restore()`.
- `tests/anka_line.gd` (registered in `tests/run.sh`): verifies `line.gd` on two invented, unlike domains — a harbour ferry run and a pottery kiln workshop.
## Serving a drink or a meal · 29 December 2026

- `gestures/serving.gd` fits a right-hand reach to the live shoulder and mouth of either shared traveller. On foot the cup stays upright in the hand. Seated, it starts at the table or in a vehicle's holder. The two grasp sizes add 2,232 bytes per player to the earlier arm clips. The prop stays down until the fingers close.
- `props/carry.gd` supplies a lidded cup and a diminishing sandwich in those grips. One mesh surface per item. Tests check the lid against the drinking point and the roll against the bite.
- `journey/trip.gd` keeps takeaway portions across travel and reload. An order can still be applied at once. Packing it instead leaves its effects until each contact, including the final one.

## A window down and an arm on its sill (`feat/hands`) · 29 December 2026

- New module `gestures`: `window.gd` opens the glass beside whoever drives and lays their near arm on the sill or holds it out into the wind, while the other hand stays on the wheel. `limbs.gd` lays an arm's turns over any pose. Moved from Wanderlust's
  native Malibu (`people.gd` `_window_pose`, `game.gd` `move_window`), where the man's elbow went through door and glass on the way. The way is new (`DriveRaise`), so are the arm in the wind and the soft start.
- `tools/people/gestures.py` and `assets/people/players/*/gestures.bin`: 11 kB for each figure beside the 2 MB that are there.
- `tests/anka_gestures.gd` measures the skin of forearm and hand against the drawn door in rest and in motion.
## Opening a saved game while plants arrive · 29 December 2026

- A first draw may now call `Thicket.fill` during `begin_bits`. The pending species stay in their queue until they can safely begin gathering. A missing species cannot cause a wait on an invalid task.
- The browser now gives optional pipeline draws a 180 ms budget after early links are complete. The remaining work continues in the background. Long individual graphics calls can still overrun a slice. This limit does not include downloading or linking the required shaders.

## Pre-warmed WebGL/Metal render pipelines in `ahead.js` (`feat/programs-and-screens`) · 29 December 2026

- `tools/play/web/ahead.js`, `tools/play/web/shell.html`: records per-program `(FBO formats/samples, VAO layout, render state, mode)` pipeline tuples alongside `programs.json` v2 and pre-warms them via 0-pixel scissor degenerate draws behind curtains with full GL state preservation, quiet skipping of unsupported formats/attributes, `fenceSync`-paced batching, a `4 s` boot budget cap (`bootBudgetMs`), open-play throttling (`LATER = 2`, skipping ticks when `rAF > 22 ms`), `progress(names)`, and `prefer(name)` for mid-trip reloads. Covered by `tests/page.mjs`.
- `addons/anka_world/display/ahead.gd`, `addons/anka_world/interface/curtain.gd`: added `ahead.progress()`, `ahead.prefer()`, `ahead.curtain_elapsed_ms()`, and `curtain.show_progress()` for >2 s scene transitions.
- `addons/anka_world/vehicles/lights.gd`, `car.gd`: added optional `glow_day` (default `true`) to gate turn-signal `OmniLight3D`s to `night > 0.05` while keeping indicator lamps blinking identically. Covered by `tests/anka_car.gd`.
- `tools/play/web/ahead.js`, `tests/page.mjs` (F1): stopped touching `READ_FRAMEBUFFER` during pipeline pre-warm and enforced the WebGL2 IDL `getParameter` pname allowlist in the fake GL test harness.
- `tools/play/web/ahead.js`, `tests/page.mjs` (F8): skipped pipeline pre-warm while transform feedback is active and unpaused, and restored non-zero sampler uniforms back to `0` before handing programs to Godot.
- `tools/play/web/ahead.js`, `tests/page.mjs` (F9): tagged each recorded pipeline tuple with its screen-density bitmask and filtered pipelines by active density before queueing while staying compatible with older 3-element lists.
- `tools/play/web/ahead.js`, `tests/page.mjs` (F4): adapted open-play throttling threshold to the machine's steady rAF frame time, added bounded postponements (`MAX_PLAY_POSTPONE = 4`) so slow machines always make forward progress, and stopped scheduling timers while the tab is hidden (`visibilitychange` resumes).
- `tools/play/web/ahead.js`, `tests/page.mjs` (F5): called `gl.flush()` after `fenceSync()`, added a per-fence timeout (`syncTimeoutMs = 2000`) that gives up optional warming, deletes the fence, releases waiters, and stops polling timers cleanly.
- `tools/play/web/steady.js`, `tools/play/web/shell.html`, `tests/page.mjs` (F7): added single-try `atumSteady.once()` with its own short deadline (`optionalPatience = 8000`) for optional `programs.json` so a 404 or hung fetch never enters the 40-try retry loop.
- `tools/play/web/ahead.js`, `addons/anka_world/display/ahead.gd`, `tests/page.mjs`, `tests/anka_browser.gd` (F2/F3): kept `drive` rows in standby on fresh starts so they can be dropped and rebuilt on return, allowed urgent `ask()` and `drop()` on `base_name` in `Ahead`, and supported multi-occasion `prefer()` for evening/mid-trip reloads.
- `tools/play/web/ahead.js`, `tests/page.mjs` (F6): hoisted GL state save/restore, scratch buffer/VAO setup, texture-unit unbinding, and `getError()` checks once per warm batch instead of per pipeline to eliminate warm-boot IPC overhead.
## Connected survey sections · 29 December 2026

- Terrain clearance respects the outgoing span of a bridge flag, leaving the bed clear up to the far bank. Painted lanes preserve odd totals, with the unassigned lane on the selected side.
- `tools/landscape/profile_links.py` writes the short measured lane continuations and splits a surveyed guardrail at a change of origin.
- At a join, a cut guardrail keeps its beam and collision wall. The player’s height selects the nearest deck when loaded roads cross. A restart leaves old traffic lanes alive through the last vehicle’s handoff.
- Surveyed shores supply lengths and directional exposure for the sound of surf. Sound rays sample triangulated ground directly. The first listen shares the frame budget, and leaving the last coast stops its breakers.
- Surveyed shores keep all four samples of the sea’s depth filter wet. The first seaside section prepares its moving water in the existing build queue and later sections reuse the lit material.
- `onward/profile_road.gd` uses the shared road, street network, footing, traffic, driver, water and browser loader interfaces. It keeps at most two active sections and one pending request. Land, route data, vehicle selection and gameplay remain with the place.

## Measured land beside a road · 29 December 2026

- `tools/landscape/profile_land.py` joins measured ground in map space even where the road bends back on itself. The terrain is stored beside the original survey. Offsets that would coincide on conversion to 32 bits are refused.
- Into Atum World went the ground and road builder, the colour option on scanned land, paint on the driving surface and the triangle contacts shared by walkers and cars. Tests use a winding mountain road and a bridge over an estuary. The place supplies its survey, plants, paint standard, materials and water.

## Measured road sections · 29 December 2026

- `tools/landscape/profile.py` packs a long surveyed road in sections and finds a station from a longitude and latitude. Adjacent sections include the same complete end row. The reader `landscape/profile.gd` keeps the deck separate from the ground, with samples of height, colour and cover to either side, road dimensions and building outlines.
- Into Atum World went the converter, the reader and tests for a high dry road and a wet crossing of the date line. Actual surveys and their credits belong with each place.
## Arrival, reversal and cancellation · 29 December 2026

A road now chooses and replaces a neighbour against the same predicted position. Jumping clears the old speed. The road releases outstanding growth, ground and edge requests on cancellation, failed reads, departure and teardown. `Roadside.along` sets the eye before splitting a sheet, handles one rail, reports outstanding work and releases the last reference to its pump. A short or rejected survey stays on the retry queue until it arrives or its stretch leaves. A thicket no longer schedules a second copy of an active square. Clearing it resets both the job and its translation.

`tests/anka_browser.gd` exercises early requests, replacement and cancellation with a local server. `tests/anka_planting.gd` checks repeated growth and a fresh visit. Both tests caught the old faults. Ring size defaults to 300 m pending evidence that a larger second ring is worth its extra temporary storage. The effects on page memory and frame time still need measurement on the target GPU.

## Whoever arrives with a stretch · 29 December 2026

A car that reaches a stretch's line before the stretch is whole stood on bare ground: no edge for 7 to 18 s and no plants for 3 to 6 s (Highway 1 in Chrome, at 55 and at 110 miles an hour alike). A slab of ground in the sky ahead was the same thing seen from the other side: the ground of the stretch behind, in its right place, over sky where the new stretch's own far ground was not drawn yet. The browser's page carries no far hills that could stand in.

- `onward/road.gd` asks for the stretch in front by time and not by metres alone. Where only `max_stretches` may be held, the one behind is let go as soon as somebody will be nearer to the one in front in `ahead` seconds (30), going on as now: `Road.sooner()`. A stretch's own ground is a rectangle, the one left behind stays near beside a road that turns, and by metres alone the next one was asked for some hundred metres before its line. On foot, driving back or towards the stretch behind nothing changes.
- New signal `coming(id)` when a stretch that travels begins to arrive. The survey of what grows is asked for then, and `Roadside.along` asks for its sheet then: both are there when the stretch is seen, not a second or two after.
- `streets/roadside.gd` lays what is nearest first. With `near` set (by `Roadside.along`: the eye) a sheet is laid in rings, `rings[0]` metres beyond its nearest point first, and each ring's rails, verge and grass stand before the next is begun. `drawn` is asked with some of a ring's places and the ring waits while the ground under them is not drawn; before, all of a stretch waited for all of its ground.
- Plants by their own reach: a planting that is seen for some hundred metres has a stretch's survey as soon as ground is drawn `near_plants` metres (128) around the eye. Only those that reach four times as far wait for all the ground they reach, since a tree on a ridge that is not drawn stands in the sky.
- Tests: `tests/anka_onward.gd` (how fast somebody goes, a jump is no speed, who is asked for at 110 and 55 miles an hour, on foot and driving back), `tests/anka_roadside.gd` (the first ring stands alone while the next waits, and in the end it is the same edge).

## The verge's colour from the photograph, place by place · 29 December 2026

One tone of gravel for a whole road is a false note in every picture: the dirt beside a road is pale where the country is dry and dark where it is damp.

- `tools/streets/verge_tone.py SHEET.json PLAN.json` reads the aerial photograph in the strip just beyond the asphalt, every 200 m of each edge, and writes `"tints"` into the sheet of `roadside.py`: what the verge's tone is to be multiplied with there. Leaves (by infrared), shade, burnt-out pixels and what is bluer than red are left out; bare pixels count alone where a place has enough of them. The light needs no dividing out on a level verge; how much brighter the photograph is than the ground's picture is taken from `colour.py`'s result beside the road. Brightness is bounded, hue stays.
- `streets/roadside.gd` gives each square of verge the tints near it, weighed by nearness: a material of the same shader and pictures with another `tone`. No new program, no draw more.
- Checked against two photographs from the ground at Bixby Creek, measured before as sRGB 150 130 100: the bare places there come out as 139 126 102.
- Tests: `tests/roadside.py` (an invented photograph with red earth in the south, pale gravel in the north and leaves over a part, photographed twice as bright as the ground's picture) and `tests/anka_roadside.gd` (redder in the south, nothing but colours changes).

## The yellow line by numbers · 29 December 2026

`line_yellow` in `streets/sheet.gd` is now linear 0.541 0.358 0.045: chromaticity x 0.433, y 0.451, 0.37 of all light. The box that the United States set for yellow pavement markings by day (23 CFR 655, appendix to subpart F, table 5, read from Cornell's copy) is 0.560 0.440, 0.490 0.510, 0.420 0.440, 0.460 0.400, and it reaches well into orange. The old tone (x 0.448, y 0.445) lay inside it too, towards that side. A line photographed on Highway 1, measured against the white line beside it, lies at x 0.427, y 0.455, just beyond the box's yellow edge; the new tone is the nearest point inside. Green over red goes from 0.57 to 0.66. `tests/anka_sheet.gd` holds yellow and white inside their boxes and an orange outside.

## Two things in the sky at a join · 29 December 2026

Also: what `Roadside.along` and the road call later (a sheet that arrives, pieces to lay, a survey to plant) knows its stretch by its instance number. A lambda that holds a stretch which has left meanwhile was an error at every call (14 in one drive of 15 stretches), though nothing went wrong.

Both were looked for as pieces begun before the world is moved and ended after it, and neither was: a roadside is laid in its stretch's own frame, and squares of plants that are half grown at a move are begun again. Tests now move the world in the middle of both (`tests/anka_roadside.gd`, `tests/anka_country.gd`).

- Two brown bands in the sky ahead of a join: the verge of the stretch behind. Sheets of neighbours overlap as their grounds do, a ground is drawn only on its own part, and the heights of the part nobody sees need not be the neighbour's. `Roadside.only` (set by `Roadside.along` to the stretch's `own`) lays only what begins there: rails and their walls by their first point, verge, tufts, posts and stones each by its place. Two halves are the whole, once.
- A slab of far ground hanging over nothing: the hills gave way over the whole box of a stretch as soon as it was shown, and in a browser a stretch is shown with its ground drawn 64 m around. `onward/road.gd` lets the hills give way only as far as `land.near_complete` says ground is drawn around the eye, and asks again in `follow()` until it is whole (`tests/anka_onward.gd`).

## A survey of plants only where somebody comes · 28 December 2026

A stretch's `growth.bin` held a byte for every cell of its whole ground: 20 MB in memory for a 5 by 6 km stretch, of which scrub and ferns are only ever asked within some hundred metres of the eye. In a browser two such surveys, and the copies made while one is read, pushed the heap up by two of its steps (344 to 495 MB), and a heap never shrinks.

- `tools/landscape/thin.py`: writes the same survey as version 3, in squares of 32 cells, only those within `--keep` metres of the lines somebody travels (`--roadside` a sheet of `streets/roadside.gd`, `--line` points). All trees stay. Nepenthe: 20.6 MB to 7 MB at 640 m.
- `planting/growth.gd` reads versions 1, 2 and 3 alike: `scrub()`, `under()`, `height()` say the same near the line and nothing far from it. Tested on the invented country (`tests/country.py` thins it along a line, `tests/anka_country.gd` compares).

A place decides whether to thin: an app with memory to spare keeps the whole survey.

`Roadside.along` lays a stretch that comes on the way only when its ground is whole (`land.complete()`): on ground still arriving the verge of Kirk Creek stood as two bands in the sky, since heights are not there before their piece is.

## A stretch's plants and roadside arrive without holding a frame up · 28 December 2026

Measured in a browser at 110 mph: one frame of 0.4 to 0.8 s at every join, and a median of 33 ms where squares of plants were grown six at a time. Natively the roadside of one 6 km stretch took 320 ms to lay, its survey 41 ms to open.

- `onward/road.gd`: `road.bits` (`display/bits.gd`) does such work `road.spend` milliseconds a frame in `follow()`, all of it in `fill()`. The survey of a stretch that streams in is sorted there, and handed to the plants when it is whole.
- `planting/growth.gd`: `open_bytes(..., bits)` sorts its trees 2,000 at a time.
- `streets/roadside.gd`: `lay(sheet, ground, true)` lays nothing yet, `more(ms)` a piece: one rail, 40 points of a verge, the mesh of one square. `Roadside.along` lays a stretch that comes on the way among `road.bits`, and the one somebody stands on at once. Laid in pieces it is the same edge.
- `planting/thicket.gd`: `"spend"` in the profile is the milliseconds a frame in which squares are grown on this thread, in pieces of 48 m, the nearest first, instead of `tasks` squares at once on others: for a browser. And the squares' zero moves with the world (`carry_over`), so squares of any width go along over any distance: `fits()` is always true, and a far ring may have squares of 384 m beside stretches whose middles lie 192 m apart.

A survey that has come is planted when the ground under it is drawn as far as plants are seen (`land.near_complete`), so no tree stands in the air over ground that is still on its way. A roadside whose sheet arrives after somebody is on its stretch is laid in pieces as well: only what is there when `along` is called is laid at once.

Checked by `tests/anka_country.gd` (scrub grown in pieces is the same, and moves by an odd distance without growing anew), `tests/anka_roadside.gd`, `tests/anka_browser.gd`.

## Plants and the roadside on a stretch that streams in · 28 December 2026

In a browser a stretch ahead is read piece by piece out of what travels (`road.incremental`, `Stretch.Reader.begin_remote`), and such a stretch came with its ground only: no plants, no picture of the forest's floor, no roadside. A page showed them on the stretch one began on and nowhere after it.

- `onward/road.gd`: where the look has `plants` and the stretch's row of `manifest.json` names `growth.json` and `growth.bin`, both are asked for when the stretch is shown, the plants stand when they have come, and the floor's picture follows. A stretch that has gone meanwhile gets nothing. `road.brings(id, file)` tells whether a stretch that travels has such a file.
- `planting/growth.gd`: `open_bytes(sheet, packed, ground, unpacked)` opens a survey out of what has travelled; `open(path, ground)` is the same from files.
- `streets/roadside.gd`: `Roadside.along` asks `road.later` for `roadside.json` of a stretch that `road.brings` it.

Checked by `tests/anka_browser.gd` (`streamed_growth`) on an invented road of two stretches.

## Nobody drives through a steel rail · 28 December 2026

`streets/roadside.gd`: `walls(sheet)` gives the rails as walls for `footing.add_walls`, one for each span between two posts, and `Roadside.along` hands them to each stretch's ground as it comes. They go with the stretch. Checked by `tests/anka_roadside.gd`.

## Green and stone as photographs from the ground have them · 28 December 2026

An aerial photograph looks straight down on lit crowns through the haze below the aeroplane. From a road the same scrub is seen from its side with its own shade in it, and was four times too bright beside a photograph from the same spot. Three words carry what a region's photographs say, each untold as before:

- `landscape/ground.gd`: `"green": [r, g, b]` among the ground's names multiplies the photograph where it is green and `"dry"` where it is not; `"stone": [r, g, b]` or `[r, g, b, share]` is the region's own rock and how much of a cliff is that. Until now every cliff was half a grey stone. `"brightest": 0.42` caps what the ground reflects at dry sand, for the paint and glare that a photograph has beside a road.
- `planting/grove.gd` and `thicket.gd`: `"tone": [r, g, b]` in the profile multiplies every leaf, near and far. Wood keeps its own.

- `water/sea.gd`: `tint` takes `"white": [from, to]`, how bright the photograph is where white water lies. Pale sand under shallow water was taken for foam.

Checked by `tests/anka_country.gd`, `tests/anka_planting.gd` and `tests/anka_swell.gd` with two invented regions each.

## The edge of a country road, and plants in fewer draws · 28 December 2026

`tools/streets/roadside.py` writes what stands and lies beside a country road from its lanes, the ground and a region's rules: a verge of gravel and grass, steel rails over a drop, delineators spaced by the curve, loose rock at the foot of a cut bank. `streets/roadside.gd` lays it in squares, one mesh a kind, and `Roadside.along(road)` gives it to every stretch of a long road as it comes. First used on Highway 1 at Bixby Creek. Checked on an invented pass with left-hand traffic by `tests/roadside.py` and `tests/anka_roadside.gd`.

`planting/grove.gd` and `thicket.gd` take `variants` in their profile: no more than so many variants of each kind. Each variant is drawn by itself near, farther and as shade, so one of each is a third of the draws in a browser. Checked by `tests/anka_planting.gd`.
## Keeping parked cars clear of turns · 29 December 2026

- `tools/streets/envelope.py` now returns all wall indices that reduce lane clearance through `Way.obstructions`. That lets a place choose a shorter parked car or move a post before building. The town check and the new query share the same limits, including known tight lanes. The source survey, choice of car and curb placement stay with the place.

## Joints of a bridge · 29 December 2026

- `tools/kerbside/street.py`: a deck takes `joints`, how wide the gaps are that part its edge, its rail and the walls on it over every row of columns and at both ends, and `panels`, the lengths that those walls are laid in and the foot of concrete that they stand on. A wall without either is one grey plane from bank to bank. They are lines a centimetre off the face in a finish that the deck has already, so no draw is added. `tests/kerb_street.py` measures them on a straight and on a skewed bridge.

## Homes on piers · 29 December 2026

- `tools/houses/homes.py`: a kind of house `mobile`, for parks of mobile homes: the floor stands 0.62 m over the ground, small windows run along the sides, and `skirt` hides the piers with boards all the way round, from below the ground up to the floor. `eaves` is a look of its own now: a flat roof that ends in a board and has no parapet. No new shader. `tests/homes.py` draws one with a flat roof on level ground and one with a low gable on a slope.
## Northern elephant seals · 29 December 2026

The [shore module](addons/anka_world/shore/README.md#resting-elephant-seals) gains
a measured elephant seal, breathing and flipper motion, and a colony that fits
the survey. One terrain-following mesh shades the sand under the colony.
Two invented beaches exercise placement, contact and the speaker.
The optional [four calls](assets/sounds/elephant_seals/CREDITS.md) come from two
CC0 field recordings. The place supplies the sand patches and visitor barriers.

## Stops on surveyed ground · 29 December 2026

- `tools/shore` builds a Land grid, colour field and batched foreground from measured outlines, lines and elevations. It reuses the terrain, street and kerbside tools. The map, profiles, stand-ins and their rights stay with the place.
- `addons/anka_world/streets/venue.gd` opens that foreground from a folder or bytes. Land, Sea, Grove, Bench, street and beach props and the player's ground now share the same deck heights, steps, clear openings and seat transforms. Hands can pick up the centres of a plate and a cup resting on the table.
- `tests/venue.py` and `tests/anka_venue.gd` try wheels and feet in a garden and at a pier. The [street guide](addons/anka_world/streets/README.md#a-stop-on-the-ground) records the measurements from nine further stops and what remains approximate.
- Review caught a missing terrain header entry that could stall a load and invisible trunks when no plant collection was installed. The reader now checks the dimensions and contiguous ranges first. The writer groups trunks by species and the reader registers a trunk only with its model. Both cases have regression tests.
- Shore venues distinguish leafy ground from bare soil in the map palette and pass the local water level to the landscape shader, including when another scene draws the sea.
- The optional `flat_water_m` style fits a submerged bed where an elevation survey filled the open sea to its observed surface. Disconnected inland flats stay at their original height.
- Given back to Atum World are the generic writer, runtime and footings, with two invented surveys. The place retains its cast, interiors, itineraries, datasets and geographic styling.

## Data-driven line of stops and contextual lessons (`feat/next-stop`) · 29 December 2026

- Atum World’s [journey module](addons/anka_world/journey/README.md#leave-a-stop-open) can leave unfinished stops open and revisit them. Guidance follows the chosen return destination across saves, then resumes in order. Progress stays intact and work done out of order still counts.
- `addons/anka_world/journey/line.gd`: added a pure `RefCounted` stop/step/lesson engine driven by plain-word conditions and results answered by the caller (`ask` / `perform`). Evaluates all playable stops and active steps in any order of arrival so work done early is never asked again, supports dormant data for unbuilt stops (`playable: false`) and capability-gated steps (`requires`), shows one contextual lesson at a time with `{action}` placeholders (zero key names or drawing), and persists progress and `lessons_enabled` in `snapshot()`/`restore()`.
- `tests/anka_line.gd` (registered in `tests/run.sh`): verifies `line.gd` on two invented, unlike domains — a harbour ferry run and a pottery kiln workshop.

## Shops and offices on their outlines · 28 December 2026

- `tools/houses/dress.py`: a house with a `ring` in place of `parts` is one block, with straight walls, courts, a flat roof and a parapet, on ground of its own. A laser survey cut into boxes makes dozens of walls two metres wide of a shop with one roof, and no shop window fits on those. It is dressed by the rules of `tools/fronts` (`unit`, `crown`, `corner`), and knows from `tools/houses` how deep its foot goes and where soil lies before a wall. `"block": true` in `choose` asks for them.
- `tools/fronts/bake.py`: a kind that `says` "office" takes only those `signs` that are `for` one, so that no baker hangs over a clinic.
- `tools/fronts/boards.py` and `fronts.written()`: the boards over the shops as one small picture, drawn beforehand, for a place that arrives while somebody drives. `fronts.signs()` draws them at the start and reads two pictures back from the graphics card.
- `awning_plain`: an awning in the one colour of its shop, without stripes.
- `tests/blocks.py`: five shops on a level road, and an office round a court on a street that climbs, half a storey in the bank.
- A building with two roofs is two blocks side by side, each with the wall between them as a wall of its own. `tests/blocks.py` has one: the higher one opens only above the lower one's roof.
- `tools/houses/homes.py`: what stands in the court of a house lies within its outline, and `told["outline"]` has no second one for it. `tests/homes.py` tries flats round a court with a shed in it, twice.

## Disjoint parked-car shelves and deferred one-shot audio (`feat/textures-smaller`) · 28 December 2026

- `streets/lot_cars.gd`: added `LotCars.car_dir(shelf, car)` and allowed `shelf` to be a folder `String` or an `Array` of folders so light parked-car parcels can live under their own disjoint path without overlapping destination vehicle parcels.
- `audio/bank.gd`, `audio/voices.gd`: `Bank.prefetch()` accepts an optional `on_ready` callback and `Bank.take()` includes `index`; `Voices.play()` replays deferred one-shot clips automatically when their bytes arrive within `150 ms` (skipping stale arrivals).

## ATEX lightmap loading and no-mipmap packing (`feat/textures-smaller`) · 28 December 2026

- `interior/furnished.gd`: `_page()` now loads unpacked baked lightmaps via `Pictures.load_texture(path, false)` so lightmap parcels support GPU-compressed ATEX (BC7/S3TC) with automatic software decompression fallback on hosts without `bptc`/`s3tc`.
- `pictures.gd`, `pictures_pack.gd`: added optional `mipmaps := true` / `--no-mipmaps` so UV2 lightmaps can be ATEX-packed without allocating unused mip levels. Covered by `tests/anka_pictures.gd`.
## Sections that take their pictures along · 28 December 2026

- `tools/streets/carry.py`: a page that fetches the far sections of a town on the way had still brought the colours and gardens of all of them with its first download, for they lie in one file each. Now each section that travels later carries its own, as two more blocks (`COLR`, `YARD`) behind the meshes of its glTF. `streets/town.gd` finds them, `streets/sheet.gd` draws them like the others and drops them when the section goes. Run it on the copy that is published, after the files of the sections were moved. An app and an older page notice nothing. `tests/traced.py` and `tests/anka_sheet.gd` compare both ways on an avenue with a photograph and on a lane without one.
- `tools/houses/planes.py` `estates()`: which houses one builder put up at once, by their width, roof and gaps, so that a court of fifty bungalows gets one paint and not fifty. `tests/homes.py` tries it on a court of bungalows with a street through it and on cabins, each beside a street where everybody built for themselves.
- `tools/houses/planes.py` `hipped()`: a house of an estate that trees hid from the survey, on its outline and under the roof that its fellows have. A row of plane trees had torn some of a court and made one of two others.
- `planting/turf.gd` asks again for the picture of a section that was not there before, in place of remembering that it had none.
## A road still ends before a stretch of its own that is broken · 28 December 2026

`onward/road.gd`: since a stretch that failed is marked, `_next()` left out one that lies in the game's own files as well. Nobody tried it again on the way, so the road did not end before it and one could drive off the ground. Only a downloaded one is left out now; `tests/anka_onward.gd` (broken) had caught it.

## A street that moves takes a look at what stands beside it · 28 December 2026

Found by a second review of Wanderlust: alleys that had been put right by 1.1 m ran into the trees and poles that had been set by them as they were. Each has a test that failed first.

- `tools/streets/envelope.py`: how far the body of a wide car stays from everything solid on every lane and turn. `posts`, `boxes` and `ribbon` make the same walls as `streets/footing.gd` and its callers. `Way.aside` finds the nearest place beside the cars for whoever sets a trunk or a post, `blocked` names lanes that have less room than they had, by place, for the numbers of lanes change with every build.
- `tools/streets/build.py`: a rule `stands` names a file that `envelope.save` writes, with what stands in the town and which lanes were tight already. The town is built, and the build ends with an error that names lane, thing and place if a car has less room than before.
- `tools/streets/build.py` `lost()`: compares with the map as it came, without `frame` and `roads`, so that it also sees outlines that were moved. A lane too narrow for a car counts too if its middle now leads through a house.
- `tools/streets/town.py`: a third number 0 in `roads` holds the joints of a drive where they are. Moved by a metre, one had come so near to a crossing that both became one.
- `tools/houses/homes.py` `lacking()`: of a wall that runs along a known house for a part of its way, the rest is left and not the whole.
- `tests/anka_hedges.gd`: a hedge grows for 3 ms in a frame, so a slow machine takes more than nine steps. The test counted exactly nine and failed on a slow runner.

## Houses that somebody measured, and the lanes beside them · 28 December 2026

Found by a review of Wanderlust. Each has a test that failed first.

- `tools/streets/build.py`: a build with `drawn` houses compares every lane and every turn with the houses of the map. Where a car had room (`ROOM`, 2.2 m) and has none any more, it stops and names lane, house and place. Two alleys had been closed that way.
- `tools/streets/town.py`: corrections `roads`, whole roads that go so many metres aside with their joints, and `frame`, all outlines of buildings inside a ring at once. In Santa Monica 247 measured houses lie 0.73 m east and 0.81 m south of the map's, and so do its alleys.
- A town with both a traced street and an outline that was shifted gave two points one number, and streets came apart. New corners are counted after the trace now.
- `tools/houses/homes.py`: a bay stands on the ground like the rest of its house, in `outline` and in `walls`. One had been able to walk behind its glass. `lacking(walls, outlines)` leaves only what a town does not have that knows the outlines, so that no wall is told twice.
- `tools/houses/planes.py` `standing()`: slopes that lie apart from a house and measure less than 9 m² are a bush or a bin.
- `tools/streets/gardens.py`: what is checked against hedges and walls is the polygon that is drawn, also that over the strip at the kerb. Between two hedges a drive or path gets a little narrower before it is left out.
- `planting/turf.gd`: does nothing before `setup()` and without pictures.
- `streets/sheet.gdshader`, `weather/wet.gdshaderinc`: a square of a number below nought was a `pow`, which GLSL leaves open. `architecture/painted.gdshader` and `roofing.gdshader` ran `smoothstep` backwards. `tests/shader_names.py` finds both; eleven older shaders that run backwards stand on a list there.

## Fronts, verges and grass as one sees them from a car · 28 December 2026

- `tools/houses/homes.py`: a front has its windows in groups of one, two or three lights, as many as fit between doors and corners; over the door a small roof on two posts (`porch`: "shed", "gable", "slab"), a window that stands out (`bay`), shutters, awnings (`cloth`), brick or boards up to the sills (`base`), the ends of the rafters below the eaves. Sides that another street runs by have the windows of a front (`seen`). `room` says how far a porch may come out.
- `tools/streets/gardens.py`: `plan(..., verge=, trees=)` lays the planted strip between a kerb and those who walk, grass or bed, or a bed round each trunk where it is paved. `streets/sheet.gdshader` draws it on the pavement, with soil and leaves on the stone beside it.
- `planting/turf.gd`: blades on the lawns of a whole town, on its hills too, out of the same pictures. `planting/lawn.gd` has `lay()` for that and is otherwise as it was.
- `tools/streets/ground.py`: with `"houses": false` the ground goes on below the outlines of the map. A house that was measured is smaller than its outline or lies beside it, and one saw the sky through the ring between them.
- `plan(..., barriers=)`: hedges and garden walls that stand there already. A drive or a path that would go through one is left out. Found by a review: a drive went through a hedge.
- `tools/streets/build.py`: `"drawn": "FILE"` among the rules names outlines that somebody measured, and those of the map that nobody draws any more. The ground is solid below the new ones and open where the old ones stood; houses that are not named stay as they are. Before, one ran into the outline of the map in a garden. `tests/streets.py` tries it, and `tests/homes.py` the hedge; both failed first.
- The small roof over a door has the colour and the cover of its house. Its colour had stood two places too early in the file, and every such roof was signal red. `tests/homes.py` asks for the colour of every roof.
- `planting/thicket.gd`: a sheet may say how much of a colour a plant takes (`takes`). Pale and blossoming shrubs had all come out the same green.
- Lawns have dry patches and bare ones. `tests/homes.py`, `tests/anka_homes.gd` and `tests/traced.py` try all of it on a level avenue with a pavement of 3 m and on a lane without one, blades on a slope of one in five.
## Astra review fixes (a–h) for browser staging, parcels, and town bytes · 28 December 2026

- **P1 a (`onward/road.gd`, `onward/stretch.gd`)**: never trim an occupied stretch before the incoming destination validates in `Road.start()`; mark failed destinations unready in `ready_stretch()` and remove `Stretch.trim_heavy()`.
- **P1 b (`onward/stretch.gd`)**: check `_preloaded_tex` for both `.webp` and `.atex` before disk in `Stretch.Reader` floor-only (Phase 3) and full-plants (Phase 5) paths so staged Highway 1 stretches keep `below` (forest floor).
- **P2 c/f/h (`onward/later.gd`)**: inspect incoming `.pck` directory entries (`_pck_entries()`) before mounting so stale VFS entries after `drop_pack()` never accept a wrong parcel; track dropped state across all proofs (only when a parcel was actually mounted, leaving local desktop folders intact); collect all `bring()` waiters (queued, in-flight, and across retries) so every caller receives its callback; unlink half-written or rejected temporary `.pck` files immediately via `_unlink_temp()`, with chunk-boundary tests (`1`, `1 MiB`, `1 MiB + 1`, `2 MiB - 55`) in `tests/anka_browser.gd`.
- **P2 d (`streets/footing.gd`)**: copy `plan.slope` (`duplicate(false)`) before erasing `y` so the caller's plan stays intact for reuse.
- **P2 e (`onward/stretch.gd`, `streets/town.gd`)**: hand `net` to `town.set_network(net)` after `town.take()` in `Stretch.take()`, and keep `_preloaded_net` in `Town.network()` until `Town.close()` so `network()` works repeatedly and `Footing._find_streets()` works after `network.json` is consumed.
- **P2 g (`streets/town.gd`)**: `Town.read_from_bytes()` accepts optional `land_bytes` and refuses clearly (`{}`) when `slope.over == "land"` without land bytes.

## CPU-copy and WASM parsing-peak reductions · 28 December 2026

Zero visual changes; reduces transient WASM linear-memory growth and retained CPU duplicates:
- `display/glb_meshes.gd`: stream mesh buffers directly via `FileAccess.open()` / `seek()` / `get_buffer()` instead of loading whole `.glb.bin` files into WASM via `FileAccess.get_file_as_bytes()`.
- `vehicles/car.gd`: read unique player `cabin.glb.bin` directly via `Bodywork.read()` in `_furnish()` instead of packing and pinning a `PackedScene` copy (shared `body.glb.bin` remains cached via `_part()`).
- `planting/growth.gd`: index `_data` in place with offsets instead of `.slice()` copies for `_high`, `_tone`, and `_cover`, and drop `_data` when `cells == 0`.
- `streets/footing.gd` and `streets/town.gd`: erase `slope.y` right after building `PackedFloat32Array`, clear `_net_ref` in `Footing.release_memory()`, and clear `_preloaded_net` in `Town.close()`.
- `fronts/fronts.gd`: release `_walls`, `_grid`, and `_strips` at the end of `begin_boxes()` and clear `_kinds`, `_worn`, `_more`, `_styles`, `_stale`, and `_made` in `release_memory()`.
- `people/player.gd`: clear `bytes`, `state`, and `doc` before loading rig textures.
- `environment/scanned.gd`, `landscape/ground.gd`, `onward/stretch.gd`, and `onward/road.gd`: add `Scanned.put_texture()`, `Scanned.release_raw_names()`, `Ground.warm()`, and `Stretch.trim_heavy()`, free diffuse images before decoding normals in `Ground._pile()`, and in `Road.start()` release obsolete distant stretch buffers before opening remote stretches via `Stretch.Reader.begin(..., consume_staged=true)` so staged files in `/tmp` are deleted as each phase finishes.

## Chunked 1 MiB parcel streaming in Later.bring() · 28 December 2026

`tools/play/web/courier.js` and `addons/anka_world/onward/later.gd`: added `atumCourier.size(id)`, `atumCourier.slice(id, start, end)`, and `atumCourier.release(buf)` so `Later.bring()` pre-sizes `/tmp/*.pck` once, streams remote parcels in 1 MiB chunks, and immediately detaches each temporary chunk `ArrayBuffer` instead of copying the whole parcel into WASM linear memory or doubling MEMFS storage. Covered by `tests/page.mjs`.

## Byte-streamed towns, sheet colours, and per-clip deferred audio banks · 28 December 2026

`audio/bank.gd`: added `Bank.open_later(index, clips_dir, later)`, `is_deferred()`, `has_loaded()`, and `prefetch()` to stream individual QOA clips via `Later.ask()` without keeping `sounds.bin` in browser MEMFS or loading unused clips. `audio/bed.gd`: defers `bank.stream()` until first audible `set_level()` on deferred banks so silent beds (`rain`, `crickets`, `horn`, etc.) stay unloaded until needed. `audio/voices.gd`: guards against `null` stream while an uncached remote clip is in flight. `streets/town.gd`, `streets/footing.gd`, and `streets/sheet.gd`: added `Town.read_from_bytes()`, `Town.set_network()` / `Footing.set_network()` (so `standing()` / `_find_streets()` never needs `network.json` on disk), and `Sheet.set_colours()` so towns can open straight from `Later` buffers without staying in MEMFS. Covered by `tests/anka_audio.gd` and `tests/anka_streets.gd`.
## Houses that stop whoever runs into them, and six faults of the way out of a drive · 28 December 2026

- `architecture/homes.gd`: `open(folder, footing)` and `begin(folder, bits, footing)` tell the ground where the walls stand, before the first of them is drawn. Without a footing one walks through the houses, as before. `anka_homes.gd` walks and drives into one.
- `streets/traffic.gd`: whoever was on the way into a lane when `stand()` closed it looks for another. Before, it drove in all the same.
- Whoever stands in their lane where they want to go has arrived. The shortest way back into a lane is 1.9 m long and led past it, and the car said that it was stuck. Whoever comes into the lane up to 12 m past the place (`PAST`) stops there.
- `streets/network.gd` `quickest()`: a lane named twice counts as the nearer. Costs are added in 64 bits, for a lane of 14 km could not be left in 32. The estimate rests on the fewest seconds for a metre between the ends of any two lanes one after the other, so that it holds for lanes that do not quite meet as well, and no town falls back to the slow search.
- Each has a test that failed first (`anka_parking.gd`, `anka_homes.gd`). Found by a review of Wanderlust.

## Out of the drive to the left · 28 December 2026

A car that was told to drive itself took the lane that lay nearest, wherever it led: in Wanderlust it left the drive to the right, went round the planted island at the end of the street in a turn that no car can make, and came back past the drive. `streets/traffic.gd` weighs how near a lane is against how long the way is from there (`PER_SECOND`). Whoever stands in a lane and along it drives on as before. New `network.quickest(from, already, to)` finds that in one search from all of them at once: 4 to 15 ms in a city of 2,000 lanes, where the nearest lane alone had cost 13 to 24. `anka_driver.gd` compares it with a search from each lane and asks for the shorter way out of a drive.

## The way back into a lane does not depend on the machine in a test · 28 December 2026

`streets/traffic.gd` `patience`: the microseconds in a step for whoever looks for their way back, 3,000 with a picture and none without. The limit had been fixed. A slow runner then looked at fewer ways a step than a fast one, `anka_driver.gd` ended elsewhere each time, and on GitHub it did not end within its 240 s.

## Coming and going without leaving traces · 28 December 2026

- `streets/footing.gd`: `add_walls` counts the same rows once. A stretch of a street that is built again whenever somebody comes back added its railings and parked cars to the ground each time.
- `onward/later.gd`: `leave(folder)` for a folder that somebody turned back from: it is not fetched on, and what came of it goes.
- `tools/streets/fetch.py` keeps no addresses, telephone numbers, web sites or parcel numbers of a county in a map: no tool here reads them. `--clean FOLDER` does the same to a map that was fetched before. Only the tags go; the outlines stay as they are. In `map.json` only the checksum changes.
- Each has a test that failed first. All three were found by a review of Wanderlust.

## Fast A* street routing, lazy lane selection, budgeted WayBack and hedges · 28 December 2026

`streets/network.gd`: replaced O(V²) linear-scan Dijkstra in `route()` with a binary min-heap A* using flat typed arrays and a strictly admissible Euclidean heuristic (`_end_at`, `_inv_max_speed`, guarded by edge-continuity and chord checks so synthetic/gapped graphs fall back cleanly to binary-heap Dijkstra). `streets/traffic.gd`: replaced repeated closure-allocating scans in `fits()` with an O(V+E) reverse-edge queue, sorted candidate lanes in `_lane_for()` before checking reachability (so first-try autopilot calls `route()` once instead of for every lane within 24 m), reused the route computed in `_stray()` on `_rejoin()`, and passed a 3 ms per-frame budget to `WayBack.think()`. `streets/driver.gd`: reused `_ends(to)` in `go()` -> `_aim(ends)`, stepped `_ends()` radii `[30, 80, 200, INF]`, and cached the chosen loose lane from `_finds()`. `vehicles/way_back.gd`: added optional `budget_usec` parameter to `think()`. `streets/footing.gd`: removed per-wall array allocations and per-block `sqrt` calls in `body_clear()`. `planting/hedges.gd`: split `_leaves_step()` incrementally across frames under a 3 ms budget in `follow()` while keeping `fill()` / `plant()` synchronous and emitting bit-for-bit identical meshes. Covered by `tests/anka_contact.gd`, `tests/anka_hedges.gd`, and `tests/anka_streets.gd`.
## The eye on foot stays on its side of a wall and out of a car · 28 December 2026

`camera/shoulder.gd` kept an arm of at least 0.48 m, so whoever stood with their back to a wall or a shut door was seen from behind it. There is no least arm any more: the eye comes up to the walker's own height as the arm goes, and `close()` says to draw a shadow only. `streets/ride.gd` told `footing.bodies` of the player's own car at height 0: in a town that lies higher, the eye went into the cabin. `anka_ride.gd` stands beside the car and against walls in both towns; both faults were seen to fail there first. Frames in a wall on foot went from 12 and 13 of 1,200 to 1 and 0. `ride.set_down()` shuts the door that somebody was getting through. Found by a review of Wanderlust.

## Views: four in a car, over the shoulder on foot · 28 December 2026

`streets/ride.gd` has `view` (`chase`, `wide`, `hood`, `seat`) and `next_view()` where it had one place behind the car; `outside` still works, and a save from before opens as it was. The eye hangs a little behind in a bend, sees along the slope of the road and opens with speed (`widens()`). New `camera/shoulder.gd` is the view of a game on foot, and `walker.gd` says which way the body faces. New `camera/sight.gd` tells a camera what stands round it, each thing as high as it is, so that a garden wall does not pull the eye in: `boom.gd` takes it in place of a function. `walking/ground.gd` and `streets/footing.gd` answer it with `sight()`. Covered by `anka_craft.gd` and `anka_ride.gd` in two invented towns: no frame in a wall in a car, at most 6 of 1,200 on foot, 0.04 to 0.18 ms a frame. `people/player.gd` is a figure for arm's length, with two people in `assets/people/players`: `anka_player.gd` runs in the suite, and `assets.gd` weighs them. `ride.swings_door` leaves the door to a figure, and `player.beside()` says where it stands for it. A player of Wanderlust had found the game stuck in first person: the only other view lay on a key that no hint named.
## Streets of small houses with true roofs and gardens · 28 December 2026

- `tools/houses/planes.py`: every slope of a roof out of a laser survey as a plane with straight edges, hips and valleys too, and chimneys. `tools/houses/homes.py`: a whole house below them, windows, doors, garages, steps, porches, gutters and vents, by kind.
- `architecture/homes.gd` draws a square of such houses in at most six calls, bit by bit if asked. New shader: `architecture/roofing.gdshader`, five kinds of roof and no picture. `anka_architecture.gd` counts its roof shader with the others.
- `tools/streets/gardens.py`: lawns, beds, straight drives and paths, lowered kerbs. `streets/sheet.gdshader` has one picture more for them, `yards`, and `sheet.gd` the folder `gardens`.
- `tools/measuring/ground.py`: a street's bed no longer reaches through a bank (`banks`) to the ground above it. Seen from above, the park over a road in a cliff had hung down in teeth 15 m deep. Under the bank itself the bed goes on as far as it is wide, so that the road's kerb stays level. `tests/ground.py` lays a wide road below a bank in both of its settings and asks for both.
- `planting/hedges.gd`: a clipped hedge ends square, its leaves lie differently on each pane with light and dark patches between, and no pale line runs from pane to pane. A hedge of four metres had looked like a loaf in a net.
- `streets/sheet.gdshader`: asphalt has two dark, smooth wheel tracks in every lane, oil between them and worn paint where they cross it; pavements have slabs of unlike age, stains, dirt in the joints and leaves. `tools/streets/coloured.py` writes how far each place is from the middle of its lane into the alpha of `colours.bin`, and takes a second colour for a kind (`--known pavement=.32,.29,.25`), so that a photograph from the air does not decide how white concrete is.
- `streets/sheet.gdshader`: a pool on the photograph is no blue ground where the town has gardens.
- `tests/homes.py` and `tests/anka_homes.gd`: a level street under a dense survey and a slope under a thin one of another datum, gardens beside an avenue and a lane. `tests/traced.py` and `tests/anka_sheet.gd` existed but nobody ran them: they are in `tests/run.sh country` now.

## What comes near a road, a few milliseconds at a time · 28 December 2026

A browser without threads built the next stretch of a street in steps of 50 to 250 ms, one a frame, and the first sea of a game took 0.8 s. Whoever drove past saw each of them.

- `display/bits.gd`: work put down in small pieces and done some milliseconds in each frame, or all at once behind a curtain. A piece may put down more. `drop()` forgets the rest when somebody leaves before it is done; without it half a place stayed in memory for good.
- `display/glb_meshes.gd` reads the meshes of a file by `tools/kerbside/mesh.py` one at a time. Godot's reader takes such a file only as a whole and copies it several times.
- `kerbside/street.gd`, `streets/bank.gd`, `streets/signals.gd`, `streets/lot_cars.gd` (`begin_beside`) and `fronts/fronts.gd` (also `begin_boxes`) have `begin`, which does what `open`, `setup` and `beside` do in such pieces. Those are `begin` and all of it at once, so nothing changes for who calls them.
- `water/sea.gd`: `Sea.ahead(bits)` makes the sheet and the ripples that all seas share while the coast is still far off. The ripples are the same to the last dot.
- `vehicles/distant.gd`: cars of a folder share their light meshes wherever they stand, and `Distant.kept(folder)` holds them while no car is there. `streets/signals.gd`: masts that are alike share a mesh.
- `tests/anka_bits.gd` builds the streets, banks, signals and cars of a flat town and a hilly one both ways and compares them, and reads their files with both readers. `tests/anka_fronts.gd` does the same with two quarters of houses.

## A road on a shelf in a bluff · 28 December 2026

- `tools/streets/bank.py` and `streets/bank.gd` with `bank.gdshader`: a bank or bluff beside a street, drawn every metre and a half out of a laser survey in a hole that the town leaves for it. A town knows its ground every eight metres, which flattens whatever climbs twenty metres in ten. The slope meets the town's own ground along its rim, or ends upright against a wall that is built there and stops cars. `Bank.Heights` tells planting tools how high it is, without drawing it. The shader takes one picture.
- `tools/measuring/ground.py`: streets with an `edge` divide the points of the grid between them by whose edge is nearest, so that a street on a shelf and one below it are both level across. `only` lays wide streets in wide beds, and `apart` allows two surveys to differ at a cliff. `banks` names the plans of `tools/streets/bank.py`: inside their outlines the ground goes on as it is outside, so that no cell of a coarse grid hangs over the edge of a cliff.
- `streets/sheet.gdshader`: `concrete_road` is a kind of its own, lanes of concrete with joints between them and across, darkened by oil and rubber in the middle of a lane. `lanes` is the size of a slab. `rim` leaves out the joint that a scan of a pavement has at its own edge, which had drawn slanting lines over turned slabs. No picture more than before.
- `tools/streets/traced.py`: a traced street may say its `surface`, such as `"concrete_road"`.
- `tools/kerbside/rails.py`, called by `tools/kerbside/street.py`: `rails` along a line (a balustrade with round-headed openings, a low wall, bars of steel), `footbridges` with ramps that wind, and `viaducts` for trains, on columns or on earth between two walls, with concrete in shade on their undersides. All of it is hard, and one passes below what stands on columns.
- `tools/houses/scattered.py`: `only` makes the houses of one part of a town, so that a game can fetch and leave a long town part by part.
- `tools/streets/build.py` cuts a large town into blocks of eight by eight sections first. Before, each section was cut out of the outlines of the whole town. The ground is the same: on three towns no cell of the levels differs and no surface by more than a hundred-thousandth of a square metre.
- `tests/bank.py` and `tests/anka_bank.gd` build a bank that climbs in a flat town and a hollow in a hilly one. `tests/ground.py`, `tests/kerb_street.py`, `tests/traced.py`, `tests/anka_sheet.gd` and `tests/lone_houses.py` cover the rest in two settings each.

## Occupied-ground road eviction, cross-road trim, Keep.aside unshut, ordered needs, and native eviction timing · 28 December 2026

`onward/road.gd`: added `occupy()` and `trim_to_current()` so eviction never drops a stretch whose `own` box holds the car or walker (promoting the occupied stretch in the 16 m seam band before dropping the other) and cross-road jumps trim non-current neighbours first; scoped `_evict_wait = 2` to incremental/capped roads so native threaded `cross()` waits cleanly without skipping `_next()` (`anka_onward.gd` / `country` and `streets` suites pass with zero skips). `interface/keep.gd`: `aside()` clears `_shut` for the safeguarded slot once the `.aside` copy is written so autosave can resume after deliberate travel. `journey/trip.gd`: added `urgent_needs()` returning all needs below `service_at` ordered by urgency for next-need fallback. Covered by `tests/anka_browser.gd`, `tests/anka_everyday.gd`, `tests/anka_trip.gd`, and `tests/run.sh country` / `streets`.

## Safe road jumps, parking rescue, courier fallback, and opt-in web caps · 28 December 2026

`onward/road.gd`: explicit `start()`, `fill()`, and `bring()` cancel any active remote `_reader` so `fill()` never spins on a remote download and `bring()` is never blocked by a paused reader's `Later` callback; added `cancel_bring()` to release superseded staging requests; `bring()` evicts non-current neighbours before fetching and `start()` evicts obsolete stretches before `fill()` so jumps stay within `max_stretches`. `streets/driver.gd`: `rescue()` handles `pull_off`/`parked`/`wait_gap`/`rejoin` when `me` is empty, clearing parking state and preserving the continuation goal. `tools/play/web/courier.js`: keeps raw `whole` bytes until `DecompressionStream` succeeds so invalid deflate falls back cleanly with `code: 200`. `landscape/land.gd` (`compress_vertices`) and `onward/road.gd` (`max_stretches`) now default to neutral opt-in (`false` / `0`). Covered by `tests/anka_browser.gd`, `tests/anka_parking.gd`, and `tests/page.mjs`.

## A page at a third of the room · 28 December 2026

`tools/play/web/publish.mjs PAGE PLACE --lean` lays only the Brotli copy of each file that has one, and `serve.mjs` hands such a page out, unpacking it on the way for whoever does not take packed files. Fifteen stretches of Highway 1 take 0.8 GB this way in place of 2.4 GB. For a place behind a slow line or with little room; an ordinary file server cannot serve it. Checked in `tests/page.mjs`.

## Seam-free compressed terrain vertices in Compatibility · 28 December 2026

`landscape/land.gd` now builds `gl_compatibility` terrain pieces with `Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES` (20 → 12 B/vert, -40% VBO) on a shared seam-free quantization grid (`X/Z` anchored to `[0, 257 * cell]` for exact `0.0 m` grid points, `Y` anchored to `[y0, y0 + 510]` on 2 m steps with bin-center snapping for `<= 0.03 mm` ULP border seams and `<= 3.9 mm` height quantization, while `custom_aabb` keeps frustum culling tight). `onward/stretch.gd` passes `look.compress_land` through to `Land.compress_vertices`. Covered by `tests/anka_underfoot.gd`.

## Two-stretch cap, piecewise streaming, and 4 ms join budgeting · 28 December 2026

`onward/road.gd` caps live stretches on web at two (`max_stretches = 2`), evicting the stretch behind and releasing its memory two frames before starting the stretch ahead, reveals incoming incremental stretches once near terrain (`1600 m`) and streets (`400 m`) are ready, and uses `Stretch.fill_near(64 m)` on incremental `cross()` instead of a synchronous full-stretch `fill()`. `onward/stretch.gd`, `onward/later.gd`, and `tools/play/web/courier.js` stream remote stretches piecewise directly to GPU textures and structs via `Later.ask_texture()` / `Later.ask_inflated()` (worker-side `DecompressionStream` for `land.bin`, worker-side ATEX split, immediate `ArrayBuffer.transfer(0)` release, zero MEMFS for big files), with a 4 ms per-frame CPU budget across `Heights.Decoder`, banded `bed` conversion, `Footing` wall sorting, `Network.Loader`, `Land._PieceBuilder` (inlined vertex emission), `Fronts` deferred far/box build, and 5 cm 2D collinearity pruning in `Dash._simplify_2d` and `interface/chart.gd`. `streets/footing.gd` stores sparse bridge overrides over `Heights` instead of duplicating the 20–35 MB height grid. Covered by `tests/anka_browser.gd`.

## Compact triangle-strip terrain buffers for Compatibility · 28 December 2026

`landscape/land.gd` now compacts piece vertices to only cells inside `own`, not `taken`, and with at least one corner above `water - 3 m`, and emits a stitched vertical `PRIMITIVE_TRIANGLE_STRIP` in `gl_compatibility` whose triangles, diagonals and winding match the triangle list bit-for-bit at ~3× smaller index buffers (~35–45% smaller GPU terrain buffers with zero visual change). Covered by `tests/anka_underfoot.gd`.

## Unchanged parts keep their address across versions · 28 December 2026

`tools/play/web/publish.mjs` now hashes each folder and `.pck` parcel under `parts/` into its own immutable `part-<hash>/` folder and publishes a map in `window.atumParts`, read by `onward/later.gd` (with string fallback preserved). Updating one place or script leaves unchanged stretches and parcels at the same URL and on-disk folder so browsers and mirrors do not re-download them. `tests/page.mjs` covers per-group reuse, hard-linking inside changed folders, expiry and URL resolution.
## An anchorage that steps in, and the seams of a tower · 28 December 2026

`tools/streets/suspension.py`: an anchorage takes `steps`, `lifts` (the bands of its pours, finish `concrete_b`) and `ribs`; a tower with `cells` shows the seams of its riveted plates on the legs that somebody stands near (finish `seam`), as strands that fade by themselves from afar. Checked on the invented strait of `tests/suspension.py`.

## The murky water of a bay · 28 December 2026

`sea.tint({"fades", "deep", "sand"})` makes a sea other than the clear one of an open coast, and a stretch passes on what `look.sea` says of them. First used below the Golden Gate, where the clear sea came out as a lagoon. Checked by `tests/anka_swell.gd`.

## A hung bridge from a sheet of its measures · 28 December 2026

`tools/streets/suspension.py` builds a suspension bridge from one sheet: towers with struts, ribs and crossed bracing, piers with a fender, two cables over their saddles with a sag for each span, hangers, the stiffening truss with the deck, an arch under the approach, pylons, the bents of a viaduct, anchorages, lamps. All solids are one painted surface. Ropes and far bars are strands: two triangles each, which the new `streets/strand.gdshader` turns to the eye, never draws thinner than a dot and a half of the screen and makes fainter instead, so a hanger at two kilometres is a steady line. Bars where somebody stands are boxes, with strands of their own for when the same place is seen from far off. Lamps are lit dots among the strands. `streets/suspension.gd` reads it. `tests/suspension.py` builds two invented bridges of unlike proportions, a footbridge over a gorge and a road bridge over a strait, and with `GODOT` set reads one as a game does (`tests/anka_suspension.gd`). First used for the Golden Gate Bridge in Wanderlust: 20,700 triangles, 2 MB, 14 draws in Chrome.
## What stands beside a street, and is hard · 28 December 2026

- `tools/kerbside/street.py`: `python3 -m tools.kerbside.street PLAN.json TOWN OUT` builds everything that stands beside the streets of a town from one plan of places: wooden poles with their cross-arms, the wires between them, lamps, stop signs, bus stops, bins, hydrants, and flat skewed bridges overhead with columns, beams, barriers, sound walls and paved banks. One mesh for each square of the town, all paint in one surface. New in `things.py`: `stop_sign`, `bus_stop`, `bin_`. `mesh.write` takes meshes without a picture layout.
- `kerbside/street.gd` shows it and tells the ground what is hard. `kerbside/wire.gdshader` draws a wire at least a point and a half broad and thinner by fading, so that it neither breaks into dashes nor turns into a rope far off.
- `streets/footing.gd`: `add_posts` for trunks, posts and columns, `add_boxes` for what has four sides. Both become walls of the ground, of which only those within a few metres are ever asked: 17,500 of them cost a car nothing. One may drive under a wall that hangs overhead.
- `streets/driver.gd`: the first narrow thing that a car meets takes its speed at once, as a house does. Before, a car kept two thirds of it past a trunk.
- `streets/lot_cars.gd`: `still` cars are walls too, for hundreds along a road, and a car without a whole model stays a light copy instead of asking for one. Whole ones that nobody is near are kept and painted anew for the next (`Car.repaint`), instead of being put together while somebody drives by. `cast` ends their shadows some way off and draws them with a tenth of the triangles, by `Distant.CAST`.
- `display/rehearsal.gd`: `Rehearsal.of(things, eye)` shows one of each kind of what is below a node behind a curtain, so that its shaders are made before it comes near. `LotCars.rehearse` and `Street.rehearse` use it. `distant.gd`: `other(folder, how)` makes the plain copy ahead.
- `planting/hedges.gd`: a noted hedge grows a third of a piece in each frame. One of sixty metres at once had held a browser up for a tenth of a second.
- `streets/signal_cycle.gd`: lights that change by the clock where nobody drives but the player.
- `tools/vehicles/far.py`: the light copy of a car no longer looks dented from ten metres. A thinned corner lies in the gap between two doors as often as not, and gave its direction and its shade to the whole door. Both are now read from the car's surface inside each triangle, and which side of a triangle is out from the order of its corners. The same triangles, a tenth fewer bytes. Every car on the shelf is made anew.
- `plain.glb.bin`, a third file beside `far.glb.bin`: some 2,000 triangles for a car a few pixels high, made by the same tool. `distant.gd` had thinned the light copy itself, which took the wheels, glass and lamps of every car beyond some 45 to 90 m. A folder without that file is thinned as before, but no further than it keeps its size, and holds only the corners it uses.
- `tools/kerbside/street.py`: the deep sides of beams under a bridge are the grey of concrete in shade, `deck.deep`.
- `vehicles/wreck.gd`: a pane faces where its area does, not where most of its corners do, and a blast breaks the windows that face the blast instead of those that face the dent beside them. A side window bursts at 55 mm instead of 60, for the crash test it follows bends this model by 60.
- `tests/anka_standing.gd` drives and walks into all of it in two towns, `tests/kerb_street.py` builds streets for them, one flat and driven on the left, one on hills.
## Leaving a charger and coming back to a place · 28 December 2026

Atum World counts the first moving frame of a trip even when the car began plugged in. A long frame only accelerates the clock for the part spent charging. Parcel overlays keep separate backing files, and a discarded parcel is fetched again. [Reproductions and scope](docs/trip-and-parcels.md).

## The rest of a folder can follow its first part · 28 December 2026

`Later.bring()` took a folder that was there for whole. With `proof`, a file in it, a page can carry the light copy of a car from the start and fetch the whole car for the street where one walks beside it. The browser test covers it.

## A download that has no line can be told early · 28 December 2026

`onward/later.gd` tries again for ever, which is right for what lies far off and wrong for somebody who waits behind a dark curtain. `silent()` gives the seconds in which nothing at all came although something failed. A slow line is never silent. The browser test covers it.

## People are let go with their place · 28 December 2026

People at the wheel and people who stand about were kept in memory for the whole game. They now go when nobody of that folder is left, about 56 MB for a café in a browser. A fleet keeps whoever drove one of its cars for as long as it exists, so that traffic that comes and goes reads nobody twice. `tests/anka_car.gd` holds both.

## Retry a rejected download · 28 December 2026

Atum World now forgets a remote stretch whose staged files could not be read. Both a direct start and an incremental neighbour load leave the manifest entry available for another `bring(id)`. Local roads retain their existing handling of unreadable stretches. The headless browser test covers both failures and checks that each retry requests fresh files.
## Living physics 12.0 · 29 December 2026

Atum World gains optional yielding front, cabin and rear members, moving wheel hubs, compliant tyres, breakable drive unit supports and bent shields that drag against static surfaces. The frame and panels share impact work and deform the same visual and collision geometry. The saved damage affects the next drive. The underlying chassis remains a single Jolt rigid body.

The [structural trials](tools/impact/README.md#structural-vehicle-physics-120) add five launches and retain the six weight trials, with matched 11.0 settings, a dedicated save and 60 Hz readings. Test fixtures stay in the review scene. Five new tests cover the shared models and playable controller. No new third-party assets. Material strengths are estimates and the target frame rate remains unverified.

## Living physics 11.0 · 28 December 2026

Atum World gains optional vehicle inertia from mass and dimensions, progressive spring and damper loading, staged roof deformation, persistent floor rail bending and fitted compartments for three stock cars. The crush solver reuses strength profiles and integrates only load-bearing columns. Earlier vehicle options and saves remain available.

The [weight trials](tools/impact/README.md#vehicle-weight-110) add six paired tests with a dedicated save and 60 Hz telemetry. The released-part damage listener stays in the review scene pending wider use. Five new tests cover the handling model, vertical impacts, internal geometry, secondary impacts and playable controls. The engine bay is visual, the vehicle is a single rigid body and the coefficients are estimates. Collision spikes can still exceed a frame budget.

## Living physics 10.0 · 27 December 2026

Atum World gained opt-in [vehicle destruction](addons/anka_world/vehicles/README.md#vehicle-destruction-100). Repeated loads buckle the skin, stress individual mounts, shed rigid panels and break the affected glass. Radiator and oil pan damage can cut propulsion. The Model Y cabin follows front bulkhead intrusion.

The [wreck trials](tools/impact/README.md#vehicle-destruction-100) add a five-car rollover into a pillar, two direct pillar strikes and matched 9.0 replays. Existing drives keep their settings. No new third-party assets.

## Living physics 9.0 · 27 December 2026

Atum World can now load more than one contact on an upright vehicle at once. Sliding impacts update their contact location. Adjacent corner damage creases the body. A damaged front wheel can lose steering, seize or detach. Front occupants can brace and receive support from a side curtain. These are optional features of the free chassis and seated restraint model.

The [motorway trials](tools/impact/README.md#motorway-90) place a five-car pileup and a three-car double impact on the service road. Detached wheels and roadside hardware can damage panels and glazing. The local avoidance policy and fixture rules stay in this test until another road needs the same behaviour. Five new test scripts cover contact balance, failures, occupants, debris and the playable controller. The simultaneous calculation saves some deformation work. Whole-scene timing can still exceed a frame budget.

## Living physics 8.0 · 27 December 2026

The [Mercado junction](tools/impact/README.md#mercado-junction-80) compares a moving side impact at matched launch speeds. The free chassis can now distribute crush between cars over successive updates and retain bent suspension links after a second strike or a reload. Reusing unchanged collision hulls and skipping empty deformation columns reduces the cost of repeated damage.

The junction adds driver and passenger frontal airbags, a second driver, following traffic, pedestrian reactions to flying debris, a separate save and paired camera views. Mirror the approach, swap the cars or switch back to 7.0 for comparison. Five new tests cover collision order and momentum, suspension, restraints, debris and keyboard trials. Large impacts can still stall a frame.

## Living physics 7.0 · 26 December 2026

Atum World gained progressive fixed-barrier loading, continuous frontal contact weights, a two-mass seated restraint, configurable walker supports, planar window cuts, tempered and laminated fracture, and persistent local fatigue in timber and masonry. A new optional gain callback lets the game muffle an impact behind a wall. Tests cover mirrored strikes, repeat impacts on a post, a glancing blow, a second vehicle, two body contexts, material response, saved damage and releases.

Mercado checks foot clearance and sound through changing gaps. Optional collision bits for held and loose pieces keep windows solid until they break and fallen masonry solid underfoot after reload. Mercado retains its three linked shop bays, test fixture markings, keyboard trials and fitted driver controls because the spans and rig are specific to this street. A second shop layout or seated rig would justify a shared authoring tool. See [impact lab](tools/impact/README.md) for controls, evidence and limits.

## Native foundation · 21 December 2026

Extracted the independent chassis response and added a camera and image measurement lab. Godot 4.7.2 on Apple Silicon passed the headless chart, camera and two chassis fixtures. No world content included.

The independent folder reader measured all 15 existing native capture frames using only the Godot executable. Output is anonymous display statistics keyed by filename.

M1 review follow-up. Standalone smoke now verifies the capture-folder CLI against a generated chart. The notice explicitly identifies the Anka World addon. No runtime changes.

## Atmosphere · 21 December 2026

Add a reusable CPU atmosphere model, GPU sky table, lighting rig and
two-region fixtures. Coefficients are Earth-like defaults, not site
measurements. The model omits multiple scattering, volumetric cloud
shadows and lunar phases. Keep the CPU and GPU equations in sync.

## Matched capture studies · 21 December 2026

Added headless comparisons of camera pose, weather, tier and image statistics. A real blank frame and synthetic pose and weather changes were rejected.

Offscreen lab support for locked displays. The headless viewport test verifies shared world, resolution, manual rendering and update mode. GPU validation remains with the game integration.

## Environment field · 21 December 2026

Added Fable’s reusable local occlusion, canopy and material conversion modules plus standalone fixtures. Regional data is excluded. Occlusion is approximate and does not simulate full indirect lighting.

## Near vegetation · 22 December 2026

Add deterministic plant assemblies, visibility ranges, debris recipes and masked ground cover. No game assets. The mask excludes registered static geometry only. Headless tests exercise data and shader loading.

Review correction. Use true 3D distances for the plant transition and actual cell bounds for culling. Check all corners after additional plants extend a cell.

## Coastal surface · 22 December 2026

Add procedural trampled and rippled sand and instanced shoreline deposits. No game data or additional assets. Includes headless and synthetic GPU checks.

## Weather shelter · 22 December 2026

Added small shared roof volumes for clipping rain and attenuating ambient sound. Headless checks exercise three rotations, overlapping rooms, a canopy, height and doorway falloff. GPU verification pending integration.

## Architecture · 22 December 2026

Integrated reusable native frame construction, pane and wall shading and entrance lights. See standalone tests for rotated and translated buildings. These are visual treatments without collision.

## Street lighting · 22 December 2026

Lit pane groups can now illuminate surrounding surfaces with spot or area lights. Entry lights optionally cast shadows within a supplied range. The standalone test covers two invented building recipes, rotation, radiance, grouping and distance limits. The cheaper spot approximation loses near-field accuracy. Shadowed glass is optional due to its cost.

## Coloured window emission · 22 December 2026

Encode the linear channel ratios once at the Light3D sRGB boundary. The peak energy stays linear. The two-recipe fixture now decodes all channels for both emitter types. It rejected the original dim, red-biased output and the full standalone suite passes after correction.

## Experimental twilight response · 22 December 2026

Opt-in logarithmic daylight response with independent sky and fill energy interpolation. Two synthetic climates exercise the CPU model. GPU appearance remains unverified.

The twilight regression now fails if either response reaches full day or night alone. Previously the test counted those samples without rejecting them.

## Atum World · 22 December 2026

Renamed the foundation and lab, preserving the addon path, rights and implementation. The world-building playbook describes reusable modules, per-project data, two-context checks and the upstream contribution cycle. Existing checkouts should update origin to https://github.com/anka-ventures-labs/atum-world.git.

The world-building playbook now identifies authorized consumers and assigns regeneration checks to their project tooling. No license or addon changes.

## Rooms and bounced light · 22 December 2026

Add `environment/bounce.gd`, a grid of light probes inside boxes of air,
traced on the GPU against a place's own meshes, and `environment/room.gd`,
which adds lamps and an adapting eye from one data record. The rendered
check holds two canopies to 0.85 to 0.99 of the form factor and a sealed
room to black. Godot's VoxelGI was tried first and gave about a quarter of
the light due.

`light_rig.gd` gains `local_level`, `sun_light()` and `sky_light()`; at the
default level nothing changes. `grounding.gd` now converts blended glass and
a masked detail layer. The lighting notes require lossless cloud decks.

## Hidden windows · 22 December 2026

The field, cover mask and room solver now wait for drawn frames through
`environment/drawn.gd`. Before, a window hidden during a redraw came back
with black ground until the sun moved a step, or for as long as the game was
paused. The rendered checks update 60 to 200 times without drawing first.

## People · 23 December 2026

Add skin, hair, eye and cloth shading for skinned characters, a tool that
derives the maps it needs from a character's own textures, a bake of shade
and curvature, and a cutter for skinned garments. Proven on made-up bodies
in two frames of reference and on seven characters in Wanderlust.
The red edge of shadows and the weight given back to distant hair are kept
mild, judged on lashes and eye sockets at portrait distance. Characters
loaded at runtime need generated tangents. See the module notes.

Review fixes for people, 23 December 2026. Rebuild character bakes for
version 2. A surface fingerprint and array lengths catch mismatched bakes
before shading. Even-width panels now straddle the centre. A flat or absent
skin sample no longer corrupts recoloured maps. Degenerate iris UVs and
directly opposed view and light vectors avoid undefined shader arithmetic.
The weave on a belt is measured round the body instead of assumed.
Regression cases cover the bake, panel, iris, tint and belt failures.

The character map test now reports the values it read when it fails, before and after the image is written. The map tool refuses numpy older than 2.3 on Python 3.14, where numpy overwrote its own inputs and returned empty skin masks. CI now installs 2.3.5.

Display, 23 December 2026. `display/panel.gd` fills a dense screen with sharp
pixels: the window takes the whole panel, 3D stays at one pixel a point and
MetalFX spatial, or FSR 1, rebuilds the rest. About 2 to 3 ms on a MacBook
Air M2. Nothing changes on ordinary screens.

## Honest frame times · 23 December 2026

`lab/pace.gd` times an offscreen study viewport by drawing each frame exactly
once. Forced draws could hide a second frame drawn by the main loop, which
made a harmless light in Wanderlust's mirrors look like an 8 ms cost. No
runtime change. Studies that timed `Capture.draw` across the main loop should
be measured again. Loops of forced draws ending in a readback were sound.

## Sharp picture review · 23 December 2026

Use Godot's fixed maximum backing scale on macOS. A 1x screen beside a
2x one otherwise opened at half size or rendered four times the 3D pixels
after a move. Keep repeated fits from adding a second listener, preserve
ordinary startup settings and avoid zero-sized narrow frames. Physical
mixed-display moves and Retina hardware still need a check.

Pace now averages the middle pair and uses nearest-rank p95. Existing
30-frame p95 values are maxima. Means are unchanged. The headless suite
including character maps passed. On the M2, Forward+ and Compatibility
kept the 1x window unchanged. Two Metal runs each matched 36 draws to
36 steps and node ticks for still, mixed and continuous texture churn.
The forced-only control drew 72 times both runs.

`display/panel.gd` turns on SMAA before the upscaler. Without it a player saw stair steps on every bright edge.

## Things people sit on, sail and look out of · 23 December 2026

`props/` holds a slatted bench, a caged lamp, a cruising sloop and the finishes they are painted in. `water/float.gd` lets a hull ride the waves that are drawn, and `water/vessels.gdshaderinc` lets the water mirror it. `camera/boom.gd` follows a person through rooms without jumping. `interior/windows.gdshaderinc` lights a cabin only through its glass.

`lighting/` gains two drifting cloud decks lit at their own height, `tools/cloud_deck.py` to make them from sky photographs, a stratospheric layer and far light for violet and blue twilight, and a meter that can heed a sunset. `people/refine.gd` rounds the parts of a character seen close up. `set_clouds()` now takes one or two decks from the tool instead of a photograph, frame and key.

## Water surface · 23 December 2026

Added `water/surface.gdshaderinc`: wind slope, ripples lost inside a pixel, mean Fresnel reflectance and a Cox and Munk sun mirror. Drawn in Malibu only so far.

## Hands and keys · 23 December 2026

`props/carry.gd` makes a half-litre bottle and a single-serve pouch in the hand's own frame. `vehicles/lens.gd` cuts a lamp's light out of the car's real lens. `interface/` draws keys, prompts and marks over things nearby. `tests/anka_craft.gd` checks these with the hulls, the follow boom and the tessellation, each in two unlike cases.

## Camera in tight rooms · 23 December 2026

`camera/boom.gd` now feels ahead of a turn, by as much as its easing lags, and tests the line to the shoulder eye instead of the one behind the head. It also feels 4° to either side: a post sliding straight across the view was not noticed until it arrived and moved the eye 0.30 m in one frame. In Malibu's café, turning at 1.0, 1.9 and 3.5 rad/s, frames with the eye behind a wall fell from 27, 13 and 12 to 0, 1 and 2 of 2,400. A fast spin beside a post can still show that post for a frame or two.

## Review follow-up · 23 December 2026

`camera/boom.gd` copes with an arm of no length. `vehicles/lens.gd` passes over holders without a mesh and surfaces that are not triangles. The glow meter's test compared a rig with itself without solving again, so it could not fail; it now does when the meter is taken out. It solves in between with the sun off the vertical, where a light has no up.

## Closed solids · 23 December 2026

`tools/solids/` makes cups, vases, basins, boards and handles as closed bodies, and `check()` finds the ones a player could see through. It comes from Mirasa's home kit (revision `9a282a1`), where a picked-up vase showed the room through its opening. `tests/solids.py` checks six solid and six hollow bodies, nineteen broken on purpose and five refused; `tests/solids.gd` opens a mug in Godot, looks into it and checks which way its faces turn. An independent review found four ways past the first version of the check; each is now a test. Mirasa still uses its own copy; moving it to this one is the next step. Darkness inside a vessel is not checked here.

## Handling · 23 December 2026

`handling/` opens doors, slides panels and sashes, draws curtains, runs taps, seats the walker and lets them pick things up. It comes from Mirasa's homes, without their screen, button and texture names: a host adds kinds of its own by extending the script. `tests/anka_handling.gd` plays two invented rooms. The second one is turned and raised, and showed that aiming only worked in rooms in line with the world. That is fixed. An independent review then found carried things reaching through walls, doors sweeping through a seated walker and a sliding panel's collider in the wrong place. A second look found a door stuck in someone who sat down in its way, things set down behind glass and curtains without a front. All are fixed, and each guard has a check that fails without it.

## Baked room light · 23 December 2026

`tools/roomlight/` bakes sky, lamps and every bounce into two pictures per page, and `addons/anka_world/roomlight/` shows them alike in Forward+ and in browsers. It comes from Mirasa's homes, without their finishes, group names and garden colours. `tests/roomlight.py` compares it with cases that have a known answer: open ground, white things in white fog, the exact share of a window, the falloff under a lamp and the light that a closed room keeps. The move itself changed no byte of two homes' drafts. On a Mac both renderers show the baked number within one step of 255; the pull request check has no graphics card and only reads the pages.

Review correction. An independent review found six faults: coloured sky and lamps lost energy, joints between unlike grids tore, light passed single sheets from behind without a word in the documentation, narrow lamps fell between samples, a moving group named `static` lost its light, and geometry far from the origin went black. A second one found that narrow lamps still vanished on grids that widen and on steep boards, that the smallest round lids stayed dark, and that fans were refused whose triangles start at another corner. All are fixed or documented and have a test. 48 lines were broken one at a time and each was noticed. Malformed shapes, normals, colours, lamps and page sizes are refused with a reason.

## Walking · 23 December 2026

`addons/anka_world/walking/` moves a body by keys or to a tapped point, and `tools/walking/` makes the grid it finds its way on. It comes from Mirasa's homes, whose momentum and gait came from Wanderlust. `tests/walking.py` compares the grid of two rooms and of a yard on three levels, cell by cell, with a walker written separately; `tests/anka_walking.gd` walks both at uneven frame rates and fails if the body is ever inside a block. A yard with a turned crate showed what level rooms with square walls had hidden: a way could cut the tip of a turned block, also of a door that stands ajar, and then stopped short as blocked. Now every step beside a turned block is tested along its length.

Review correction. An independent review found twelve faults. A tap's goal could slide along with a panel, a body on the threshold could pass through a door that shut on it, a search could cross a crack in the floor, someone could arrive at the foot of a step instead of on it, a door that opened while the walker asked for the reason still counted as shut, and the door that would have helped was not always the one named. Cracks and kerbs thinner than 25 mm counted at some frame rates only. All are fixed: floors are now compared between every two edges instead of at samples, and nothing is judged while a leaf moves. Farther than 1000 m from the origin the tool refuses.

A second review found nine more: near the tip of a turned door someone could still pass, the first cell of a way could lie across a crack, a walker arrived 2 mm below a step, a door that shut over the tapped point was not named, the grid could begin on the wrong floor, a way could end on an edge that was too high, a frame could search longer than its share, a walker set up without a grid kept the old step height, and no test noticed a step height written into the search. All are fixed. Since both reviews had found places nobody had thought of, `tests/walking.py` now also makes 30 random worlds off the grid, with steps, cracks, turned blocks and a door that shuts on the walker. More than 1,000 such worlds in the search for faults showed two more, both at the edges of steps: a walker could drift off an edge between two points of the way, and stop at the inner corner of an L-shaped step. Nobody but the author has checked this last round. 91 lines were broken one at a time and each was noticed.

## Recorded sound · 23 December 2026

`audio/` plays real recordings: banks that carry their credits, continuous beds, short sounds with distance, passing cars whose loudest moment meets the drawn car's nearest one, footsteps taken from the pose and one outdoor bus that closes behind glass. `tools/sound_bank.py` makes the bank from a recipe. Levels are written in dB(A), and a limiter catches the sum. Both have tests that need no recordings. Malibu is the first consumer, and its recordings stay with it.

## Cars from photographs · 23 December 2026

`tools/vehicles/` measures a car in ordinary photographs and builds it: camera solving with mirrored marks and published lengths, seams traced in several pictures, smooth body sheets, panels with true shut gaps, closed parts carved from outlines, sewn covers, wheels, traced shade and daylight, and one thinned GLB. `vehicles/bodywork.gd` dresses the result from a data sheet with layered paint, scanned trim and covers, real glass with sinking panes, lamps, rain, and blades that wipe it. `vehicles/surroundings.gd` photographs what stands round the car once, for its reflections. No car is named in the engine. A Tesla Model Y in Wanderlust is the first; `tests/vehicle_tools.py` and `tests/anka_vehicle.gd` use invented ones.

`vehicles/contact.gd` shoves cars aside, slides along walls and rounds posts. `vehicles/way_back.gd` plans the few arcs, ahead and astern, that bring a stranded car back into its lane. Both ask the game what is solid. A car hit square on also leaves to one side, so it is not ploughed along. Bodies are flat rectangles, so nothing rolls over or climbs.

`tools/vehicles/pack.py` takes `tone` per finish: how much the baked shading counts when a mesh is thinned. Light paint needs more of it, or each large triangle shows its own shade. Thinned corners more than 18° off their face take the face's direction, which keeps the light on tight shoulders smooth. `covered` finds corners that lie inside another part and shades them like their neighbours in the open, so a sun visor leaves no stain on the lining round it. Baked shades are clamped in the shaders, because multisampling reads past the corners of slivers and one such pixel glowed.

The tools need numpy, scipy, shapely, mapbox_earcut and meshoptimizer, and Blender for traced light. `tests/run.sh` skips their test and says so when these are missing.

`interior/windows.gd` works out each pane's plane and edges once, and `anka_window_pair()` lights a surface and its relief together. At the wheel of the Model Y a frame fell from 30.8 to 28.8 ms on an M2 at full quality, with the picture unchanged. Light copies for the car's shadow and mirrors were tried too: a fifth of the triangles saved 0.3 ms, so they were left out.

Review follow-up. `audio/passes.gd` forgets sources that have left or were silenced, and after a silence hears a car that is still on its way in. `tools/sound_bank.py` writes the recipe's SHA-256 into the bank and refuses gaps under 0.02 s, which it could search for ever.

## Starting another place · 23 December 2026

What Malibu taught is now written down and handed to every new place without a briefing.

- [AGENTS.md](AGENTS.md): the standing rules. Shared engines first, real photographs, video and data used and not looked at, improvements given back, evidence.
- [LESSONS.md](LESSONS.md) and [SOURCES.md](SOURCES.md): what went wrong and why, and where real things come from, with terms.
- `starter/new.py` writes a place that runs, walks, is photographed, tested and packaged, with a pinned copy of the engine, its tools and these rules.
- `tools/play/`: the pin, the test runner, the picture check and the Mac package, from Wanderlust. The pin tool is new in Python and also carries `tools/` and the rules. Wanderlust keeps its own version 1 pin.
- The playbook lists what still lives only in Wanderlust and what stops each part moving.

`tests/starter.py` starts a place from the working tree, edits, upgrades and downgrades its engine copy, and gives the runner and the picture check things they must refuse.

The first new place showed a pale strip under the horizon at night: `sky.gdshader` drew the land there with a constant. The rig now lights it
with the same sun, sky and moon, from the profile's `land` reflectance. A place with its own `sky()` is unchanged.

## Weapons · 23 December 2026

`weapons/` fires a shot: a bullet slowed by measured drag, pulled down, blown sideways and traced along its real way; a sight zeroed for it; a bolt-action or self-loading action that neither loses nor makes rounds; recoil from momentum; and the supersonic crack for one listener. The first data sheet is a suppressed .300 Winchester Magnum sniper rifle with a source or the word ESTIMATE beside each number. `tests/anka_weapons.gd` compares two unlike loads with an independent calculator and one with a published supersonic range. 54 lines were broken one at a time; one went unnoticed because it only saves work. A trial in Veil of the Mandate replaced its instant ray and showed that a game saved during a reload lost the magazine, which is fixed and tested. Bullets still stop at the first thing they meet.

`tools/weapons/dress.py` turns an openly licensed gun model into an asset: metres, a level barrel, named moving parts, no brands, and new surfaces whose wear and dirt follow the shape. The first recipe is a bolt-action rifle in a chassis by awakov_dawid, CC BY 4.0; the built model stays out of the repository. `weapons/moves.gd` works its bolt, magazine and trigger from the action. A trial in the first Veil of the Mandate put it in the player's hands and on his back in place of boxes. `tests/weapon_dress.py` runs the tool on a block made in the test, and `tests/anka_weapons_views.gd` draws a model under the repository's own sky.

Review fixes. The last ray stops at range or expiry and catches a crack just before impact. Shots starting inside a solid hit it immediately, so exclude the shooter. The model tool bounds reads to each buffer view, rejects missing part prefixes and corrects winding and tangent frames on mirrored parts and turned tubes. The GPU test creates its folder and checks for repeated frames and failed writes.

## Shared assets · 23 December 2026

`assets/` holds things that any place may use, each with its credits: the Model Y Performance with its cabin, 40 everyday sounds from 51 CC0 recordings, and two cloud decks, all from Wanderlust. `recipes/cars/model_y` builds the car from its measurements. `engine.py add` carries one of them into a place under the same pin and `drop` takes it out. Building the car again from here gave the same body but a slightly different cabin: the one that Wanderlust shipped was older than its own recipe. The cabin here is the rebuilt one, whose rear door trim runs smooth, and it passes that game's nine car tests.

`tools/polyhaven.py` finds and brings any Poly Haven scan with its true size, makers and hash, and restores the same bytes elsewhere. `environment/scanned.gd` lays a surface at the size it was scanned. Wanderlust's own copies were shrunk for a browser and are not here for that reason.

`tests/assets.gd` opens every shared asset and refuses one without credits. `tests/polyhaven.py` runs the tool against an invented library. A trial place showed the car on scanned asphalt between scanned walls. `check.py` now imports pictures before it runs tests.
## Measuring · 23 December 2026

`addons/anka_world/measuring/` tells what a finger points at, holds a tape between two such points and judges whether a piece of furniture would fit; `tools/measuring/` makes the compact surfaces it reads. It comes from Mirasa's homes, without their furniture, words and buttons. `tests/measuring.py` compares a room and a yard, 150 rays each, with a ray caster of its own and judges 187 pieces of furniture from points 2 cm apart. The yard is turned, moved and nested and has a wall that follows no axis: the first version bent such a wall by up to 14 mm and moved a corner beside it along the wall. Both are fixed. Each guard was broken one at a time. The first round showed that two halves of a rectangle lying over each other passed for a whole one, and that 27 guards had no test. Now each is noticed. Random rooms, 13 sets with about 6,500 verdicts, showed that a narrow open side was judged by the nearest 5 cm cell, which may lie in the piece itself: now by the cells around the point where somebody would stand.

Review correction. An independent review found twelve faults. For anyone who measures: a wall that is 2 cm out of line on 2 m was flattened, thin strips and rods could vanish, a tape could be straightened onto glass, and a slanted wall within 3 cm was not always found. For furniture: somebody could come in through a wall within a metre of the entrance or up a high step there, a door's tip came closer than 1 cm, a piece pushed up a step kept the lower height, a narrow open side depended on the millimetre, a floor's end was read past its edge, a low ceiling was no obstacle, and quarters did not count down. A model hidden as a whole still answered, one below a plain node failed, and the example in the README did not run. All are fixed and have a test, which also runs the example word for word. Doors do not count for the way to a piece, and a table's outer edge is no corner: the README says so.

A second review found seven more, one of them new: a tape could leave a desk for a wall that does not touch it. A high step right beside the entrance still let people up, a narrow open side still depended on the millimetre and the end of a floor was still read past its edge, a thin rail vanished beside another one, a sliver passed for half a rectangle, cloth answered for a hidden model, and a node that had been removed broke the next ray. All are fixed and have a test. The tests now also throw rays at heaps of small and thin things. Nobody but the author has checked this last round. 126 lines were broken one at a time and each was noticed, and random rooms gave another 3,700 verdicts without a fault.

## Weapon roster, picked and not built · 23 December 2026

`tools/weapons/models.json` lists 44 openly licensed models for a roster of modern and Chinese weapons; six were downloaded, hashed and drawn. `tools/weapons/look.py` fetches one, lists its parts and shows makers' names, some of which exist only in the normal map. Tried on four guns, no automatic test. No new weapon can be used yet: A handoff, since replaced by `tools/weapons/ROSTER.md`, said what came next.

## A carbine that fires · 23 December 2026

Into Atum World: `dress.py` keeps a maker's own paint, picks parts out of a joined mesh by boxes and makes painted lenses clear. `action.gd` has single, burst and automatic fire, at the same rate at any frame rate. New are `flash.gd`, `cases.gd` and `dot.gdshader`, the sheet `carbine.json`, the recipe `carbine.json` and `assets/sounds/guns`. `tools/sound_bank.py` reads 32-bit float recordings and takes one file out of a large archive on a server. Existing callers of `trigger()` and `pose()` need no change, and the sniper rifle builds to the same bytes as before.

Checked: `tests/anka_weapons.gd` and `tests/weapon_dress.py`, with faults put in by hand, and `tests/anka_weapons_range.gd`: 28 rounds, 28 holes, 28 cases. Pictures were drawn with Mesa's software Vulkan. A close look found two makers' marks that the first survey had missed. Not checked: a real graphics card, the lower quality level, the sound by ear, and flash, cases and gun against photographs. No independent review yet.

## An AK · 23 December 2026

Into Atum World: the recipe `ak.json` and the sheet `ak.json`. `moves.gd` rocks a magazine out and turns a selector, `cases.gd` can throw forward, and `dress.py` leaves out pieces shown beside a gun. All are settings, and without them nothing changes. `tests/anka_weapons_range.gd` now also changes the magazine and counts that no round is lost.

Checked: both rifles through the whole range, tests with faults put in by hand, and a close look at every side for makers' names. Its shot is the .223 recording as a STAND-IN. The same is unchecked as for the carbine.

## The whole weapon roster · 23 December 2026

45 weapons for all 42 roles: pistols, submachine guns, shotguns, rifles, machine guns, launchers, grenades, knives, clubs and Chinese swords and polearms. `tools/weapons/ROSTER.md` lists them with their makers, and says which are weak and what is missing.

Into Atum World: `blade.gd` with `swings.json` (hand weapons), `thrown.gd`, `blast.gd`, `burst.gd` (grenades, launched rounds, rockets and how they go off). `action.gd` has tubes, revolvers, break-open guns and barrels that spin up. `moves.gd` moves any part by tracks in the sheet. `flight.gd` fires pellets and patterns. `cases.gd` has hulls. `dress.py` reads every kind of source met so far, picks, moves, copies, thins, and makes simple blocks. `build.py` builds all, `inspect.gd` draws one from every side. 25 more sounds in `assets/sounds/guns`. `tests/assets.gd` lets in CC BY sounds that show their credit.

For anyone who uses it: new settings only, except that `Moves.open` may be a share, and that `tests/weapon_roster.py` holds every recipe and sheet to a credit and a source for each number. The sniper rifle of pull request 20 built to the same bytes when last compared.

An independent review reproduced twelve faults in the engine. A game that pulled the trigger from `fed` got two bullets a round, turning the selector did not stop automatic fire, a reload asked for from `fired` ended differently on four guns, poles passed through anybody within a metre, a grenade fell through a rising lift and out through a wall, tapping the guard parried everything. All of these are fixed and have a test. A second look found that the fixes let a blade strike somebody who had been freed meanwhile, and a gun saved with its last case half out come back stuck: fixed too. For existing callers one order changed: a self-loading gun is already busy when `fired` goes out.

A second reviewer held credits, marks, data and tools against the sources and found no wrong credit or licence. The test that should have noticed one could not: it does now. Lettering that had only been smeared was filled, makers' names left the names inside the built files, and `build.py` survives a broken download.

Found on the way: a survey by name and licence is not enough. One model with a clean licence carried the file names of a well known game and was refused. Makers' marks hide under rails, on magazine floors and in normal maps. A heavy chop with a pole passed fifteen centimetres beside what was aimed at, until a test asked every swing to meet it. Thinning a mesh that its maker had cut in pieces opened cracks.

Not checked: see `tools/weapons/ROSTER.md`.
## Streets from the map · 23 December 2026

`tools/streets` turns a piece of OpenStreetMap into streets, kerbs, pavements, paint, crossings, buildings, footing and lanes, on either side of the road
and on slopes. Corrections by map name replace stock widths and heights, and the report counts what is still a guess. `streets/` shows it in sections, walks on
it and runs traffic with junctions, lights and narrow vehicles that filter. A new place stands in its streets as soon as `data/town` exists.
Malibu's own extractor and one-road traffic stay where they are.

- `streets/driver.gd` and `vehicles/drive.gd` are the player's car: by hand, shoving others aside, driving itself to a point, and out of trouble. The driving is
  Wanderlust's, step by step the same to a millionth of a metre.
- `walking/`: `walker.jump()`, `plant.gd` for shoes on kerbs and stairs, `vault.gd` for rails and roofs. All from Wanderlust.
- `starter/new.py` takes the starter from the commit that it pins, not from the clone's files. `engine.py` renews itself with the pin.
- `walking/walker.gd` slides along walls that are not boxes when its ground offers `slide()`. Nothing changes for other grounds.
- `tools/polyhaven.py` tells Godot to make smaller copies of each scan. Without them surfaces glittered from ten metres on. Folders brought earlier: remove the
  surface's folder and get it again.
- `engine.py` overlooks `node_modules`, which npm puts beside the pinned tools. A place started earlier copies it once by hand:
  `cp atum/tools/play/engine.py engine.py`.

## Maps from open buckets · 23 December 2026

`tools/streets/overture.py` brings a town from Overture's open files, with Google's and Microsoft's outlines where OpenStreetMap has none, and `raster.py` estimates
heights from Google's height raster and prints how they compare with those that are known. `build` cuts sections out of columns and asks an index for walls near a lane: a
quarter of 5,839 buildings in 2,080 sections took more than nine minutes without end and now takes two and a half. Moved here from the second place, Hanoi.

## Looking through the photograph · 23 December 2026

`tools/vehicles/look.py` draws a car from ten sides and through the solved camera of each photograph, beside and over it. It takes about a minute on a software renderer.
Review corrections. Two independent reviews found 27 faults, which the entry above already takes into account. The last ones: the builder now knows its own towns by a
mark in `town.json`, a car stays out of corners where its body would cut through a house, self-driving reaches the end of every lane and cannot ask for rescue for ever,
traffic sees the player's car at any height above the sea, nobody who waits in view vanishes, a walk never starts in a closed yard of any size, houses with a missing corner
are left out and named, and several lanes with the same arrow all turn. Each has a test that failed before.
The author's long runs after that showed two more, which nobody else has checked: a car on a short side branch whose tail still filled the lane behind it was not counted,
which closed a ring round a block in Amsterdam, and two turns from one lane that part and cross again inside a wide junction did not know of each other.

## Whole cars, rain and drawn traffic · 23 December 2026

A new place gets a car, traffic and rain from these without writing any. All come from Wanderlust, freed from its coast and tested with a second, made-up car.

- `vehicles/car.gd` opens a car folder as one node: wheels that roll and steer round one point, springs, doors, windows, lamps, and for the player's own the cabin, mirrors, screen, wipers and wet
  glass. `lights.gd`, `mirrors.gd`, `wipers.gd` and `glass_rain.gd` read what they need from the sheet, which gains `size`, `lights`, `cabin.eye` and `cabin.rain`.
- `streets/fleet.gd` draws traffic with such cars. Their wheels and springs go with the steps of the traffic, so they move alike at any frame rate. `driver.gd` gains `blink()`.
- `weather/rain.gd`, `wet.gd` and `wet.gdshaderinc`: falling rain, wet surfaces made from any standard material, puddles.
- `lighting`: a covered sky without a picture is the CIE standard overcast sky. It was black. Light that is set only once is drawn with its own sky table: shade was nearly black before. The fixed warm fill of
  `bounce_day` now dims and turns grey under cloud. Clear skies look as before. **A game that shows rain will look cooler and a little darker in the shade: compare its rain views when it takes this.**
- `tests/run.sh` runs four parts beside each other, in 1 minute 20 instead of 7 on an M2. `tests/run.sh streets` runs one. Nothing was taken out. An `ERROR:` in
  any part now fails the run, whoever prints it, and a run that is stopped takes all its processes with it. A car can be opened
  again as another one, and wet copies take up pictures that are still being made.

## What every game needs · 23 December 2026

The starter is a whole small game now, so that a new place writes none of this again. All of it comes from Wanderlust, freed from its trip.

- `interface/`: `keys.gd` (one list for keys, hints and guide), `keep.gd` (saves), `photo.gd`, `dial.gd` (time and rain), `curtain.gd`. `lighting/clock.gd`. `audio/radio.gd`, `car_sound.gd`, `air_sound.gd`.
- `streets/ride.gd` puts car, driver, traffic and their drawing together: a car parked at the kerb, somebody who gets in and out, the seat and the view from behind, self-driving, rescue, saving.
  `streets/dash.gd` draws the car's screen with a map of the streets around.
- `streets/footing.gd` has `bodies`: cars that nobody walks through. The light rig no longer warns when the sun stands straight overhead, as it does in the tropics.
- `starter/`: `main.gd`, `hud.gd` and `ears.gd` use them. Places that exist already keep their own files and can take over what they want.
- `vehicles/glass_rain.gd` `follow(speed)`: for a game that steps its own wipers, so that a save or a pause holds them.
- After review: a save that is damaged, from a newer version, not readable or not movable is never lost, and one that lacks something is filled up from what the game would save
  now. A car whose files are gone stays in the save. Nobody gets out into a wall, a post or another car (`footing.gd` `room`), and no car is set down on somebody or in the traffic.
  Nothing is saved over a save that this game did not get to read, and no traffic drives into town where a car is parked.
  Cars without doors or screen, held keys with Shift, and radio pieces that ended while they faded work too.

## Real cars in the traffic · 23 December 2026

The other cars on the road were copies of the player's, or shapes made by hand. Now they are five real models by people who share their work.

- `tools/vehicles/adopt.py` turns an openly licensed car model into a car folder: true size, wheels that roll and steer, lamps by side, dark cabin, hidden parts gone, shade baked. A car is a
  recipe in `recipes/cars`, without code. It refuses another file, a licence that forbids changes or sale, a part without a rule and a wrong size.
- `assets/cars/`: `volvo_s90`, `porsche_930`, `defender_110`, `vw_t1`, `wrangler_jk`. All CC BY 4.0. **A game that carries one must show its credit:** `fleet.credits()`, which the starter shows
  beside its guide.
- `streets/fleet.gd`: `beside()` puts every car that lies beside the player's into the traffic, and `ride.gd` uses it. `dress()` and `show_rows()` draw cars that a game moves by its own rules.
- `vehicles/lights.gd`: `own_turns` for indicators that are lamps of their own, `day` for cars from before daytime lamps. Cars without a cabin are dark inside (`lined`), and
  their far windows no longer show through the near ones, which also clears the glass of a Model Y in traffic.
- `tools/vehicles/plates.py` draws a country's number plates, and every car in the traffic wears another one. `adopt.py` lays a plate flat against a car that has no place for one.
- Existing places see no change until they add a car.
- `sheet.json` has `ends`: how far the car reaches ahead of the middle of its axles and behind it. The traffic keeps the same room on both sides of a point, so `fleet.gd` now sets the middle
  of the body there. Before, a Defender stood 31 cm too far back in its room. `show_rows` takes that point too.
- After review: a car that a saved game put elsewhere reckoned its speed from the jump, −2,216 m/s in one case, and bowed and lit its brake lamps. `car.put(speed)` sets it down
  at rest on its springs, and `fleet.settle()` does so for all: a game that puts its traffic back from a save calls it. Two cars could wear one number if their ids were words. A credit names the address of the licence too, and stands above the starter's hints. The credits travel
  inside the app: **add `*CREDITS.md` to the `include_filter` of a place that exists already.** `package_mac.py` says so. `adopt.py` checks a file before it reads it, and says what is wrong with it.

## One fleet, fewer draws, hazy skies · 23 December 2026

A second look at what the first large town asks of an engine: Vinhomes Ocean Park in Hanoi, 5,800 houses, 75 vehicles moving and 130 parked. Its own copies of `car.gd`, `dash.gd` and the number plates never reached
main and are gone.

- `streets/fleet.gd`: set `near`, and past it all cars of one folder are one draw, with paint, lamps, blinkers and number (`vehicles/distant.gd`). `standing` for cars at the kerb, `riders` for whoever sits on two
  wheels, which lean, `size` for a shape borrowed from another car. Bodies are read on another thread. **Nothing changes for whoever does not set `near`.**
- `tools/vehicles/far.py` makes the far copies. It first leaves out what nobody sees from outside and then never strays more than 15 mm, 4 mm on paint: the first version let grilles and chrome grow into white shards across
  the doors. The six shared cars have one now.
- `tools/vehicles/plates.py`: `front` for countries whose front plate has another shape and the same number, `fine` for smaller pictures. `Fleet.plates()` gives images now, not textures. `car.open` takes both.
- `streets/ride.gd`: a stalk that goes back by itself, hazard lights, a view over the bonnet, a camera arm that eases past walls, hands that take a moment, a soft way out, `rescue(to)`, traffic that the game set up. `dash.gd` shows what
  is behind in reverse, and a goal by name. `lights.gd` knows a third brake lamp, reversing lamps and lamps for a whole side.
- `streets/town.gd`: `block`, `together`, `without`. Sixteen sections are one mesh, and with `paving.together()` all level ground in it is one draw. In four street views of Ocean Park 2,765, 2,814, 2,022 and 648 draws became
  1,258, 1,133, 631 and 357, shadows included.
- `streets/footing.gd`: `furnish()` for posts, benches and trunks by the ten thousand. `streets/buses.gd`: buses on a round of stops.
- `lighting`: `scattering` 2 and `aerosol_angstrom` for haze, checked against photons counted one by one (`tests/sky_photons.py`), and `distance` with `rig.toward` and
  `anka_distance()` to draw the same air before everything else. A sky with an aerosol depth of 0.45 was a third as bright as it should be in red. **Clear skies look as before: 1 stays the default.** `mie_extinction` and `mie_scatter` of `atmosphere.gd` are colours now, no single numbers.
## People at the wheel · 24 December 2026

The cars of the traffic had dark glass and nobody in them. Now ten different people drive them, and one sees them through the windscreen and the front windows.

- `assets/people/rocketbox`: five women and five men of Microsoft Rocketbox in a driving pose, 0.35 MB and about 5,000 triangles each, in one draw. **MIT: the notice in its `CREDITS.md` must
  come with the game.**
- `tools/people/seat.py` puts any person of that skeleton at a wheel, at handlebars or on a chair, from a recipe with points in metres. Hands close round what they hold.
- `people/seated.gd` draws them. The head follows the bend, and glances at the mirror every seven seconds.
- `streets/fleet.gd`: `drivers`, `kerb` and `people(folder)`. `streets/ride.gd` uses everybody in `assets/people` by itself. `vehicles/car.gd`: `{"driver": folder}`, on the right where people drive on
  the left.
- `sheet.json`: `driver` says where the eyes are, and `ahead` of a glass how clear it is in front of a pillar, so that the back of a car stays as dark as before.
- Tail lamps no longer glow into the cabin of a car without one.
- Existing places see no change until they add the people. Without them the glass is as dark as before. A car whose `sheet.json` does not say where the
  eyes are stays dark and empty as well.
- `tools/play/package_mac.py` puts `NOTICES.txt` beside the app: the place's list of sources, the credits and licences of everything in it, and Godot's own. Nobody could open what is packed inside.
- An independent review found that last one, a crash on car sheets from before today, and a person whose limbs are quite straight at rest coming out broken. Each has a test now.

## Things on the forecourt · 24 December 2026

A charging post and a petrol pump measured from photographs, and the tools that did it, for whatever stands in a street.

- `assets/forecourt/charging_post` and `assets/forecourt/fuel_dispenser`: no downloaded mesh, no photograph and no credit to show. The pump's prices, number, colours and name are
  pictures that `recipes/forecourt/fuel_dispenser/picture.py` draws for a place.
- `props/cable.gd`: a cable or hose between two ends that falls, lies on the ground and comes to rest. `around()` finds its way past a car.
- The Model Y's sheet has its charging port: the front piece of the left tail lamp, where the owner's manual has it.
- `props/fixture.gd` stands them: `without`, `pigments`, `pictures`, `part()`, `point()` and `light()`. Copies share their meshes.
- `vehicles/bodywork.gd` has a finish `print`: a picture that is lit where its alpha is low. Cars see no change.
- `tools/solids/measured.py` solves cameras and measures together and flattens a face into a drawing. `field.py` makes closed bodies from rules, with finer steps where asked, and `tube.py`
  has `cable()`.
- `tools/vehicles/pack.py`: `seams`. Thinning weighs shading by area and gave up the narrow dark row along a gap, so its dark ran across the next wide triangle. Off by default: cars come out as before.

## How a shot feels · 24 December 2026

The weapons had right numbers and played flat. This is what lies between the trigger and the hit, with a sniper rifle as the first example.

- `weapons/aim.gd`: how somebody holds a gun. To the eye, breath, wander by stance and effort, holding the breath, the lag behind a quick turn, steps, and a kick that comes from momentum, so a pistol
  and a .50 differ without tuning. The three scoped rifles show more of it by `hold.feel`, set by eye.
- `weapons/scope.gd`: the picture through a telescopic sight, with marks of true angles, power, turrets that click, and the shadow that closes in when a kick takes the eye from the tube.
- `weapons/wake.gd`: the bent air behind a bullet, which shows where a miss went.
- `weapons/impact.gd` and `surfaces.json`: dust, chips, sparks, a column of water and marks that stay, on fourteen kinds of surface, by energy.
- `weapons/report.gd`: a shot as it is heard at the muzzle, beside the way of the bullet and far off, and what it hits, each when the sound arrives.
- `weapons/jolt.gd`: a blade stands still for a moment when it bites, and a blast is felt when its wave arrives. `weapons/trail.gd`: the smoke behind a rocket.
- `weapons/hands.gd` and `assets/hands`: two arms, in three sets, that hold every weapon and work it: bolt, slide, pump, magazine, shells, cylinder, crank, swings and throws.
- `tools/weapons/hand_poses.py` measures how hands lie from photographs: 314 hands from 269 public-domain pictures, looked at one by one. Nothing of the photographs is in the repository.
- `weapons/belt.gd`: the belt of a machine gun. `moves.flip`: a folding knife opens by its spring and is folded by hand.
- A long staff, a tiger fork and a police baton are made here from published sizes, by `limbs` in `tools/weapons/dress.py`. The old baton is gone: its maker's page says it came after one in a known game.
- `models.json` says for every model what its maker says of the origin: 27 of 43 clear, 16 silent, none doubtful. `tests/weapon_roster.py` fails when that is missing.
- `tools/weapons/range.gd`: a range to play on with every weapon that was built: guns, launchers, grenades and hand weapons. `tests/weapon_ranges.py` uses each of them on it, and once goes through them all by key and mouse.
- Five models: a 9 mm service pistol, which the roster lacked, and better ones for the sawn-off shotgun, the .50, the hunting rifle and the police submachine gun. Chosen from the metadata of all 798,759 models
  of the collection. For these five `models.json` quotes what the makers say of the origin. That is still to be done for the others.
- 19 more sounds in `assets/sounds/guns`, all CC0: heavy rifles and .45 pistols in an open field, the crack of real bullets, hits, breath and handling. Several are stand-ins, and its README says which.
- Two new fields in the sheets: `hold.feel`, how much more a kick shows than momentum gives, and `scope`.
- `tools/weapons/build.py` builds the sniper rifle with all others, as `bolt_300wm`.
- Beside it, `tests/starter.py` no longer fails on a busy machine: it asked for a step to take 0 s.
- Existing places see no change until they use these.

## Stones where they lie · 24 December 2026

Boulders measured one by one from a public laser survey, and scans to stand in their places.

- `tools/measuring/lidar.py` reads the points of a few hundred metres out of a survey of 200 billion in seconds. `stones.py` finds each stone in them: place, length, breadth, height, direction.
- `tools/scan_model.py` packs scanned models into one light file with two pictures each. Any Poly Haven model with one plain mesh will do, not only stones. It refuses what it cannot read.
- `assets/stones/boulders`: five scanned boulders, CC0, 5 MB.
- `stones/stones.gd` lays them: the nearest scan takes the measured size, sinks, leans and points like the real one, has the place's tone and is dark up to the tide.
- Tried on 727 stones that the survey shows in Malibu, a bank of boulders beside the pier and single ones on its sand and in its shallows, with nine more read off a photograph, and in tests on a flat and on a slope of invented ground.
- 655 stones cost about 1 ms (0.7 to 1.2) on an M2 Mac mini. The first version cost five times that and looked the same, see [LESSONS.md](LESSONS.md).
- `tools/play/compare_views.py` says which fixed views a change has moved and shows them side by side. `check.py --together 4` runs a place's tests in four parts at once.
- Existing places see no change.

## Real heights of land and seabed · 24 December 2026

- `tools/measuring/ground.py` reads land and seabed out of a published height model, over the network and only the part needed, onto a place's own grid. With the height of still
  water it also gives the distance to the water's edge. It refuses a grid that reaches out of the model or over a hole in it.
- An independent review found that its first version overlooked a mask in a file beside the model, took feet and scaled numbers for metres, and shifted the edge of coarse grids. A second
  look found that the reading library's own means round whole numbers and hide missing ones, so the tool takes them itself. Each has a test now, and CI installs rasterio to run them.
- Used for 6.5 km of Malibu: its road stood 2.3 m above the sea and belongs at 4.3 to 7.8. Tested on an invented coast in another projection.
- Existing places see no change.

## Car parks · 24 December 2026

A car park, forecourt or yard as it really is: its slopes under the parked cars that hide them, kerbs with dropped stretches, stalls that lean, arrows and wheelchair signs, and the stains in its tar.

- `tools/streets/lot.py` makes one from a laser survey and a plan drawn over aerial photographs. Photographs of several years give the stains: what stood there in one year only drops out.
- `streets/lot.gd` draws it and knows its height, where one walks and drives, how a car stands on a slope and which stalls are taken. `streets/lot_cars.gd` stands the cars there: whole ones near the
  eye, light copies beyond, solid for whoever comes near.
- `props/street_lamp.gd`: a pole, an arm and a head from height and reach, and where its light comes out.
- `vehicles/distant.gd` with `tools/vehicles/far.py`, and a light copy of every car on the shelf, brought forward from draft #26, which has since given `distant.gd` second colours.
- Used for the 86 stalls beside Malibu's pier, and tested on an invented yard on a slope beside a bend.
- Existing places see no change.
- An independent review found that a walker could edge into a parked car along its side, and stand on nothing a hair beyond the ground's edge, that a line with points far apart or with a corner misplaced or lost the survey, and
  that a bend tighter than the car park gave ground that folds over. Each has a test now. `lot.read` gives the ground without a picture, for a game that runs without one, and `lot.open` may be called again.

## A new town opens finished · 24 December 2026

What stays in Malibu does not help the next place, so the general part came here. `starter/new.py` and a map now give aged ground, weathered fronts with open shops, cloud, trees, lamps, wires, litter, people and traffic, out of a
**finish pack**: `addons/anka_world/finish`, `tools/finish`, `assets/finish`. Three packs: tropical city, dry coast, temperate brick. Every value in them is a stand-in and says so. A place lays its measurements over them.

- `paving/`: cracks by a second scan, a wide scan, trenches and patches, dirt, puddles. `fronts/`: streaks, dirty feet, joints, mended render, bills, shutters by the hour, writing, mirrored street. `planting/`: light through leaves.
  `environment/still.gd`, `roadside/spread.gd`, `streets/life.gd`, `assets/people/walkers`. One rule for wall ageing and one for worn paint.
- `tools/play/bar.py` says what is measurably bare against the best earlier place, and what it cannot say.
- **Older places look as before**: each of these is off until asked for. Two things to ask for soon: `"true_colour": true` in the styles of fronts, since pale plaster was drawn about 1.4 times too bright, and `grove.light()`.
- `engine.py add` takes several folders at once.
## Things that break · 24 December 2026

Panes, crates, brick walls, slabs and plaster boards that come apart where they are hit: `addons/anka_world/breaking`.

- A part is cut where it was hit, into pieces that fill it exactly. Pieces hold on to their neighbours, and what hangs on nothing falls in one lump and may break again where it lands. A wall that has lost its foot comes down.
- Cracks in glass are counted on two photographs. Toughness, splinters and stones are estimates by eye, and say so.
- On the weapon range: two windows, a brick wall, a slab, a plaster board and nine crates. Of 30 guns and launchers 29 break glass and plaster or, launchers, the wall and a crate. A stun gun breaks nothing. Pistols leave the slab whole. Blades break glass and plaster, only the hardest blows a crate.
- It needs Jolt, so `project.godot` of this repository now asks for it. All tests give the same result with it. An existing place sees no change until it uses `breaking`.
- An independent review found fifteen faults the tests had not seen, among them: parts longer than 0.2 m were not joined, whole crates were cleared away as rubble, a lump freed by the game crashed the engine, bullets flew through
  the joints of a wall, and a shotgun emptied a whole window. All are fixed and each has a test, but for the wear of a slab, which is under "Cannot". A second look at the fixes found six more, also fixed.
- Not judged by a person: how it looks and sounds in motion, and what it costs on the target machine. A large brick wall drops a frame or two when hit.
## Play in a browser · 24 December 2026

- `tools/play/stream`: a place runs on one computer and is played in a browser on another, with picture, sound, keys, mouse and fingers. For a private network. Needs Node and ffmpeg, no package.
- First used for the native Malibu. Tested with the starter, a place of ten lines and an encoder that stalls.
- The starter no longer stands still when no window draws it. Existing places keep their `main.gd`: take `if not RenderingServer.render_loop_enabled: return` out of it to play them this way.
- An independent review found the starter frozen, two games on one save after a quick return, saves lost behind a stalled encoder or a stopped server, keys let go by somebody who only watched,
  a hidden page that took over, a mouse button that stayed down, sound at the wrong pitch for 48 kHz places, and a blank page in old browsers. The server and the host have a test for each of theirs. The page was tried by hand.

## Real sand and beach plants · 24 December 2026

- `assets/sand/beach`: footprints with ruts, and wind ripples, from two scans, CC0, 1.4 MB. `shore/sand_relief.gd` takes them with `scanned()` and lays them along any shore, round its bends and
  without a repeat at even steps.
- `tools/measuring/relief.py` finds the depth of a scanned surface in metres from its normals. `tools/polyhaven.py get --heights` brings what it reads.
- `assets/plants/beach`: beach bur and sea rocket, from four photographs under CC BY 4.0, whose credits a game must show. `vegetation/shelf.gd` opens such a folder.
- `tools/sprigs.py` cuts leaves and flowers out of photographs on bare ground and takes the light of the day out of their colour.
- `vegetation/plant.gdshader`: `drape`, for plants that creep over the ground. 0 by default.
- Used on the beaches and dunes of Malibu.
- Existing places see no change: without measured relief the sand is drawn as before, and so are plants without `drape`.
- An independent review found ruts that jumped by up to half a metre between stretches on a bend, a flat scan that came out as a black picture, a loop without end for tiny pictures, and a shore that
  stayed on a material when drawn sand took it over. Each has a test now.
- `interface/legend.gd` is hidden from the start, until it has something to show. A place that put its credits beside an empty key sheet drew them as a line down the middle of the screen.

## Grain, goods and people who sit · 24 December 2026

- **Ground.** `paving/` mixed a scan's light along a straight line between two colours, which left a third of its grain. With `grain` in a row all of it shows, and the mean colour stays. Pavers may have `pressed` squares, `paving/seams.gd` lays long cracks,
  open or sealed, and a square is dug round every cover.
- **Shops.** `assets/goods/shops`: shelves, shop fronts and trays of nine trades, drawn by `recipes/goods` out of scans of Poly Haven. `fronts/boards.gd` draws signs and menus in eight open fonts, and says how much of each shines at night.
- **Pavements.** `roadside/trade.gd` makes what people sit on, eat at and sell from, and what hangs on walls. `roadside/gather.gd` melts small things near the eye into two draws a square. Seven walkers can sit low, eat, talk and serve: `keys` in `tools/people/crowd.py`.
- **People for the weather.** `assets/people/walkers_summer` and `walkers_west`, eight each, with hats of palm leaves for the first. `tools/people/crowd.py` can put one person's head on another's body.
- **Shops at night** have lamps by trade, dim corners, and throw their light on the pavement (`fronts/spill.gdshader`). **Corner houses** have windows and shops round the corner. No attic hangs over a street (`inside`). **Cars** may keep to the road (`park`, `lay_by`).
- **Fewer draws.** From 1,294 to about 500 in the view from the wheel in Saigon: `fronts.together`, `fronts.shade`, kinds of one shape share a mesh. Off for older places. `finish.middle` is a way between full and cheap.
- **A place's own.** Ground by polygon, trees by street, hedges and flowers along a kerb, plants of its own, what people add by style of house, hours for lights on towers: words for `finish.over`, in `finish/README.md`.
- **Closing a game no longer hangs.** Godot 4.7.2 waits for ever if work of low priority still queues when it stops, and the renderer compiles pipelines that way. `threads.gd` waits for the queue first. `streets/town.gd` and the starter call it. A game without
  a town should too.
- **Older places look as before.** A row without `grain`, a front without `goods()` and a kind without `washing` draw what they drew. `tools/play/cost.gd` counts draws and triangles by part.
## People who are hit · 24 December 2026

`addons/anka_world/reacting`: people rock, step to catch themselves, fall with their arms out, lie, get up, hold where it hurts, limp and die.

- Stands on [godot-active-ragdoll](https://github.com/DanilKhmyrov/godot-active-ragdoll) (MIT), brought in at a pinned commit by a script that holds our 17 changes. Three open projects were compared, two of them with the same blows on the same person.
- Getting up, limping and holding the belly are recorded people from the CMU database. The get-up that starts most like somebody lies is taken. Falling is physics.
- `assets/walkers/rocketbox`: a man and a woman with skeletons and 12 clips, 3 MB, made by `tools/reacting`.
- On the weapon range five people stand and walk. Tried with all 30 guns and launchers. How much somebody bears is made up there and belongs to each game.
- Existing places see no change. Needs Jolt.
- Not judged by a person: how it looks in motion, and what it costs on the target machine. Reaction times come from studies as a search quoted them, the papers were not open to us.
- An independent review found fourteen faults the tests had not seen, among them: whoever had got up once could hardly be knocked over again, people were drawn for one frame metres away as they got up, they got up
  through walls and at the height they had fallen from, and one swing of a sword struck them up to five times. All are fixed and tested, but for the feet that slide a little, which is under "Cannot". A second look found seven more, among them people put under the ground beside a bench. Also fixed: they now look for a place with room.
## Ground out of several models · 24 December 2026

- `tools/measuring/ground.py` takes a list of height models, the best first. Each fills what those before it leave open and is bent to meet them, so a survey of a coast can go on into the hills behind it.
  More than 5 m apart at the seam is refused, since the heights then count from another sea.
- First used for Bixby Creek in Big Sur: a coastal model at 1 m and the national one at 10 m, which lie 2.9 m apart at the seam at most and 0.2 m in the middle.
- Existing places see no change: one model works as before.

## Open country · 24 December 2026

- `tools/measuring/aerial.py`: the aerial photograph of a place on its own grid.
- `tools/streets/straighten.py`: the map's roads laid where the photograph and the survey show them.
- `tools/streets/grade.py`, `"country": true` in a town's rules: the whole surveyed ground, with roads cut into it and carried by it, instead of a plain around a town.
- `tools/streets/bridge.py` with `streets/bridge.gd`: an arch bridge from a page of measures.
- `tools/landscape/colour.py` with `landscape/`: that ground drawn in the colours of the photograph, walked and driven on.
- `water/sea.gd`: the open sea over a surveyed bed.
- First used for Bixby Creek. Work in progress: tests and guides follow.

## Plants and distance for open country · 24 December 2026

- `tools/landscape/growth.py` finds trees and scrub in a laser survey, `planting/growth.gd` reads them, and `planting/thicket.gd` grows plants by the hundred thousand round the eye on other threads.
- `tools/landscape/far.py`: hills as far as one sees, from coarse heights and a satellite's picture that takes its colours from the nearer photograph.
- `lighting/air.gdshaderinc`: the air between the eye and what lies far off, for any shader. The ground, the sea and far plants use it.
- `planting/` and `tools/planting/` come from draft #26 and now take a tone for each plant. Kinds grow beside each other, in half the time.
- `tools/measuring/ground.py` reads sheets that need a token, sheets that cover a part, and has a height for where nobody measured. `aerial.py` fetches its pieces beside each other.
- `tools/streets/fetch.py` no longer asks for the names of the people who drew the map.
- Godot reads a uniform in place of a local or parameter of the same name. `tests/shader_names.py` finds such names. Six shaders had them, five without harm. In `shore/` the seed of a hash was the wrong one.
- `starter/`: a new place begins at the door of its car, `credits` and `sights` in `data/place.json` are shown and driven to, and its test no longer asks for a car with a maker to thank.
- `tests/run.sh country`: two invented coasts from map, photograph and survey to a walk over the bridge. It found that Godot without a screen loses count of meshes made by several threads, which `land.gd` now avoids.
- First used for Bixby Creek, which existing places do not notice.

## Open country, after its review · 24 December 2026

An independent review by another model found 15 faults, and all of them were real. Each has a test now.

- **Under and over a bridge.** Whoever got out of a car on a bridge landed in the creek 72 m below. Getting out, getting in, railings and other cars now ask how high somebody stands. `Footing.below(p)` tells, and walls may say where their foot is.
- **Files.** Building a town removed any `land.bin`, and building a bridge any `piece_*`, whoever had put them there. Both now take away only what an earlier build says is its own, once the new one is whole.
- **Threads.** Land or plants that were freed while still growing stopped with an error. Threads now get `landscape/heights.gd` and copies, and nothing of a node.
- **Opening again.** `Thicket.open()` and `Grove.open()` begin anew. A thicket used to keep its old plants.
- **Joins.** Road and landscape were up to 0.6 m apart at the ends of a bridge. They now share every height.
- **Tools.** A roundabout keeps its shape in `straighten.py`, and what meets a road that is to stay comes to it. Photographs in degrees are read. Heights with holes are refused, and `else` no longer lets models pass that do not fit:
  `"fit": false` is for what is no ground. A road clears the same ground whichever way it is drawn. `from` holds for tall trees too.
- **Towns in general** look as before the open country came: dirt roads only with `"dirt_roads": true`, `heights.json` before `heights.npz`, and no need for scipy.
- `tests/shader_names.py` reads every name of a declaration.
- A second look at these repairs found nine more faults, now mended: a car door beside the railing that opened onto the drop, a file taken for part of an old bridge, a roundabout that a road runs into along its side,
  roads to be left alone that were still moved by those they join, a street overhead taken for a way out, a thicket that remembered what it grew before, ground lent by somebody with a `heights` of another kind,
  empty sheets among height models, and wheels measured at the width of the body. New files now go over old ones before anything is removed.

## Classical fronts, forecourts and islands · 24 December 2026

From photographs of Vinhomes Ocean Park, off for whoever does not ask.

- `fronts/`: `courses` (grooves across a wall), `flutes` (up a pilaster), `panel` and `panel_over` (lattice under and over a window) are drawn by the shader, near and far, and cost no mesh. `cheeks: 0` for a recess behind
  pillars that runs on. `pleat` now has three leaves in two tones, as the folded wall it was made from. `flood_tone`: a floodlight with a colour of its own.
- `finish/`: `night.lamp`, how bright lit rooms are. Behind tinted glass they were lost.
- `paving/`: `over`, a forecourt laid in one piece from the wall to the kerb, and `kerbside`, stones of another size beside the road.
- `tools/streets`: an outline with `area:highway` is asphalt, such as a bay. A strip with road all round, up to `island` metres wide, lies behind a kerb. Before it lay flush and read as a broad white line.
## Beside the road · 24 December 2026

From the turn-outs of Bixby Creek, read off a public photograph.

- `tools/measuring/along.py` pulls a road straight out of an aerial photograph, with a ruler along it, and turns marks on that picture into places. `lot_cars.gd` sets cars down there with `beside()`, solid for walkers and drivers.
  The starter reads them from `game/data/parked.json`.
- `tools/streets/straighten.py` follows the yellow line of a road (`paint`). Found by its edges alone, Highway 1 lay 2 m beside itself. It also takes `changes`, corrections of your own that go with its result.
- **The lines of a road go on past a track, drive or path that joins it.** Only the edge line opens at the mouth. Before, all paint ended before every junction. Lights, and junctions of two painted roads, stay as they were.
- **Every place of a lane has its own pace**, `net.pace(lane, s)`. The tightest bend used to slow down a lane of a kilometre, and specks of a centimetre, left by slopes and rounding, counted as bends: traffic crossed Bixby Creek
  Bridge at 25 km/h and now does so at 55. Places that take this version see faster traffic between bends. In open country nobody slows down any more where only a lesser road joins.
- `tools/landscape/growth.py`: `bare` names places where no plant stands, though a laser took a pole for a tree.
- **Traffic knows of parked cars**: `ride.setup(town, {"parked": cars.bodies(), ...})`, or `traffic.stand()`. A car that reaches into a lane leaves it narrower, and whoever does not fit past it takes another way, as beside
  a wall (`net.narrow`). `Fleet.thanks(folders)` gives the credits of any cars,
  so that a place with parked cars alone names their makers too.
- `tests/run.sh` ends a Godot that hangs after four minutes and says which test it was (`tests/limited.py`). Once in a while one did on Linux, and the build ran out of time without a word.
- `tests/along.py`, invented roads; bends and a car in the lane in `tests/anka_streets.gd`; parked cars in `tests/anka_lot.gd`.
- An independent review found twelve faults, each with a test now that fails without its repair: a corner near the end of a lane was not seen and taken at full speed, and so was a crossing of two big roads. A second lot of
  parked cars took away the first one's blocks, and freed cars left theirs behind. Traffic drove through a car parked in the lane. What a photograph showed at its edge moved the road beyond it. A lane that ran along beside
  the big road wiped out its edge line. The ruler took the longest street of a name even off the map, and wrote places that are no numbers where a line doubles back. A limit of 5 km/h became 7. `bare` could still have a
  tree in it, and the starter named no makers without a car of one's own.
- A second look at these repairs found that vehicles which stopped for a parked car could shut a whole junction, turn up inside it at the start, or steer through it. Now nobody goes where there is no room, and all that is gone.
  It also found two one-way roads that cross at a narrow angle at full speed, a corner in a lane of two metres, and an edge line wiped out for twenty metres past a lane.

## Classical fronts, evening windows, light shadows · 24 December 2026

- **Shadows of vehicles by plain hulls.** Three hundred light copies of 2,500 to 15,000 triangles, all of them in all four shadow maps, were most of the shadows in a street. Past 45 m (`fleet.plain_shade`) a vehicle now throws that of a hull of 140 triangles at most, cut from its
  copy, out to 400 m (`far_shade`). With every vehicle throwing, before and after, all shadows of three views of Ocean Park went from 8.0, 8.7 and 5.0 million triangles to 1.5, 4.2 and 0.6. Whole vehicles near by borrow the shadow of their light copy, and so do people,
  which saves little: 0.06 million at most in those views.
  A version of the same day (a166fc2) reached almost these numbers by leaving out every shadow past 90 m, and called that a saving. Houses past 40 m, and everything over 24 m, throw that of a plain box as high as it was built (`fronts.boxes`): 1.6 in place of 4.2 million between the towers of Sapphire, and from the air over them 0.04 % of the picture differs where leaving their shadows out would change 4 %. Older records need baking again for it, or take the walls of the town, small things by the pavement only to 40 m. Trees change from leaves to panes at 80 m.
- **Classical fronts**: pilasters, ribs, courses, cornices with teeth, quoins, frames and crowns round openings, iron rails that belly out, awnings, sheets of steel over shops, mansards with dormers. `palazzo` in `dry_coast` and `mansion` in
  `temperate_brick` use them. A course less than nothing is counted down from the head of its cell.
- **Windows at night** (`fronts.rooms`, `night.homes`, `.tones`, `.floors` of a pack): warm and white lamps mixed, one lamp under the ceiling with its light falling off, dark storeys, panes that let light through instead of dyeing it, roofs and high storeys that street lamps do not reach.
  A window smaller than a pixel keeps its light, so a tower still shines a kilometre off. Before, lit windows were hardly brighter from there than the wall round them.
- **Rooms by day** are lit by the piece of sky that their window sees (`walls.daylight`), and there is something over the shelves of a shop.
- **Parked cars**: rows by kind of street and hour, before shops, and off a photograph have one owner, `streets/life.gd`, and the traffic hears of each (`traffic.stand(bodies, true)`). `dry_coast` has a strip to park on in its streets.
- **One air**: `anka_distance` and `anka_air` are one function. It holds under cloud and gives each of three colours its own share. Five kilometres off the old one was 20 of 255 short of blue in clear air.
- Two shops side by side sell different things, and none has the name of one in sight. The dry coast has date palms in place of fan palms. Fixed views step aside from posts, trunks and parked cars.
## People who stand about · 24 December 2026

- `people/standing.gd` draws somebody who looks round, talks, listens or takes a picture as a real person did when it was recorded. One mesh, one draw, no skeleton in the scene: the graphics card bends it by a small picture of
  turns. `people/visitors.gd` sets several down, solid for walkers. From three metres on: whoever is met face to face needs `person.gd`.
- `assets/people/lookout`: four women and four men of Microsoft Rocketbox in everyday clothes, three with a telephone. MIT, the notice must come with the game.
- `tools/people/stand.py` makes them from a rigged person and recorded motions. It keeps each body's own lengths, leads every motion back into one stance, and holds a thing in the hand.
- The starter puts people where `game/data/people.json` says. `tools/measuring/along.py` places them from marks on a photograph, as it does cars.
- Drivers seen from behind: hair is no longer black in places. `seated.gdshader` turned the back of a card round a second time, which Godot has done by then, and shade under the hair was as deep as in a cave.
- `tests/stand_person.py` with an invented person, `tests/anka_visitors.gd` with the eight, `tests/anka_visitors_views.gd` on a GPU.
- An independent review found six faults, now mended. Hands swung up to 22 cm aside between two recorded frames, because turn and way were each taken halfway: now the point is. Somebody with missing motions stood there as an unseen
  block, somebody freed by another script left theirs behind and stopped the others, and two tests passed without any visitor.

## What a coast sounds like · 24 December 2026

- `audio/coast_sound.gd`: the sea along its real shore. Loudness follows the height of the waves, by a line of ours through published spectra, each stretch counts for itself, a cliff's edge muffles what lies behind it and takes the hiss first,
  and breakers fall as often as waves of that length do.
- `tools/landscape/shore.py` finds the shore in the heights that are drawn, and how much of the swell reaches each piece of it. Ponds do not break, a lee is quieter.
- `audio/calls.gd`: birds that each live in one patch of ground, sit on a bush or a tree that is drawn there, sing a few songs and move on. The same patch always has the same bird. Still at night and in the rain.
- `assets/sounds/central_california`: nine birds, 31 clips from 15 recordings, CC0.
- `assets/sounds/everyday`: the wind comes from a canyon now and no longer from a living room's window, which whistled and chirped every five seconds. The other 39 sounds are the same bytes. Take the folder again.
- `planting/growth.gd` says where one can sit (`perches`) and how many leaves are near (`leafy`). The starter's `ears.gd` uses all of this where a place has a shore, plants or `"calls"`.
- `tests/anka_coast_sound.gd`, and the shore of two invented coasts, an island and a pond in `tests/country.py`.
- The hang on Linux that `tests/limited.py` guards against: 2 of 85 runs of `anka_country` stood still while Godot was quitting, after all checks had passed. Then 3,049 short runs, with and without work on other threads, found none.
  Then it failed a build, and Godot's source had the cause: `threads.gd`, below.
- `tools/play/check.py` ends a test that ran out of time with everything it had started. Where `GODOT` was a script around Godot, only the script ended and Godot ran on for ever.
- An independent review found eight faults, each with a test now where a test can tell. A hill between two looks at the ground was missed, and the sea 6 dB too loud behind it: the looks lie closer and climb to the highest part.
  Breakers took their loudness from a round along the shore that was not finished, some 17 dB off. A shore that is taken away, or left by a jump, was still heard. Many small pieces of shore went loud and quiet in turns.
  Ponds at the edge of a map became the sea, and straight shores came out a fifth too short. Birds sat in the ground or next door, and leaves rustled or not by which block of trees one stood in. Ending the tests left Godot
  running. And the words about the source said more than it does.
- `threads.gd`: `settle()` lets a game quit. Godot 4.7.2 never ends if work of low priority still waits for its turn at that moment, and a group that is done can leave some behind on a busy machine. It could also have caught somebody who
  plays. `landscape/land.gd` and `planting/thicket.gd` call it when they leave the tree. `tests/anka_quit.gd` hangs every time without it.
  Checked afterwards with six runs of `anka_country` side by side: 71 of 262 hung without it, none of 298 with it. It is [a known fault of Godot](https://github.com/godotengine/godot/issues/126038) without a repair so far.

## A road longer than one place · 24 December 2026

- `addons/anka_world/onward/`: `road.gd` plays a road of many stretches without a stop. The next is read on another thread while somebody drives, the last one let go, and at each end the whole world moves by whole metres so that numbers
  stay small. `stretch.gd` is one of them out of its folder, `grown.gd` tells the plants of all as one ground. Everything that keeps a place of its own has a `carry_over`.
- `tools/landscape/onward.py` cuts a road into stretches and writes all plans for each, with the newest public photographs and laser surveys that know the ground. `tools/streets/route.py` finds the line of the road by its numbers.
- `tools/streets/crossings.py`: plain bridges out of the National Bridge Inventory and a laser survey, each with its plan for `bridge.py`, which now makes decks on any number of beams, slabs, solid barriers and kerbs too.
- `decks` among the corrections of a map: a bridge that is shorter than its line there, with approaches that lie on the ground.
- **Made anew, not only updated:** `land.bin`, `far.bin` and the sections of a town are packed, a third to a fifth of their size (`tools/landscape/heights.py`). Build towns and hills again with this version, since it does not read the old ones.
- Hills give way to the finer ground that is there while it runs (`gives_way`), so `far.py` needs no `frame` along a road. A sea can keep to a part of the water. The sea's outer edge no longer shows as a dark line from high ground.
- Patterns of ground, sea, plants and rain hold still while the world moves, and stay fine far from the first zero.
- Traffic no longer slows down for a tight turn that is far ahead: whoever had a turn at 9 km/h at the end of a lane drove at 9 km/h from its beginning. Self-driving finds its way when the point it is sent to lies nearer to the other lane.
- `streets/network.gd` finds the nearest lanes by squares, and `narrow()` looks only at lanes that are near: 47 ms for the frame that goes over a line became 9.
- `streets/bridge.gd` can be opened on another thread. It no longer reads meshes back from the graphics card, which stood still for ever if the first thread waited. `threads.gd`: `finish()` waits for a task without that.
- `tools/landscape/growth.py` drops echoes that no tree could be: one of 82 m stood on a bare ridge.
- `tools/measuring/along.py`: `zero` pins the beginning of the ruler.
- `grade.py` refused heights whose box, given in degrees, ends a tenth of a millimetre beside the grid.
- `tests/road.py` and `tests/anka_onward.gd`: two invented roads in stretches, one along a coast, one inland on the other side of the earth, driven over the line.
- After a review by another model, fifteen repairs. A stretch that cannot be read ends the road before it instead of leaving a hole, and `start()` changes nothing if it fails. Whoever is faster than the reading waits, and
  does not fall. Cars in the middle of a turn go over a line on their lane and give back the junction they held. `route.py` joins pieces of one road number only where they meet, `crossings.py` takes books with empty fields
  and bridges of 6 m, `onward.py` refuses a road that leaves both boxes and asks for American photographs only in America.
- `light_rig.gd` holds what `bind()` gets loosely, so that a place that is let go takes its pictures along. `keep.gd` has `refuse(slot, why)`: a game whose place is not there today is not saved over.
- `ride.restore()` takes a rule for free room, and `road.clear()` is that rule on a road of many stretches. `road.whose(at)` tells whose ground a point lies on.

## Open country, made right and made faster · 24 December 2026

- `water/sea.gd`: beyond its survey the sea is deep after 100 m, whatever stood at the edge. A survey that ended in the middle of a rock had left a strip without water, five kilometres long. Land that goes on there is the hills' to draw.
  `tests/anka_sea_views.gd` looks at it from above, on a GPU.
- `tools/streets`: with `"country": true` only a pavement itself is raised, with a kerb all round. Before, whatever hung together with it was, as in a block of a town, and fifty metres of pavement at a view point put a kerb along miles of coast road.
  `tests/country.py` has such a pavement. Towns come out as before.
- `tools/streets/build.py` makes a stretch of road in 84 seconds where it took more than five minutes, byte for byte the same. For each tile it had grown the whole network by three centimetres to look for kerbs.
- `tools/landscape/onward.py`: `more` gives a stretch ground on one side for a landmark that stands off the road. Point Sur, a rock with a light station 1.5 km from Highway 1, had been left to the coarse hills.
- `tools/streets/fetch.py` counts square kilometres, 40 at most, where square degrees allowed 44 at the equator and 27 in London.
- A car that was left where nobody knows the ground now, two stretches back, stands as high as it stood, in a saved game too. It had sunk by 49 m. `footing.knows(x, z)` tells whether the ground is known.
- After a review by another model, five repairs to the above: a pavement of its measured width has its wall also where the town ends, two stretches that would draw one ground are refused, a slip in the names of `more` is told,
  a provider of ground without `inside()` still works, and a car out of an older saved game stands on its street as soon as that stretch is there (`footing.elsewhere`).

## A frame of the processor · 24 December 2026

- Whenever somebody parked in a lane, `streets/traffic.gd` looked through the whole town again for each sort of vehicle: in Ocean Park, with 8,290 lanes, half a second of a busy four-core machine for each of twelve sorts, spread over the
  next frames as so many stops. Now only the lane that is shut and those that lead nowhere else change, and the first search follows the lanes backwards instead of going round and round.
- A vehicle's place is worked out once a frame, not four times, and not at all while it stands. Its way ahead is laid once for all people whom it might meet there. Traffic and driver of Ocean Park's avenue: 17.2 ms of the main thread before, 4.0 after; by the beach 23.9 and 4.7.
- `tests/anka_streets.gd` compares the quick search with the long way, and counts searches and places instead of seconds.
- `streets/fleet.gd` draws whoever stands from what already lies on the card, and looks at each again only when the eye has gone far enough to change something about it. In Ocean Park 142 to 282 of some 350 stood and were worked out
  and written in each frame: 12.5 ms by the beach before, 4.2 after. They are in the same draws as those that drive. `distant.gd` has `hold`, `done` and `let` for that. A row in `standing` that has moved must be a new one.
- `streets/strollers.gd` works out the paces of whoever is more than 10 m off up to eight times a second and lets them glide on in between, on the spot where they were thought to be. `at` and `phase` are for drawing, `body` lies up to an eighth of a second behind.
  `footing.taken(at, room)` finds what stands in the way by squares: give that to `blocked`, and do not go through all `blocks`. Strollers took 2.9 to 5.5 ms and take half.
- Traffic past 60 m from the eye is moved on in every third step and glides between. Vehicles past 120 m go to the card without their numbers and lean being thought about. A town's sections, cars that pass by ear and traffic that leaves are
  looked for less often. Ocean Park's main thread, fleet and crowd included, over four of its views: 31 to 56 ms a frame before, 12.7 to 14.2 after, on the same busy machine. While the car drives itself down the avenue 13.5.
- Whatever came in one frame, found on a drive of two minutes, worst first by the time of the processor. A bus that asked for its way: 82 ms, now about 2 to 6 (`network.route` searches towards the goal and does not look for the least of all in each step).
  Cars at the kerb of a new lane: 14 to 28, now six places a frame. A path through a park, looked through for somebody to walk on it: 20, now twelve places a frame. Plants round the eye, sorted on the main thread every 3 m: 5 to 8, now on another one.
  Who sits at the wheel is read while the town is made ready.
- `thicket.gd` and `grove.gd` sort their plants on another thread in one way. `tests/anka_scripts.gd` loads every script in two seconds: one that builds on another that has changed is found before the hillsides are bare.
- The body of the first car of a kind is put together on the thread that reads it: 3 to 18 ms that one frame had to wait for.
- The shadow of a light copy is one skin (`distant.gd` `sealed`). Copies with several corners in one place let specks of sun through where it is drawn in.
- Nobody turns up on a footway within 30 m of somebody with the same face, whether that one walks, rides or sits (`strollers.gd`: `apart`, `others`). The same woman had come three times within 20 m.
- `tools/play/packed.py` knows a picture that lies there under two names.
- The starter's `project.godot` has room for two reflection probes. The usual 64 take 509 MB on the card as soon as there is one, and the player's car has one. Two take 22.
## Rooms from numbers · 24 December 2026

- `tools/interior`: 88 archetypes of walls, openings, joinery, kitchens, bathrooms, furniture, lamps and small things, drawn from a description in JSON. Out come a GLB and the data that `handling` and `walking` take: doors, sliding panels,
  curtains, seats, taps, things to pick up, blocks, floors and the walking grid. On request the light is baked with `tools/roomlight` and the finishes get pictures. Nothing here could furnish a room before.
- A description is checked first, and a slip is told in words with the way out. `CATALOG.md` is written from the code, and a test keeps it current.
- `addons/anka_world/interior/furnished.gd` opens such a place in a game, `baked.gdshader` shows its light with the picture of each finish.
- Two examples unlike each other: a flat, and a ship's cabin, 2.15 m high, lying the other way. `tests/interior.py` draws all 161 styles, checks 49 hollow bodies and 256 sides, turns both places by 90 degrees and compares.
  `tests/anka_interior.gd` opens the doors, sits down, lifts a cup, draws the curtains and walks to every room. `tests/anka_interior_views.gd` takes pictures on a GPU.
- Moved from Mirasa. Three homes drawn by both kits came out equal in every corner, colour and collider. One fault mended: the leaves of `branch_tree` were lit from behind.
- Stays in Mirasa: reading colours from photographs, evidence and privacy rules, reflections, texture packs for each device, and setting aside faces that nobody sees. The last would move with the second place whose light page is too full.
## Smooth ceilings, coloured coves and L-shaped rooms · 24 December 2026

From Mirasa's homes, where a flat with hidden light showed what baked rooms lacked.

- `tools/roomlight`: `lightmap(..., knee=KNEE)` bends the glare beside a lamp under a limit and mixes two codes where a page lies between them. One scale serves a whole page, and a few texels beside a lit strip had left a ceiling six of 255 codes.
- A strip can have a `hue`. The colour is part of the solution, so it bounces on and both sides of a seam agree. Mirasa had put it on afterwards, on the first surface alone, and had to join every seam again.
- `check()` reads the finished pages and names steps across seams, codes that are too coarse, and dark edges that nothing explains. **Without `knee` and `hue` every byte is as before**, in two drafts and a full bake of test rooms.
- `addons/anka_world/roomlight/boxes.gdshaderinc` and `boxes.neighbours()`: up to four reflection boxes of one room mix over 0.6 m. `tests/anka_roomlight_boxes.gd` draws it in both renderers, on a screen, so the suite only compiles it.
- `tools/measuring/look.py` measures exposure and white balance from pairs of photograph and picture. It lies with the tools that read photographs, not in the lab, whose scripts run inside Godot.
- Stays in Mirasa: baking the pictures of the reflections, since it reads that project's materials, and the gates on exported files. A second place with baked reflections would move the first.

## Curtains tied back, and sheers that daylight comes through · 24 December 2026

- `handling`: a curtain may be `tied`, let `daylight` through its sheer, leave its `drapes` hanging while the sheer draws, and leave the middle `parted`. `Handling.rail()` says where the ends of a rail are that is longer than its window.
  A curtain without these fields on the same mesh draws as before, pixel for pixel in six views.
- `drape.gdshader` and the new `sheer.gdshader` share one shape in `cloth.gdshaderinc`. Whoever copies single files needs that one too.
- Mended: `curtain_mesh()` was too narrow near the floor for a sheer, which stopped 15% short there when it was drawn and left a gap in the middle. The grid is now as wide as the cloth. On drapes under 0.1% of a picture changes.
- With `daylight` a drape is drawn before its sheer. Looked at from outside, a drape had covered the sheer that hangs in front of it. Old entries still do that.
- `tests/anka_curtains_views.gd` measures the drawn edges against `outline()`, and draws everything from both sides for looking at.
## Large data outside Git · 24 December 2026

- `tools/play/store.py`: a stretch of road is some 40 MB, a hundred of them too much for Git. `put` packs what a place names into a store, a folder that a cloud drive or a disk shows, and writes size and hash into a list that belongs in Git.
  `get` brings back the same bytes, from a folder or an https address. It opens nothing whose hash is wrong, looks at all of a pack before it writes any of it, goes through no links, and never over files that were changed here unless told to, nor
  over one that somebody saves in that moment. Packs are never replaced, so an older state of the place finds its own.
- `tests/store.py`: there and back, damaged, swapped and hostile packs, links that lead out, and changed files that stay.
- A second look by the same model found narrower gaps, mended too: a folder that turns into a link while a pack is laid out, a file that somebody saves in the moment in which the disk fills up, a folder that stays out with all that is in it,
  a list with wrong counts beside right files, and files that change while a slow drive takes the pack.

## Scrub at a fair price · 24 December 2026

- `planting/leaf.gdshader`, `far.gdshader`: leaves are drawn with the solid things and no longer with the transparent ones. A frame in open scrub took 16.9 ms on an M2 and takes 13.7, one among cypresses 11.3 instead of 13.1. The edges
  are left to SMAA, which a game has to switch on. 18 views before and after look alike, and in motion the leaves flicker no more.
- `planting/thicket.gd`: `shade` tells how far plants throw shade. `onward/road.gd` sets 50 m for scrub. Trees throw it as far as before.

## Ground below trees · 24 December 2026

- `tools/landscape/growth.py` writes `floor.webp` beside what grows: where crowns and their shadows hide the ground in a photograph, and the colour of the open ground around. `landscape/ground.gd` has `below()` for it, and `onward/stretch.gd`
  takes it when it is there. A wood had its shadows twice, from the photograph and from the sun of the game, and counted as scrub besides: at three in the afternoon one stood on black. Half a megabyte for a stretch of 4 km.
  What the ground is like below real trees nobody has seen from the air, so leaf litter is not in it.
- It holds as far as the game draws the sun's shade, `shade` in the look of a road, 100 m. Beyond that the photograph stays as it was.
- `tools/polyhaven.py` `told()`: how Godot is to keep a picture, now also beside the photographs that `colour.py`, `growth.py` and `far.py` write. Without that word they lay in the graphics card uncompressed and without smaller copies.
  `ground.gd` `picture()` reads such a picture from its file as long as Godot has not imported it, as in a fresh copy out of Git.
- `growth.py` read the photograph a metre southeast of what the laser had surveyed, half a cell. Trees stand where they stood, their tone and the edge of the green move by that metre.
- A review by another model found ten faults in this and the two entries above, half of them in the store. All are mended.
- `planting/thicket.gd`, `growth.gd`, `onward/grown.gd`: everything that several threads reckon with has a type. Without one Godot could crash in the first seconds: `threads.gd` says why.

## The view out of a window · 24 December 2026

- `tools/outlook/`: what one sees from a flat, an office or a hotel room that is high up, drawn from a page of numbers into one atlas and 10,000 to 45,000 triangles: neighbours with their storeys and roofs, trees, courts, roads with cars, and
  fields or roofs to the horizon. It comes from Mirasa's homes (revision `ed8efe0`), without everything about photographed views and reviews. The move alone changed no byte of three of its views.
- `addons/anka_world/outlook/` shows it. What is far is drawn near and moves with the eye by the right amount, so a camera needs to see 500 m only. The hour comes from four settings, from numbers of your own or from the light rig.
- What differs from country to country, such as the side people drive on, car paints, house widths, shops and roof colours, is under `local`. Its defaults are invented, and the tool names those that a place left as they were.
- `tools/outlook/nearby.py` finds how far neighbours stand from the storeys that a photograph shows, through cameras that `tools/solids/measured.py` solved.
- Mended on the way, seen from two invented places: a ring of haze where the near ground ended, the skyline in front of the land for an eye 8 m aside, cars sunk into long roads by up to their roofs, seams and two greens in the grass, four lanes on a
  street of two, crowns without trunks from a low floor, a band of nothing between houses and skyline from 150 m up, sides of cars missing for an eye aside, and houses without a light at night.
- The ground is painted in order and leaves no depth. Before, its patches lay on each other in steps of 0.12 m, and the last of 25 stood 3 m above the street.
- `tests/outlook.py` casts rays at patches and cars from three eyes and spoils 1,000 plans. `tests/anka_outlook_views.gd` counts holes and flicker from 18 eyes on a real renderer. Both renderers were looked at by software rendering only, by day, evening and night.
## People at the beach · 24 December 2026

- `tools/measuring/scattered.py` finds what lies and stands about on plain ground in an aerial photograph: parasols by their round shadow, towels, boards, people by theirs, with place, size, turn and colour.
  `tools/people/gathering.py` makes a day of it, by shares and a seed for what a photograph cannot show. `tests/scattered.py` does both on two invented grounds in different light.
- `people/gathering.gd`: people and their things who come and go with the hours and the rain, never before one's eyes. `props/beach.gd`: parasols, towels, folding chairs, cool boxes, surfboards. `visitors.gd` can send its people away
  and have them back (`here`). `tests/anka_gathering.gd`. The starter reads `data/gathering.json`.
- `assets/people/chairs`: six people who sit, with recorded motions. `stand.py` sets them on a seat of the height asked for. Two more, in light clothes, in `assets/people/lookout`.
- A review by another model found eleven faults here, all mended. What belongs together may share a `party` and then comes and goes as one, also where a square ends. `kept_free` is where the player sits, `taken()` whether
  somebody does. A visitor whom somebody frees leaves no block behind. A towel stays off the edge of the ground. `gathering.py` reads the line with its beginning and direction, as the finder does, or a file of nothing but points.
- `props/shapes.gd`: the normals of `tube()` pointed inwards, so poles, lamp posts and masts were lit from the wrong side.

## Light copies that are not crumpled · 24 December 2026

- `python3 -m tools.vehicles.far` makes the light copies of all vehicles, with nothing to set for any of them: `mid.glb.bin` for 10 to 40 m and `far.glb.bin` beyond. It casts the whole vehicle in one closed skin, lays that on what is seen of the body,
  thins it by place and direction together (`tools/vehicles/thin.c`, compiled when first used) and fits directions and shade to the full body. Before, each part was thinned by itself: panels parted, layers under the paint came through,
  and the dark of a shut line was smeared over whole doors. A tenth of the paint was too dark by 0.1 to 0.5 of the full light, and now by 0.06 at most.
- A car has 12,000 and 2,500 triangles, a scooter 6,000 and 1,500, a bus 14,000 and 3,500. A copy that would tear keeps up to three times as many: the Defender with its cage has the most. Shut lines are closed from 10 m on, and beyond 40 m thin tubes are gone, such as a roof cage.
- A folder that builds on another car brings whole light copies of its own. `far_extra.glb.bin` is gone. Whoever made such a folder: run the command on it.
- The options of `far.py` are gone, and so are its functions `slim`, `sloppy`, `large`, `core` and `seen_outside`. Old command lines still work and say what is not needed any more.
- `tests/assets.gd` compares each copy with its body: which way paint and glass look, how dark they are, and how much of them lies off the body. `CALM=1` prints the numbers.

## Cars and motorcycles of other makes · 24 December 2026

- `assets/cars`: `toyota_vios`, `mazda_cx5`, `hyundai_grand_i10` and `kia_morning`; `assets/bikes`: `honda_wave_alpha` and `honda_vision`, for the traffic of Vietnamese streets. Measured in photographs with the recipes beside them; no cabins. Colours are by eye.
- `tools/vehicles/pack.py` `held`: gently curved panels that were drawn evenly on purpose are not thinned, which broke the light on them into shards.
- `tools/vehicles/twowheel.py`: wire wheels (`laced`), a shield on the exhaust, ribbed footrests, turned hubs and brake discs.

## What lies where has a name · 24 December 2026

- `tools/finish` writes `lies.bin`, what lies on each square metre of a town, and `finish.tell_lies()` gives it to a shader of the place, with names for the numbers in `paving/lies.gdshaderinc`. The channels of the other maps are not to be borrowed: `paving/README.md`.

## One way to wait for a thread · 24 December 2026

- Since the first car of a kind is put together on another thread, a street could stand still for ever on a screen: `fleet.prepare()` simply waited, and that thread waited for the renderer, which answers from the first one only. It did so at the first try.
  Whoever waits now does it with `Threads.finish()` or `finish_group()`, which answer meanwhile, in all nine scripts that had a plain wait. `tests/anka_scripts.gd` refuses any other.
- `tools/finish/dress.py` gives the same bytes in every start of Python. Styles that people add things to were numbered in the order of a set.
## A highway with cars along its kerbs · 25 December 2026

- `tools/measuring/kerbside.py` reads the cars parked along a road off an aerial photograph: where, how long, of what colour. It finds the middle of the road from its painted edges and takes `drop`, `add` and `skip` for
  what a look at its sheets shows. `along.py` lends it `taken()`.
- `streets/lot_cars.gd`: `place` and `draw` apart, so that a road is solid before it is shown. Hundreds of cars cost what the near ones cost: `reach`, squares of the ground for `blocked`.
- `vehicles/distant.gd`: `put(..., PLAIN)` draws a car a hundred metres off with about a tenth of its triangles.
- Whole cars in a lot leave their shadow to the light copy (`Distant.SHADE`), and one of each model stays loaded (`Car.kept`): the next one came with a wait of up to 34 ms.
- Whoever is caught in the gap between two parked cars, as after an old save, walks out along them.
- Rows without a `stall` are parked as before, nothing is whole beyond `reach`, and a lot that is emptied lets go of its models. The finder says so when a car it is told to add lies outside the picture or when a road has no
  painted lines, keeps one that stands across the end of it, and does not take the kept strip of one photograph for another of the same name.
- `tests/kerbside.py`: two invented streets, a wide one with lines and a narrow one without, in different light and with people driving on different sides. `tests/anka_lot.gd`: three hundred cars along two kilometres.

## Two ways to draw many parked cars become one · 24 December 2026

- `streets/lot_cars.gd` keeps `place` and `draw`, `reach`, the squares of `blocked` and the way out of a gap. Its cars are drawn as everywhere else: whole, the middle copy, the light copy, and past 45 m with the shadow of a hull. Only those are written that come, go or change.
- `distant.gd` still takes FINE, PLAIN and SHADE as its fifth word, but makes no simpler mesh of its own any more: `simplified()` is gone. It took a tenth of copies that had up to 15,000 triangles. They have 2,500 now, and simplified again a windscreen
  melted into the bonnet. 341 cars of six models along a road, seen from the middle of it: 3.3 million triangles before with PLAIN, shadows included, 1.25 now without. Cars past `plain` have no numbers, and now they do throw a shadow.
- `Car.kept(folder)` holds one of a kind, also for a folder that builds on another car.

## Paint mirrors its street · 24 December 2026

- Every vehicle near the eye mirrors the houses, trees, kerb and lamps round it, by one reflection probe for all (`vehicles/surroundings.gd`, `share`, `offer`, `about`). Only the car that the player sits in did so before. All others mirrored the sky and looked like
  blue plastic in an overcast street, and like black holes at night. `finish.gd` keeps it as `mirror`, `life.gd` and `ride.gd` take it. A game that builds its street without these keeps what it had.
- New layers: `SMALL` for what is too fine for paint, in place of layer 1 (people, lawn, goods, litter, wires of the finish), `OTHERS` and `PAINT`. A camera with a `cull_mask` of its own has to name `SMALL` now, or it sees no people: `vehicles/README.md`.
- Whoever looks back over his tail on the car's screen sees the whole cars behind him. They were left out with his own.
- The starter's pictures wait until the probe has its six faces and their blurred copies: 14 frames more.
## Real houses out of a laser survey · 25 December 2026

- `tools/houses`: `massing.py` cuts outlines into boxes with the heights and roofs that a laser saw, finds houses that are on no map and the walls and hedges between them, and with `--sheets` shows what was seen beside
  what was made, the worst first. `tones.py` reads the colour of each roof off an aerial photograph. `dress.py` gives them fronts, and lists their doors for `architecture/entry_lights.gd`.
- `fronts/`, `tools/fronts`, `pictures.gd` and `lab/memory.gd` are here, from the draft with Hanoi's share. New in them: `body: "lean"`, a roof with one slope, and `slats`, the spacing of grooves in a shutter.
- `assets/walls/coast`: eight scanned walls and roofs, with their recipe.
- `tests/houses.py` and `tests/anka_houses.gd`: a level row on a beach and a village askew on a slope, both invented.
- After an independent review: walls begin at the lowest point of a sloping roof before them, so that no sky shows between; `foot` says how deep walls go where ground falls away; the two sides of a street are measured
  apart; houses keep `clear` with their whole outline on a bend; no door behind a hedge that was seen; `edges.open`; a palm cut in two is one palm; half a set of records is refused, and a place without houses is fine.
- Plain walls had dark streaks standing on the ground: the pattern in which the shade was sampled, drawn out upwards. `anka_field_wall` in `environment/field.gdshaderinc` averages it away, and fronts use it.
  A crown whose halves are of different height is cut off whole.
- After a second look: a wall over a roof that climbs away from it begins at the wall and not a step before it; no wall is made twice in one plane; a house in the corner of two streets keeps clear of both, and is left out
  where there is no room; the index says how many `boxes` belong to it, and a cut file of them is refused.

## No picture of the street before it is there · 24 December 2026

- Paint mirrored the shared picture of the street from the first frame on, while it takes eight frames to be made. Until then it holds whatever lay in that piece of the card's memory: black, or a white glow over every car near. Now paint mirrors the sky until the picture is
  whole, and again after a leap in time or place (`cut`). `mirror.whole()` tells a capture how long to go on drawing, and the starter does. The same for a car with a probe of its own.
- `tools/vehicles/look.gd` opens cars again.

## Buses that think ahead · 24 December 2026

- A bus looks for the way to its next stop while it stands, 90 lanes in a frame. In Ocean Park one that had to go far round took 64 ms in the frame in which it left. `network.gd` has `seek()` for whoever has time: `asks.go_on(count)` until it is true, then `asks.way`.
- `lighting/README.md` says when a place sets `overcast_gain`. The default is still 1.3.

## A shorter wait for the first picture · 24 December 2026

- Before its first picture Ocean Park kept the main thread busy for 8.9 s of processor time on the machine it was measured on, and now for 4.6 to 6.1, in three runs of which the first had to share the machine.
  Half of that is work that was done twice or in the long way: a second hull for each vehicle, every lane held against every body, each sort of vehicle looked for in the town anew. The other half goes on beside the rest, on another thread:
  the ground of the town, the richer light copies, the numbers on plates, cracks in the road, and the car that somebody will sit in.
- A place asks for two of these itself, as the starter does: `Ride.Car.ahead(folder)` first of all, and `town.ahead(start)` as soon as `finish.dress()` is over and the start is known. `town.fill()` last. Without them everything is as before.
- For the first second near vehicles are their light copies, until the richer ones are made.

## The light of the sky on matt surfaces · 24 December 2026

- Under a closed sky a white wall got 0.39 of the light of the road, where 0.49 to 0.50 is right. The renderer's quick way of gathering the sky gives level surfaces too much and upright ones too little, and by a low sun those that face it nearly half too much.
  `"even_sky": true` in the profile of `lighting/light_rig.gd` gathers it evenly: 0.52, and each of six directions within a tenth of the sum of what can be seen from there. New places start with it. **Older ones keep their picture until they ask for it, and will then look different under cloud: walls lighter, ground a little darker.**
- `tools/planting` grows fan palms whose leaves part, as those of a Washingtonia do: `"parts": 14` under `fronds`. Made for the avenue of Ocean Park and held against a photograph. Every other sheet gives the same bytes as before.
- `assets/finish/common/granite.scan.bin`, slabs of flamed grey granite (ambientCG Granite002B, CC0). Concrete looked flat in their place.
- `finish.land()` says what the ground of a town sends back, from its tones and the room each of them takes, for `land` in the same profile.
- A bus leaves out a stop that no street takes it to, and looks for the one after. Before, it searched the whole town for each such stop in one frame, 44 to 50 ms, and then drove about without a goal. `buses.out_of_reach(kind)` tells which stops those are: 6 of 39 in Ocean Park, five of them in lanes with 2.8 m of room, and a bus asks for 2.85.

## Creases, and shut lines that do not break · 24 December 2026

- `tools/vehicles/lean.py` measures how a panel leans from the bands of light on it, in several photographs with known cameras. On invented bodies within 4 degrees above a crease and 7 below. `crease.py` takes an angle for each side.
- `vinfast_vf7` and `vinfast_vf9` have their creases by it. The gain is a sharp line and band, no more. The VF 9's shoulder still mirrors half as much as in one photograph, and its shape is not the reason.
- `tools/vehicles/seams.py` marks how far paint is from a gap, and `vehicles/paint.gdshader` draws the gap no thinner than most of a pixel. Before, doors and wheel arches were edged with dots from 5 m on. Those two cars and whatever is exported
  from now on have it. For the others: `python3 -m tools.vehicles.seams assets/cars/*`, which rewrites some 100 MB, so it waits for the next change of their bodies.
- The starter's `project.godot` gives Godot 16 workers. With one for each core a first start could stand still for ever, all of them waiting for shaders that nobody was free to compile. A place that exists should take the two lines over.
## A place shown in a browser is drawn once · 25 December 2026

- `tools/play/stream`: a place was drawn a second time for every other picture, because Godot draws by itself while a picture is being read back. Driving in Malibu went from 17 to between 22 and 25 pictures a second, standing
  from 23 to 28. Bixby had its 30 already and keeps them.
- Shaders were only told of time by those second draws. In a light place water and wind stood still, in a heavy one they were slow. They now keep the place's own time, to a tenth of a second in fourteen.

## From a clone to playing, with one command · 25 December 2026

- `tools/play/try.py` and `starter/place/tools/try.sh`: fetch the pinned engine, make the place, make it again after a pull that brought something new, play it, show it in a browser. What is different in a place stands in its `try.json`. From Ocean Park, where it had
  its names, versions and ports written into it. `tests/try_place.py` has an invented place with a build of its own, and `tests/starter.py` plays the starter's with the real Godot.
- `browser` does not know whether Tailscale serves already: it prints the command each time.

## How fast a place is, view by view · 25 December 2026

- `sh tools/try.sh numbers` and `pictures`, from Ocean Park: `tools/play/numbers.gd` stands in each view of `data/drive.json` while the game goes on, and `cpu.gd` counts processor time there without a screen. New places have three views to begin with.
- The starter's `main.gd` has `show_view(view)`: on foot or at the wheel, and one goes on from there. `--capture` uses it, takes another list with `--views FILE`, a leaning camera with `up`, and views from the car.
- Tried without a screen in the starter's empty place and in an invented town with a car. The numbers of a graphics card have been seen only with the software renderer and the version in Ocean Park.

## Is the water open, and does everything stand on the ground · 25 December 2026

- `tools/play/checks/water.gd` and `stands.gd`, which any place names in its `tests/checks.json`. Both come from Ocean Park, whose 47 lakes lay under a sheet of grass for a day because the map that the sheet read had changed, and no test, only a look at the lake,
  could tell. The shared one finds the sheet by its shader and asks the feet of the town where it is wet, not a list of lakes.
- `check.py` runs a shared check of a name that the place has no test for.
- `tests/town_checks.py`: two invented towns with a pond, covered by the wrong map, by no map and by a sheet that asks nobody. In Ocean Park the shared checks agree with its own: 175 of 544,480 square metres of water lie under the land, along the banks (its own, which
  asks the drawn lakes: 122 of 530,594), and 24 of 57,328 things stand wrong (its own: 11 of 55,345). Ten of the others are gates of `tools/finish` that its own never looked at.

## Parked cars leave a bus its way · 25 December 2026

- `streets/parked.gd` has `passes`, 2.5 m, and `make_way()` for cars set by a rule or a list: whoever would shut a lane to a bus stands further back or is left out. **Cars at the kerb may stand some centimetres from where they were, and a few are gone.** From Ocean Park, which had
  both a wider `room` and a function of its own for it. With the shared one and the usual `room` it has 41 parked cars more and all 39 stops in reach. Working them out took 1.9 s for 7,400 cars, as before.
- `network.gd` has `passing(body)`, which lanes lie beside a body and how near, and `takes(..., empty)`, whether a lane would do with nobody parked in it.
- `buses.gd` refused every stop that lies more than 2 m above or below zero, as those of another town. It looks from above now. Found by the test for the above, in a town on a slope.

## Road, wall and sky on photographs · 25 December 2026

- `tools/measuring/light.py`: how bright the parts of a street are beside each other, on anybody's list of photographs and on a picture of one's own, and what more light or another white point would make of that picture before it is drawn again. From Ocean Park, and gives the same numbers there.

## What stands beside a kerb stands on the ground · 25 December 2026

- `tools/finish` asks the levels that feet walk on for the height of a gate, a lamp or a tree. It had read them off its own map, whose squares are a metre wide in a large town: ten gates of Ocean Park stood 12.5 cm too low, sunk into the pavement. `checks/stands.gd` found them.
  A town that is dressed again has the same things in the same places, some of them a kerb higher or lower.
## Woods and houses as a laser saw them · 25 December 2026

- `tools/streets`: houses that the map gives no height take it from the laser survey, `above` in the rules, if it covers at least four tenths of the house. Beside the road through Big Sur the guess had been 9 to 13 metres for lodges of 3 to 5. `onward.py` plans it by itself.
- `tools/measuring/crowns.py`: how the tall trees of a place are built, out of the points of a survey.
- `tools/planting`: a tree with `tiers` can have a `tip`, a stem its own `sway`, and a plant its scanned bark (`bark_scan`), which `planting/grove.gd` puts on without a word from the game. Plants made before stay byte for byte as they were.
- `tools/landscape/growth.py`: a crown reaches 1.2 metres at most into what is kept free beside the middle of a road, which `trimmed` says, and a kind that is `lifted` keeps its breadth. `OUT.json` is of version 2, whose breadths are those drawn.
  Before, `growth.gd` made them broader once more, over whatever had been cut. It still reads version 1 as it did.
- `tools/streets/straighten.py`: the yellow line comes first and holds the search for asphalt, and is looked for again from where it was found. Through Big Sur 300 m of the road lay up to 6 m beside its line, nothing does now.
  Of two roads side by side each keeps to its own line, or to its asphalt if only the other has one. It goes no further than halfway to the other, also if that one is told to stay. A carriageway of one way is not laid under the yellow line at its edge.
- `tools/streets/build.py`: between its junctions a street follows the line of the map to 3 cm, also where it is made of several ways. osm2streets leaves out corners until a bend lies half a metre beside itself, so lanes went to and fro on their road and two stretches that were
  made apart did not meet: up to 1 m beside each other at their end. The same files also come out 2.5 times as fast, for the ground is asked about all pieces of a section at once.
- `tools/landscape/colour.py` works on one band at a time: 1.6 GB for a stretch of five kilometres instead of more than a computer with 8 has. One spot in 200,000 differs, by one step of 256.
- `planting/far.gdshader` with `far_n.bin`: from afar a stem lets no light through, keeps its own tone and stands in the shade of its boughs. Pictures without that alpha look as before.
- `tests/crowns.py`, and new cases in `tests/streets.py`, `along.py`, `country.py`, `planting.py`, `road.py` and `anka_planting.gd`, each in two unlike places.
## Depth: shade where things meet, light from wall to wall, leaves inside a crown · 25 December 2026

**Every town that wears a finish looks different with this, and every place with plants of `tools/planting`, without asking for it.** What a place has to ask for is marked so. Plants of `vegetation/` are as they were. A place that never calls `finish.sky()` gets no light from the screen.

- `finish.sky(rig)` turns on what the lighting has for depth, `rig.depth("full")`: light and shade that things throw at each other, found on the screen (SSIL). On 18 spots of a yard under a closed sky, against traced light (`tests/yard.json`, `tests/anka_depth_views.gd`),
  a town without any shade was off by 0.36 of the open sky on the mean, with its field shade alone by 0.26, and now by 0.11. `--middle` has it too, `--cheap` has not. A place that sets its own says `finish.depth = "own"` before `sky()`. Asked for: `"both"` adds a second, finer shade (SSAO), which
  made no difference on those spots. In a car it rests, since the cabin has light of its own. It fades with the day and is off in the dark: a street lit by lamps looked the same without it.
- It costs 42 MB on the card at 1280 x 720. Drawn in software it was the dearest part of a picture without much in it, 330 ms beside 257 for all else, SSAO half of that. Nobody has measured it on a real card. Drop it first if a place is too slow: `finish.depth = "light"`.
- Plants, street furniture, lawns and walkers stand in the shade of the houses round them, as ground and fronts do since long: the same map of the town, which nobody had handed them.
- A wall keeps its own half of the sky. The map says how much of it the ground sees, and at the foot of a wall the wall itself takes half. So wall feet were too dark by a fifth.
- Leaves deep in a crown get as much of the sky as `tools/planting` reckons for them. The shader had made 0.62 out of 0.34. Leaves that look up no longer have five times too much light coming through them, and have a sheen of the sky.
- Asked for: a kind of plant may bring the slopes of its leaves, `leaf_n` in planting.json. See `tools/planting/README.md`.
- Right under a car 0.03 of the light is left, not 0.16, and it falls off to the edge as traced light does.
- By day a room behind dark glass is as dark as the glass says. A share meant for lamps at night had made it twice too light.
- Filled cracks in a road are grey, not black. By eye: no photograph of one was at hand.
- `tests/anka_scripts.gd` compiles all shaders as well, without a screen. Two faults of this change would have gone out as white trees.

## Trees, shrubs and grass out of scans · 25 December 2026

Crowns that a tool had grown out of one leaf looked like green balls, and the owner asked why we do not use free scans. Now we do.

- `tools/planting` takes a scanned plant of millions of triangles (`"form": "scan"`): it follows the boughs, photographs nine sprays of the scan and sets them where the leaves grew. 4,000 to 7,800 triangles near by, 600 to 1,300 a street away, and the pictures from afar are of the
  scan itself. `grove.gd` is as it was. No graphics card and no Blender. A tree of 3.9 million triangles takes up to 2 GB for some minutes.
- Hedges, bushes and grown trees may wear sprays of a scan. Hedges have round shoulders with `round`, and no longer beat every metre with `wall` 2.
- `lawn.gd` sets scanned blades with `"turf"`, short, thin and in the colour of the ground below, which is the closed lawn. Dense tufts were tried first and looked like weeds, then like matches. Without the word it is as before.
- `tools/polyhaven.py get` brings the opacity of a plant's leaves, which its glTF does not name.
- [assets/plants/street](assets/plants/street): nineteen kinds for a hot wet city, 27 MB, for any place by `engine.py add`. Thirteen come out of CC0 scans, pinned in [recipes/plants/street](recipes/plants/street). None is of the species that stands in Hanoi: height, breadth and colour are of the real one where a photograph gave them, the leaf is not.
- `ball` has its colour from one clipped bush on a photograph under a closed sky, read beside lawn, kerb and sky. With the guess it had come out near black. A telephone lifts shade, so this is good to a third or so.
- Slopes and thickness of a scan's leaves lie beside them in `ID.leaf_n.bin`, which the leaf shader has read since the entry above.
- Palms: `crook` and `vary`, and two CC0 scans of palm bark in place of rings that stood like a ladder.
- `planting.json` tells the height that a mesh has, twigs and all, where it told the sheet's: a bush of 1.1 m stands 1.3 m high.
- Checked by `tests/scanned_plants.py` on an invented tree, by `tests/anka_planting.gd` and `tests/assets.gd`. Seen by software rendering only.
- `sh tools/try.sh pictures` gave 1280 by 720 and not the 1920 by 1080 that it says, because a capture has a size of its own. It now asks for it with `--size`, which the starter knows. A place that has its own `capture()` has to read that word.

## A game that goes on begins sooner · 25 December 2026

- `onward/road.gd`: `start(id, at, within)` and `fill(at, within)` wait only for stretches of the road that near. The others come while one plays, whole, as they do on the way. Without `within` all is as before.
- `landscape/land.gd`: `fill()` gives all pieces to the threads at once and no longer sorts what is left for every eight of them: a sixth faster.
- `onward/README.md`: read a saved game before anything is built. Bixby Creek had built its first stretch and then the one where somebody had stopped.

## The floor of a wood · 25 December 2026

- `landscape/ground.gdshader`: a fifth scan, `litter`, lies under trees, from place to place another part of it, so that no tile shows. Without it nothing changes.
- `tools/landscape/growth.py`: `under` says which plants stand below the trees, on what share of the ground and how high. They stand in drifts, off roads and houses, and more of them on slopes that face away from the sun. Where they stand is a
  guess, and the tool says so: no survey sees through a wood. It takes one byte for every second cell, 200 KB for a stretch of six by five kilometres. Files without it are read as before.
  Each kind of tree may name the colour of its `litter`, and `floor.webp` has it below its crowns: on photographs of Big Sur the ground is red under redwoods and nearly grey under alders.
- `planting/growth.gd` `under()`, `onward/road.gd` a third thicket, `planting/thicket.gd` plants as broad as they are made: a breadth of 0.
- `tools/planting/scanned.py`: low plants that somebody modelled from life, near as they came, farther off a tenth of the triangles, afar a picture. First used for the sword ferns of Big Sur, from Poly Haven's `fern_02`.
- `tools/polyhaven.py` brings the picture that cuts leaves out, which a model does not name. Without it a fern is a bunch of green ribbons.
- `tools/planting/draw.py`: a bent pane that is seen on its edge no longer smears its picture over the plant.
- Cost between the redwoods on an Apple M2: 0.4 to 0.6 ms of 14 to 18.
- Tests in `polyhaven.py`, `planting.py`, `country.py`, `anka_country.gd`, `road.py` and `anka_onward.gd`: two plants unlike each other, two coasts, two roads of which one has nothing below its trees.
- `onward/road.gd` reads the next stretch, and `streets/town.gd` its next section, through `threads.gd` `loading()`: Godot's stand-in for a renderer lost count of meshes that two threads made at once, and a test failed by chance at its very end. With a screen nothing changes.

## Archives that drop a call, and a sea without photographs · 25 December 2026

- `tools/measuring/network.py`: `ground.py` and `aerial.py` ask again after 2, 4 and 8 seconds when an archive in the network drops a call. Before that they make GDAL forget what it was sent. It keeps an answer that broke off, and asking again
  without that gave the same wrong bytes. A stretch of road reads some hundred pieces, and one lost call had ended the work.
- `tools/measuring/aerial.py`: `sea` in a plan. Nobody photographs squares of open sea, and a coast that has one was refused. They take the colour of the water beside them, only where the survey of heights says that all of it lies under water.
  Land without a photograph is refused as before. `tools/landscape/onward.py` writes it into the plans of a coast.
- Tests in `ground.py`, with a server that breaks off its answers (`tests/moody.py`), a sea in the east and one in the south, and in `road.py`.
- `tools/streets/town.py`: a street that joins at the end of a bridge no longer counts as one below it. A drive that crossed the end of Castro Canyon Bridge by 0.3 m had taken the bridge out of Highway 1, and both lanes turned round before it.
  `other_levels` in the report of a town now names the ways that are left out, and `build.py` prints them. It was a number, and nobody had looked at it.

## A road under trees · 25 December 2026

- `tools/streets/straighten.py`: `older` in `paint` names pictures of other summers. Where trees hide the yellow line in the newest, another one often shows it, since the trees lean and throw their shade another way. What lies beside the newest there,
  a metre or two, is measured where both show the line, and taken off. On Highway 1 past Nepenthe the line is seen on 83% of the way in place of 77%, and the road lies up to 4.8 m elsewhere than with one summer.
  `"summers": 2` in the style of `tools/landscape/onward.py` plans them.
- `houses` in the same plan: outlines that reach into the road that was found move the shortest way out, as one with whatever shares a wall, and by 8 m at most. The map draws houses under trees as roughly as roads: 5 of 103 stood in a road here, one of them
  on a bridge. Each is printed with how far it went, and one that finds no room stays. The corrections go into OUT.json, so that streets, plants and house fronts all know. `onward.py` asks for it.
- Tests in `along.py`: a wood over a bend with a map that guesses there, in two unlike settings, and houses in the way at two angles. In `road.py`: which summers are planned.
- `tools/streets/grade.py`: under a bridge that runs aslant to the grid a corner of the landscape lay in the asphalt, two metres wide, where the deck begins. It stays 20 cm below the road there, and where that leaves a slit beside the asphalt a wall of soil closes it. Tests in `country.py`: bridges at four angles over two grids.
- `tools/landscape/colour.py` `shade`: a bank in deep shadow came out nearly black, and stayed so at noon. Ground that is darker than this takes the colour and the green of the nearest open ground in the light, where the laser survey (`high`) knows no plant; a dark wood and the sea stay as they are, and it prints how much. Files are named from the folder of the plan. The infrared cannot tell the two apart: to it 85% of the bare ground in shadow was green. Off unless asked for; `onward.py` names the survey. Tested in `country.py` on two coasts.
- `streets/footing.gd` `gets_out`: between cliffs it paced off square kilometres of hillside in search of a road, and whoever got out of a car there, or began a game there, waited for minutes. Whoever can walk over a hectare of open country counts as free now; a yard in a town is one however large it is. Tests in `anka_country.gd`: a hillside behind walls on two coasts, a small yard in it, and a large paved one. `standing` looks every half metre close by and wider the farther out it is: from the middle of a bay it had asked of more than a million places.
- Out of the review of these: houses move into no drive or path either, whose lines nobody corrects (`aside` takes them as `others`); a short bridge over a street keeps it, wherever that street has room below it; older summers are asked also where the newest shows nothing of a road;
  a summer counts as whole by what the outlines of its sheets show together; the line of two pictures is compared 256 points at a time; and the key to an archive is asked for again if it breaks off. Each with a test.

## Modules without circles · 25 December 2026

- Nine of 31 modules needed themselves by way of others: water needed the long road for twelve lines, and the long road needs water. Two moves end that, and nothing that is drawn or driven changes.
  `onward/origin.gdshaderinc` lies at the root as `origin.gdshaderinc`, beside `threads.gd`. `vehicles/bodywork.gd` with its six shaders and `wet.gdshaderinc` is a module, `dressing`, since petrol pumps and charging posts wear those finishes too, and people are read with it.
- `vehicles/bodywork.gd` still leads to it, for places that load it from there. It extends the new one, so whoever tests or types `car.body` against it loads the new path. The shaders and `origin.gdshaderinc` have no such file at their old path. No place on the fourteen newest branches of Wanderlust names them.
- `vehicles/surroundings.gd` and `roadside/lamplight.gdshaderinc` lie at the root for the same reason: passers-by, lawns and goods keep out of what paint mirrors, and leaves, walls and seats feel the street lamps. Both old paths lead there.
- `tests/circles.py` names a circle for every module that is in one, with the files that close it, and fails. It also fails when something at the root needs a module, and when a path leads nowhere. `--who` shows who needs whom. On the commit before this it names seven circles. Data files, scenes and `class_name` are not followed; the addon has no scenes and no `class_name`.

## What may be asked of the ground · 25 December 2026

- `underfoot.gd`, at the root, is the one place that says what plants, sounds, feet and wheels ask of whatever is underfoot, what each question means, and what holds where a ground leaves one out. It was spread over 12 looks for
  a function in six scripts, and they did not agree: a car that left its lane on a ground without `ride()`, or was left behind on one that `knows()` its end and has no `elsewhere`, broke the script and stood at the zero of the world. No
  place that we know had such a ground.
- Whoever keeps a ground looks at it when it is handed over: the driver, the traffic, a walker, `footing.beyond`, `growth.gd`, `coast_sound.gd`, and the wayfinder if it gets a grid. What it cannot do without and does not find is named once,
  at that moment. What may be left out is asked through functions in `underfoot.gd`. The ground itself stays what was handed over.
- For the grounds of this repository nothing changes but the cost, measured in turns on the cloud machine: a driver's `stand()` takes 9.1 us instead of 8.9, once a frame, a walker's step 7 as before, and handing a ground over 2 to 3 instead of 0.3.
- `tests/anka_underfoot.gd` asks 15,000 places of three towns and two coasts, among them walls, decks with land below and ground past the edge of the map, whether what `footing.gd` and `land.gd` say fits together, and tries grounds that
  leave out one thing or another.

## A drape hides its sheer · 25 December 2026

- `handling/drape.gdshader` is opaque. It wrote `ALPHA`, so in the Compatibility renderer on Apple and phone chips the sheer behind it was drawn in front. Forward+ and software renderers looked right.
- `handling/sheer.gdshader` draws every sheer. One without `daylight: true` looks as before.
- `tests/anka_curtains_views.gd` paints the sheer red and looks at the drape. It fails on the shader before this, in Compatibility on a Mac.
- Two lessons: this one, and lamps that a VoxelGI takes although their bake mode says no.

## A held thing comes all the way back to the hand · 25 December 2026

- `handling/handling.gd`: a thing that had gone out to a surface stopped short of the hand by its last step, 5 to 42 mm in three runs of one check depending on the frame rate, and stayed there while it was tipped or carried on. `tests/anka_handling.gd` fails on the code before this.

## Basics, things, systems · 25 December 2026

- `addons/anka_world/README.md` names every module in one line, in three layers: basics that serve whatever stands there, things, and systems that join several kinds of things and keep them going. A module may need its own layer and earlier ones.
  All 32 kept to that already, so nothing was moved. Which layer a new one belongs to is said there.
- `tests/circles.py` reads that page. It fails when a module needs a later layer, when a folder has no row, two of them or a row no folder, when a row or a heading cannot be read, and when something lies loose at the root that the page does not explain. `--who` goes layer by layer.

## Anything can hit anything · 25 December 2026

- `blow.gd`, at the root, says what a blow is and how whatever is hit answers, for bullets, blades, fragments, blasts and cars. Things that break and people who react answer it, and so can anything of a place's own.
- `matter.json` and `matter.gd` are the one list of what things are made of. It takes in `breaking/materials.json`, which is gone, and the names that `report.gd` had of its own. `asphalt` and `rubber` are new, rubber a STAND-IN.
- `weapons/lands.gd` joins shots, blades and grenades with marks, sounds, things that break and people. That had lain in `tools/weapons/range.gd`, so every place would have written it again.
- `Blast.fragments()`: a fragmentation grenade throws 1,200 pieces of 0.17 g at 2,050 m/s, from its filling and its metal. They put standing men out of action to 15 m, which is the published radius and was not used. `blast` in its sheet stays
  for games that want one radius, `pressure` is the wave alone, and `breaks` is what walls feel, for all that explodes.
- `reacting/bears.gd` says what a wound, a blast or a car does to somebody, and a game may put its own in its place. `body.reset()` ends a limp as well.
- `streets/solid.gd` makes a town solid for bullets and rubble, `streets/hulls.gd` cars. `streets/bumps.gd` is what a car runs into: people are thrown 4 m at 20 and 15 m at 50 km/h, where sliding with 0.6 gives 3 and 16, a wall of bricks takes
  half the speed of a car at 50, a slab of 20 cm stops it, and along what does not give a car slides. `ride.bumps` for the player's own, by hand and by itself.
- `Blast.reach()` found nobody who stood on a street or beside a car made of triangles, since Jolt counts each. `Blow.around()` asks again until all are found.
- Changed for whoever used the range's rules: a blade that only touches a head no longer kills, below 60 J, and a blast pushes loose things by the size they show it. It had pushed a can as hard as a man.
- The range has a car to shoot at and one that comes through (K), and `--cars`. `--break` and `--people` now try grenades and charges too: `--break` had passed with a script error and without a look.
- `tests/anka_blows.gd`. Not here: dents, broken lamps and flat tyres of cars, houses that break, bullets that go on through what they hit, and open country that stops them.
## Two changes that met in main · 25 December 2026

- `tests/anka_country.gd`: its yard was its own open country and had no `floor_at`, which `underfoot.gd` asks for since the change before. Each was green by itself; together `country` failed on `main`. The yard lies in a steppe of its own now.
- `tests/run.sh`: this part of `country` failed without a word. It shows what the engine said.
## Cars stand on the road again · 25 December 2026

- **Changes every car, bus and scooter without asking.** Seen from behind, a car seemed to float: the road under its tail kept 0.70 of its light where it had kept 0.36 before, and by night or in `light` nothing took the rest. On 25 December the dark under a car had been made lighter by what light found on the
  screen added in a view from the side. That effect does not see an underside that the eye does not see, and it is off by night and in `light`.
- The dark is right by itself now, wherever one looks from. It is made of what takes the sky from a spot, the body over it and the sides beside it, by the length, width and height in the sheet, in place of one curve for all. Beside the car the road is darker as well, since a side of 1.6 m takes half of the sky at its foot, and a bus reaches three metres.
  With light found on the screen both together come out darker than traced, by 0.1 to 0.2 close to the body.
- In the sun only the sky's share goes, so a road that the sun reaches beside a car loses little, and lamps give nothing back.
- One quad as before, but larger: 5.4 x 8 m for a car in place of 2.5 x 5.2 m, lit in place of unlit, and a shallow dish, so that a road with a camber does not come through its rim. Not timed on a real graphics card.
- `tests/ground_shade.gd` holds the shader's own functions against light traced under a VF 7, a Model Y, a bus and a scooter at 820 spots, and what the camera behind a car sees by itself.
## The VF 7's rear bumper reaches as far down as the car's · 25 December 2026

- `vinfast_vf7`: the lower edge of the rear bumper stood 4 cm too high in the middle and 3 at 0.7 m, so that a camera behind the car saw road where the car should be. It is traced now, in three photographs, and the seam between
  black and grey with it. In the two close photographs both lie within 12 mm of it. From the chase camera the car still shows more road below it than the Model Y: the real one does.
## Parked cars belong to their street, and lawns drift between green and yellow · 25 December 2026

- `streets/parked.gd` throws its dice by the name of a street and where a lane begins, not by the number of the lane. After one more street on the map every parked car of Ocean Park had stood elsewhere. **They stand elsewhere once more with this, and then stay.** Each car also says its `lane`,
  since its `id` no longer does.
- `mixed` says how soon a row of parked cars is broken by a gap. With 0.22, as before, a street that is not half full still has rows of eight cars and more. With 0.7 two or three stand together, and as many in all.
- Two faults that the new dice showed: round a bend the nose of a parked car could reach over the middle of its own lane, and cars of one row all left for the day together, since two words that differ in their last letter alone have nearly the same number.
- `paving/`: a row may `drift`, `{"tint": [1.5, 1.05, 0.95], "metres": 11}`, for lawns that are one even green from thirty metres on. Blades wear it as well, and `Paving.drift_of(row)` gives it to a place that draws its land from afar. Off unless a row says so. Measured on one drone photograph
  of a mown lawn: red to green goes from 0.42 to 0.62.
- `assets/plants/street`: the leaves of `fan` give back twice the light and those of `hedge` 1.5 times. Under a closed sky the crowns of three photographs have half the light of the lawn beside them, ours had 0.28 of it. The hedge has the colour of the bush whose leaves are of the same scan, for no
  photograph shows it. Every other file came out as before.
## Behind shop windows · 25 December 2026

- **Cafés look into a room in every town that has them, without asking**: a counter with somebody behind it, and two rows of tables, chairs and guests at 1.5 and 3.2 m behind the pane, which shift against each other as one goes by. They were bands of colour and table tops without legs. Scanned furniture of Poly Haven and people of
  `assets/people`, drawn once by `recipes/goods/rooms.py`.
- **Every shop with 2.9 m or more over its floor has something over its head**: menus, more shelves, pictures or an air conditioner by trade, and lamps, a duct, tubes or a fan that hang. Goods ended at 2.4 m, whatever the height of the window.
- Asked for: signs may name three more trades, `restaurant`, `salon` and `clinic`. Where the pictures are missing, a café or a pharmacy stands in. The three packs name them, for towns that are dressed from now on.
- Asked for: `fronts.signs_by_day(0.5)`, or `signs_by_day` in a pack's `walls`, lets lit lettering burn by day.
- **A sign that names no trade hangs over a bare, painted room.** Goods were drawn by lot there, so a kindergarten could have a baker's shelves. Give such signs a `trade`. Goods by lot stay where no sign has words at all.
- No geometry and no passes. One more array of pictures: 27 MB on the card as it is read, 7 MB once `tools/play/pack.gd` has packed it, 0.3 MB to download. At most six pictures are asked for at a spot of a café's window where there were two, and four of a shop with shelves in place of two. The first thing that is hit ends it.
  Drawn in software, a picture half full of windows took 206 ms of all threads with cafés, 193 before, and 283 with bakeries, 274 before, of which 100 go to the empty picture. Not timed on a real graphics card. `--cheap` has none of it.
## Trunks are seen from outside · 25 December 2026

- **Changes every tree of `planting/` without asking.** The corners of all wood lay in the wrong order, in every file that `tools/planting` had written: 162,848 triangles in 43 files. The engine leaves out what it sees from behind, so one looked through the near side of a trunk at the inside of its far one. The foot ended
  in a light crescent of the ground inside it, its lower edge curved upwards, and light came to the bark from the wrong side. Trunks are round now and stand on the ground.
- `tools/planting/mesh.py` puts wood the right way round as it writes a file. In the finished files of `assets/plants/street` and of the plants in `tropical_city`, `dry_coast` and `temperate_brick` only the order of corners is another, no byte beside it. Leaves are drawn from both sides and keep their order.
- Pictures from afar stay as they are: grown plants are painted as strokes, and for scans only the way a corner faces counts, which was right.
- **Whoever grew plants of their own turns them**: `python3 -m tools.planting.mesh game/assets/plants/*/*.glb.bin`, no scans needed. In Bixby these are the redwoods, alders and cypresses, ten files. A plain model from elsewhere is not touched.
- `tests/planting.py` looks at the wood of every plant file that is given away.

## Scooters stand on their two wheels · 25 December 2026

- **Changes parked and driven two-wheelers without asking.** The ground was asked for a height under four corners, as for a car. A scooter half on the pavement stood at the mean of both, 6 cm over the road or as deep in the pavement: of 4,820 wheels in Ocean Park 610 hung in the air and 3,494 were sunk by 2 cm or more. Now 11 are, on the
  very edge of a kerb.
- `Fleet.kinds()` says `two_wheels` of whatever has all wheels in its middle, by its sheet, and `Underfoot.stand(ground, pose, kind)` goes by that. `Footing.ride()` takes a width of 0.
- **On a slope parked cars leaned twice as steeply as their street**, up to 20 cm from one end to the other at one in ten. `parked.gd` gave `ride()` a pose that followed the slope already. It lays every pose level first now. Flat towns see no change.

## Where people park, by kind of street · 25 December 2026

- Asked for: `parked.ways = {"residential": {"road": 0.5, "half": 0.35, "up": 0.15}}` says for each kind of street which share stands on the road along the kerb, half over the kerb, or on the pavement. Without it cars stand as before: more than three quarters of each on the pavement, so that the lane stays free.
- For cars on the road the traffic has to go somewhere. A town whose folder holds `parking.json`, `{"strip": 2.1, "lanes": [...]}`, keeps a strip along the kerb of those lanes for them. Both ways of traffic share what is left and drive side by side past the parked cars, as wide as the road allows, and are back on their old lines at every
  junction. Lines on the road, kerbs and turns stay. `Network.give_way()` does it, for roads with one lane or one each way.
- Buses do not go where less than their width is left.
- Counted in Ocean Park on one drone photograph with a solved camera, four villa streets, 34 cars: 18 on the road, 11 half up, 5 on the pavement, 31 of them on the same side of their street.

## Cars are wrecked · 25 December 2026

- `vehicles/wreck.gd`: metal goes in by the rule with which crashes are reconstructed, fitted to three tests of the US government, one of them of the car we have. One coarse grid bends the full model in the shaders of `dressing/`, and says where
  glass, lamps, tyres, wheels and the hull for bullets are now. Side windows burst into crumbs, windscreens crack and stay.
- `streets/wrecks.gd` joins it to walls, other cars, people, shots and blasts. `driver.gd` tells what a crash leaves in the metal (`crashed`), and with `hard` it drives as a real car does against a wall. Off unless a place asks for it.
- The range has a block of concrete for its fourth car (K), and a wreck stays to be looked at.
- Looked at and not used: [carcrashsimulator](https://github.com/lightcodegit/carcrashsimulator) (MIT) pushes each corner of a light model on the processor by a round dent. Ours have 320,000 corners, and a round dent is not what a wall
  leaves. `RoniSaroniemi/car-sim-lowpoly` (MIT), which bends a skeleton of nodes, could not be opened from here and was not read.
- Stays out: nothing. It is all shared. Not here: parts that fall off, airbags, steam, fire, traffic that crashes by itself, and nothing was seen on a Mac.

## Houses break · 25 December 2026

- `streets/ruins.gd`: explosions and the player's car open the walls of any town by `tools/streets`, with a bare room behind. Blocks over an opening bridge it but for a triangle, over a wide one the wall above falls, and with half of a storey gone the
  house. Feet and wheels go where nothing stands any more. Nothing is made before it is hit, and without it nothing changes.
- `breaking/`: `carve.gd` cuts a rectangle out of a drawn wall. `breakable.gd` has `blocks()`, `loosen()`, `let_go()` and `stands()`.
- `fronts.gd`: `breaks`, `open()`, `seen()` and `raze()`. `streets/solid.gd` changes one finish of a section, `footing.gd` knows openings and rooms, and `driver.gd` asks `wall_gives` before it crashes.
- The range has a street: `--street TOWN [FRONTS]`.
- Known by their descriptions only, and not used: [shattergrid](https://github.com/JulianDr14/shattergrid) (Apache-2.0) breaks a world of voxels that it draws itself, and ours are triangles and shaders. `godot-destruction-core-lite` (MIT) is for 2D.
- `tests/anka_ruins.gd`. Stays out: nothing. How large a hole is, and when a house falls, are estimates by eye, and nothing was seen on a Mac.
## Houses that stand alone · 25 December 2026

- `tools/houses/scattered.py`: every house of a town in open country, measured on ground of its own, under trees where need be, coloured and dressed. `--shifts` finds outlines that do not lie where the laser saw their house. `given`
  takes what somebody measured by hand. `massing.py` stays for rows along a street and makes what it made.
- `tools/houses/dress.py` knows `base`, `deep` and `soil`, chooses by `use` and `id`, and has `low` for storeys that nobody could stand in. The 120 houses of Malibu come out the same to the byte.
- `tools/streets/town.py` reads `shift` and `outlines` in the corrections of a map.
- An independent review found ten faults, each with a test now. Bare slopes passed for roofs. Now soil counts as none, and a third of an outline has to stand 1.5 m high. Of 277 houses five lost a roof that had been read off soil and boughs. A house
  moved out of a road was shifted once more by whoever read the corrections, and one with a new outline was not moved at all: `straighten.py` writes `aside` for it, in metres. Two shifted houses with one wall went
  twice as far at their common corners, and a fence at one was pulled along. A house whose middle and whose walls lie in different sections could be drawn twice or never where a stretch with real houses meets one without.
  Colours were read where a moved house stands and not where the picture shows it. Doors opened into 0.8 m of soil. Of two surveys the first by name was asked first and not the newest. An answer that broke off was
  taken for whole, a point without a height for a roof, and a rebuild that failed left no houses at all.
  Its second look found six cases more, among them a corner that an extract lacks and that got a made-up place, and a house pulled out of shape by the road at its corner. Points fetched without the names of their
  surveys are asked for again, a door that is all of a wall opens into no bank either (what stands below the floor, such as piles, stays open), and `shift` and `aside` refuse roads.
- `scattered.py`: a low shed at the back of an inn no longer pulls its floor into the ground. The floor follows the eaves of all but the lowest tenth of a house. 48 of 358 had stood up to 0.9 m too low, with soil before their windows.
- `onward`: a stretch with `houses/` shows them in place of the town's boxes, for its own side of the line, and `road.light()` lights them all. `tools/landscape/onward.py` writes the plan for each stretch.
- `fronts`: `lights` and `lights_up` for windows with thin bars, `own` for a part of a town, `lie()` for a world that moves. Towns with the same walls share their scans, and scans of two sizes may lie together.
- `tools/measuring/lidar.py` keeps its connections open: 45 seconds for what took more than six minutes.
- Known from 358 houses beside Highway 1 in Big Sur. `tests/lone_houses.py` builds a wooded hillside and a plain whose map is wrong.

## The dark at the foot of things falls on whatever ground is there · 25 December 2026

- **Changes every place with vehicles, posts or trees without asking.** The dark under a car was a quad at the height of the road, so a pavement 12 cm higher covered it, and light copies had none at all, which most parked cars are. Now each has a low box, and its shader reads from the depth on the screen what ground was drawn there: road, the
  face of a kerb, slabs, a slope, a deck. Nobody has to say how high the ground is, and a car that climbs a kerb needs nothing new.
- **Light copies of cars, buses and scooters have it**, all in one draw, up to 80 m. **Lamp posts, poles, bollards, tubs and the trunks of planted trees** from 3 m up have a round one, up to 45 m, as thick as their mesh is a foot over the ground.
- It leaves out what rises from the ground past 0.23 m: walls, legs, other cars' wheels as seen from the side. At the rim of a wheel only the samples on the ground get darker, with or without MSAA. Two cars bumper to bumper leave 0.47 of the light between them, traced 0.43.
- `lighting/foot.gd` for whatever else stands: `plant(Foot.upright(radius, high), poses)`, `follow(eye)`. `vehicles/ground_shade.gdshader` has moved to `lighting/foot.gdshader`. `car.under` is a box, with its extent in `custom_aabb`.
- Costs one draw for all light copies, one for posts and one for trunks, and a copy of the picture's depth if nothing else has asked for one. 300 light copies in view: 13 draws in place of 12, and 7 % more time in software. Not timed on a real graphics card.
- Not in the pictures that paint mirrors, which have no depth to read. In the browser's renderer it does not know the sun, and is as dark on sunlit road.
## Windows without curtains · 25 December 2026

- Asked for: `curtains` in a palette of `fronts`, from 1, as before, to 0. Three rooms in four had something drawn before the window, whatever the house. On two photographs of a row of new shophouses none of some thirty upper windows has any, and they are evenly dark.
## Slopes, circles, concrete · 25 December 2026

- `planting`: bushes and ferns lie along the ground. Each was upright and pressed flat before, so on a steep bank it stood out like a shelf. `growth.gd` and `onward/grown.gd` have `slopes()`, `thicket.gd` and `far.gdshader` shear by it, near and far.
  Trees and level ground are as before, and so is whoever tells `thicket.gd` nothing about slopes.
- `tools/landscape/growth.py`: a bush beside a road is as low as keeps it out of the lanes. It was free to stand anywhere in its cell and is broader than that, so some hung over the white line. Build `growth` again.
- `tools/houses`: `scattered.py` finds circles in the outlines of a map, one or several side by side, measures how high each stands and gives it a flat roof or a cone. `dress.py` puts walls round it, `fronts` has `body: "cone"`, and `round` chooses a style.
  Nothing changes for houses without one: the 120 of Malibu come out the same to the byte.
- `tools/streets`: with `"concrete_roads": true` what the map calls concrete gets the finish `concrete_road`, under the same paint. Off unless a place asks.
- Known from the road past Partington Ridge: a gallery in three redwood tanks came out as grey blocks, and four bridges whose decks the map calls concrete were paved with asphalt.
  `tests/lone_houses.py`, `tests/country.py`, `tests/streets.py`, `tests/anka_country.gd` and `tests/anka_onward.gd` hold all of it, each on two slopes or in two places.
- A review found twelve cases that the first version got wrong. A bush on the line between two stretches lay flat, and stretches whose origin is a whole number stopped the script. Walls of round parts ended too early or too late where another part
  meets them: every one is cut now exactly where the outline of the other crosses it, `footprint()` and `clear()` in `dress.py`. A round part in a box was taken for a party wall as wide as its square. Bushes were measured from the cells of a road and not from
  its line, up to a cell too near, and the least size overruled the room there was. A concrete way had round ends that lay on the asphalt beside it, and the finish had the name of the one for bridges. A square without corners counted as a circle, a point drawn
  twice hid one. A tank whose roof no laser saw became as low as its ground: it takes the height of the broadest beside it, or is a guess where that is half of the house.
  Its second look found more of them. A road narrower than a cell kept no bush away. Points on a bough over bare ground made a cone with its eaves in the soil. A tower half seen was judged by the soil in it as well. Towers a finger's breadth apart lost
  the walls between them, two in one place had each wall twice, and seven or eight points set by hand were too uneven for a circle.

## Tables before every café of a row, not before one · 25 December 2026

- Asked for: `"each": "shop"` in `things.company` of a pack asks every shop by itself. Without it each house front has one group at most, and a row of shophouses a hundred metres long is one house on many maps. In Ocean Park no share could make its shop streets lively.
- `wall` may be a list of distances to try, nearest first. The ground is known in squares of half a metre, so a table 0.3 m before a wall often stood "in the house": of 62 shops on one street that had the trade, 51 had no table for that reason alone.
- A thing `sunshade` is a parasol, as large and of the colour that `company.sunshade` says.

## A town says which tools built it · 25 December 2026

- `town.json` has `tools`, a mark of `tools/streets` as it was. `tools/play/check.py` fails when a town in `data/` was built by others than those beside it, and says so once of one from before this mark; `python3 -m tools.streets.stamp GAME/data/town` asks for one. A place had taken a newer engine and kept its town: its checks ran on a town that no
  fresh clone gets. **Whoever pins this builds the town again**, since every town from before lacks the mark.

## Whole cars are those one looks at, and light copies no longer look like foil · 25 December 2026

- **Changes every place with traffic without asking.** Light copies had a clear coat as sharp as a real one, roughness 0.05. Their normals are right to about one degree, but turn at every edge of their triangles, and each door mirrored the street as crumpled foil. The coat has 0.35 now: `coat_rough` of `Fleet` and `Distant`.
- `fleet.most` places for whole cars went to the nearest, also behind the eye: in six of seven views of a drive one of two stood where nobody saw it. They go to those that are largest in the picture now. Who has just gone out of sight keeps his place for a second, so a glance over the shoulder swaps nobody, and one that nobody sees is
  never made whole. `fleet.eyes` takes further cameras, such as those of the mirrors: `mirrors.eyes()`.
- At least `pause` (5) frames lie between one car made whole and the next.
- `fleet.waits` counts those that are still to come. For a picture `fleet.complete(camera)` and `life.complete(camera)` read all bodies and make whole who should be, or it shows light copies that a player sees for a moment only. The starter's `--capture` does that now.

## The dark at the foot of booths, benches and shelters · 25 December 2026

- `Foot.block(size)` is something square that stands flat on the ground, within 0.045 of traced rays. `Foot.feet_of(mesh)` measures what a thing stands on: one square for a booth, four feet for a bench or a shelter. Give each to `plant()`. The shader is as it was.

## Grounds of schools, temples and estates · 25 December 2026

- **Changes a town with a school, a kindergarten, a hospital, a temple, a town hall or a police station once it is built and dressed again.** Those stood on open meadow, with shops in their ground floors and people walking across. Each now has a wall or bars along its outline, a gate towards the street with its
  name, a paved court, walks to its doors, trees, hedges and benches, and a school a flag and racks. A town that is not built again stays as it was. `"grounds": {"kinds": {"school": null}}` in the finish of a place switches a kind off.
- [tools/grounds](tools/grounds/README.md) plans them out of the outline alone, so all of it is a stand-in. A place that has a photograph says what it knows of one of them under `named`: where the name stands and in which colours, the stones of the court, the edge.
- The edge is in the footing, for people and cars. Footways end at it, and lead through the gates to the doors. Whoever lives, sells, sits or parks before houses does so before none of a closed ground.
- Walks cross drives, service roads and parking lanes squarely and never lie along them. A drive's gate has a small one beside it for those on foot.
- `campus` and `estate` have no edge: walks, beds, benches and groups of trees. Estates are never taken from the map by themselves; name them in `rules.json`.
- `tools/streets/fetch.py` asks for the outlines of these places as well. Maps that it brought before today lack them: fetch again. Those from `overture.py` have them.
- `tests/grounds.py`: a plot with a bend, a hole and a street through it, with a pond on its corner and a temple in it. `tests/finish.py`, `tests/anka_finish.gd`: a school in a town.
## A small lawn need not drift · 25 December 2026

- A place may write `drifts.bin` beside `land.bin`, as large: how much of a row's `drift` a lawn has there, 0 to 255. Stretches of colour some metres wide are right on a meadow and read as stains on a lawn of twenty metres. Ground and blades follow it, and `finish.drifting()` gives it to a `lawn.gd` of the place's own. Without the file all is as before.

## Lanes with scooters by the wall and plants in tubs · 25 December 2026

- **Changes `tropical_city` without asking.** Before walls whose pavement is 0.85 to 2.5 m deep no row of scooters fits, so alleys stood empty. `things.lane` of a pack puts one lengthwise by the wall here and there, and plants in tubs. A place says `"lane": null` for none. Where the road touches the wall nothing stands, for traffic would drive through it.
- `Dress.poles(only)` sets poles and cables along chosen streets, for a place whose estate has none and whose villages do.

## `sh tools/try.sh update` · 25 December 2026

- A build that writes files Git holds left them changed, and the next `git pull` refused. `tools/try.sh update` puts back what only the build had changed, pulls, and makes the place again. It knows them by `build/left`, which each build writes: a file that anybody has touched since counts as his own. Then, or with anything laid out for a commit, it names the
  files and stops. It never throws anything of his away. The first build with this version has to be made before it can tell.
- Best is a build that writes nothing Git holds: `git status --short` empty after `sh tools/try.sh build`.
## Water that falls · 25 December 2026

- `tools/landscape/falls.py`, `water/fall.gd`: a waterfall out of a survey and a photograph, thin or broad, free or sliding on rock, onto ground or into water. It leaves its edge as fast as takes it to the foot that was measured.
- `audio/fall_sound.gd` with `assets/sounds/falling_water` (CC0): as loud as the power of the water, hidden by edges as the sea is. The share of a millionth comes from two papers named in the file.
- `onward`: a stretch with `falls.json` draws those that land in its ground, and `road.falls()` tells whoever listens. Nothing changes without that file.
- `tools/landscape/growth.py`: `falls` keeps plants out of the water, `beaches` keeps scrub, ferns and the floor of a wood off what the map calls a beach. Both are off unless a plan asks. `ways.under()` can fill any area of the map, with `also`.
- Known from McWay Falls in Big Sur. `tests/falls.py`, `tests/anka_falls.gd`, `tests/country.py`, `tests/road.py` and `tests/anka_onward.gd` hold it, on a thread onto a beach, a curtain into a lake, two coasts and two roads.
- What stays with the game: where the edge and the foot are, how broad it is, how much water, and which bank its ears open.
- A review found fourteen things that the first version got wrong. The speed at the edge was looked for as if faster always meant farther, and a ledge breaks that: all speeds are tried now, and of those that hit, the slowest is taken. Rock was a bent sheet to the
  tool and planes to the eye, so water could run inside it. A fall that cannot get to its foot is refused and no longer drawn somewhere else. The ring lay under the water of a lake. Another fall that came broke off the sound of the one that was heard.
  Two neighbours could both draw a fall on their line, or neither. Beaches that are relations were not seen, and a bush whose cell ends at one could stand on it. Broad curtains could vanish at the edge of the view. Each has its test.
- A second look at the repairs found ten more. A narrow band of speeds that hit could slip between two that were tried, so the search closes in on each near miss now; a band under 0.02 m/s could still be missed. Water that never landed was moved to the ground, and a foot could hang far above it: both are refused.
  Shallow water at the foot counted as dry. The surveyed strip could be cut by the edge of what had been fetched, and an old survey was kept when the plan had moved. A hole in a tagged area was filled by its own outline. A stretch that is hidden could still be heard, and a fall twice. On a gentle slope above the edge the clock began too early.
## Light copies that mirror like their bodies, and know their parts · 25 December 2026

- **Every car, bus and scooter: `mid.glb.bin` and `far.glb.bin` are new, with the same number of triangles** (a few far copies have up to 500 more). In a mirrored street a copy looked crumpled. Its directions were off by a degree only, but each triangle by its own. That jump from one triangle
  to the next is measured now, and `far.py` prints it. Three things brought it down, and none costs anything when a copy is drawn: a direction on paint and glass counts up to twelve times more than elsewhere, so tyres and plain plastic give up
  triangles for them; corners take the body's direction at 400,000 places instead of 80,000; and they are split where the body has a crease, not where two thinned triangles meet at an angle. `tools/vehicles/README.md` has the rest.
- **Wheels, hubs and doors have their names in light copies too**, and windows that are apart in the body stay apart (`tools/vehicles/parts.py`). `wreck.gd` had taken wheels for body and two windows for one. It also reads a car that builds on another now, such as a taxi,
  and how far the metal of the whole car reaches, for a bull bar is too thin for a copy. Lamps are kept on far copies, so that a wreck knows which are out. The first blow to a car takes some 20 ms to learn it, 48 for a bus.
- A blast that says where it went off (`from`, as `lands.gd` does) takes the panes that face that place. Seen from where it met the car, hardly any did.
- `tests/anka_wrecks.gd` lets a front wheel go back 0.21 m instead of 0.20: the whole body of the Defender says 0.192, and a light copy is a centimetre off.
- Where the body's own paint wavers, as at some tails, the copy wavers with it. `tests/assets.gd` allows the `mid` of a car less than half the error that it did.
## No ball of light on the horizon · 25 December 2026

- The shore of a lake 900 m off, seen level, made one pixel without a value, and glow made a white ball of it as large as a car's window. At the edge of a sliver the picture asks at a point beside it that has no place in the world. `finite.gdshaderinc` has the guard, `anka_finite(at)`, and `anka_bounded()` for sizes that come from neighbours. Shores, still water, the sea and
  seams use it now. Paving had one of its own. Whoever writes a shader for something long and flat takes it as well.
- `tests/anka_finite_views.gd` counts pixels without a value in pictures kept in floats, over water, shores, seams and every vehicle. It needs a renderer and says itself what it does not find. The suite, which has none, reads the words instead: `tests/shader_places.py`.

## Far copies keep their mirrors · 25 December 2026

- The far copies of the Defender and the VW Transporter had lost outside mirrors, that of the Theon S a grip, and six cars ended 25 to 35 mm short on one side. `far.py` now gives the outermost 8 cm the same weight on both sides as in front and behind. The nine and the Porsche are made anew.
- `tests/assets.gd` holds each copy to its body on the left and on the right, each side for itself: 11 mm for `mid`, 22 for `far`. That is a pixel at 10 m and half a pixel at 40 m, where they begin.

## A swell that bends, and bridges without a layer · 25 December 2026

- `tools/landscape/swell.py`, `water/sea.gd`: waves turn towards a coast, close up where it gets shallow and go round rocks. The tool solves how late a crest comes to each place over the surveyed bed (first arrival, linear waves of one period), and the sea draws its waves and its breakers after it.
  Until now they were plane waves, and along a coast that the swell met aslant the surf stood across the shore in stripes. A place without the data keeps plane waves.
- The sea of every place looks a little different: each crest breaks at once and thins out behind, the greatest of the three waves runs the way that `blow` was given (it ran 22 degrees beside it), and waves keep their beat. Their speed had been read from the depth
  at each point and multiplied by the clock, so that over a sloping bed they crowded together, the more the longer one played.
- `tools/streets/town.py`: in open country a bridge whose `layer` the map forgot stays a bridge, unless another road passes below it. It became one road with those before and after it, and the ground was filled up below it. Two bridges in Big Sur had stood on such a dam for days.
  Where only a path passes below a road's bridge, the path ends there and the road goes on. Until now such a bridge was left out, with or without a `layer`.
- Known from nine stretches of Big Sur. `tests/swell.py` holds the tool against Snell's law on a beach on either side of the sea, a shelf, a rock, a wall, deep water and nine roads cut in two or three, `tests/anka_swell.gd`, `tests/road.py` and `tests/anka_onward.gd` what the engine reads, `tests/country.py` the bridge. `tests/anka_sea_views.gd` needs a
  graphics chip and looks from above at which way the foam lies.
- A review found eight things. Each stretch had reckoned its swell by itself, so crests jumped at the line between two. Waves had run
  through dry land as through shallow water. At the edge of a survey that is shallow, a way a hair off an axis had changed everything: beside the swell the bed is now taken to go on as it is. The mean around a point lay a metre beside it, seconds were written too coarsely for crests far over a
  shelf, a broken file could end in a script error, and a road with another one below its bridge was left out, which had been there before. The test from above did not try the shader it was given.
- A second look held the repairs. Each stretch had taken over the waves of the one before it, which only moved the jumps: a stretch that already had an answer could not learn from the next one, numbers filled in behind a wall counted as waves, and on a road that turns they came from the wrong side.
  All stretches are one sea now. Each is solved again with what its neighbours have found until nowhere anything comes earlier, so it does not matter where a sea is cut, and `tests/swell.py` compares three pieces with one whole. Along the line between two the pictures reach equally far, since the sea is drawn beyond them as at their edge.
  Nine stretches of Big Sur take a quarter of a minute, and along all eight lines both sides are the same. It also found that a bridge over a road drawn in two parts was still lost, that a bridge of which the map has one point broke the tool, that half a column passed for a number, and that old waves stayed when the water was gone.
- Known and left: the swell comes in through one side of the survey, and at 45 degrees that becomes another side. Where a stretch's edge towards the swell is shallow the two give different times. It is one way for a whole place, so nothing jumps.
- Not there: waves that gather behind a shoal or are thrown back by a cliff, higher breakers on a headland than in a bay, and any change of the sound, which had its own reckoning of how open a shore is.
- Stays out: the way, length and height of a place's swell.
## Huts of palm leaf, and loungers of wood · 25 December 2026

- **Changes whoever has a `parasol` with `thatch`:** it is a hut now, 3 m across and 3.5 m high on a thick post, a steep cone in four tiers with ragged hems, after a photograph of a beach in Ocean Park. `high` is its tip and `drop` the height of the roof. some 650 triangles, where it had some 80.
- `lounger` takes `"slats": true`: bars of wood in place of cushions, 656 triangles.
## Folds that mirror as folds · 25 December 2026

- `pack.write` has `mirrors`, the finishes whose reflections somebody looks at. Thinning took the narrow triangles beside a fold first and reached across it with large ones, so shoulders and shelves mirrored in shards, whatever the shape was. Now every corner beside a fold stays.
- A recipe that does not name any gets what it got before. **VF 9 and VF 8 are made anew with it**, their shape is as it was. Rolled edges and paint in the dark get no more than before, so the VF 9 has 134,000 triangles instead of 139,000. The VF 8, whose tail
  is all folds, has 163,000 instead of 135,000.
- **The Limo Green and its taxi have calmer doors and tails.** The hull went through every traced line and mirrored what each was off by, and had a soft ridge down the middle of the car. Its `shape.py` says how stiff doors and ends are now.
- **The Kia Morning, the Hyundai Grand i10 and the Minio Green with its taxi likewise.** 100,000 triangles instead of 93,000, 112,000 instead of 97,000 and 87,000 instead of 92,000. The Minio is 15 mm shorter, nearer to its published length.
- **The VF 6 has a new tail.** Its outline from the side had been taken for the middle of the car though it shows the corner. It is up to 5 cm different, its worst miss in that photograph is 17 mm instead of 42, and it mirrors evenly. 148,000
  triangles instead of 170,000. Its recipe can be built again: `Creased` broke every class derived from it that had heights of its own.

## Bridges from bank to bank · 25 December 2026

- `tools/streets/crossings.py`: a bridge that the map ends over the slope below its bank is made longer along the road, up to 25 m, until the ground is a road again. Its height came from that slope, and the road dived 2 to 5 m at its end and climbed out again. It shows in `lines` and `move` of the corrections.
  Where a side road joins before the bank it stays as it is, and the tool says so. A deck meets the road before it and after it at their height, and nowhere does a road follow the ground down a slope between the two.
- Known from five of eleven bridges in Big Sur. Buck Creek was 69 m long on the map and is 80 m now, which is what the national inventory says, and two maps that both have it give it the same height within a centimetre. `tests/road.py` builds one that is too short at both ends, drawn either way, with and without a side road.
- `tools/streets/profile.py`: a ruler down a whole road that was built. It names what is missing and where it rises more than 15% over eight metres, and ends with 1. In an earlier build of one stretch of Big Sur it finds a bridge that had been left out and slopes of 21% and 24% at two bridges, on all nine as they are now nothing over 13.4%.
  It also asks whether the lanes lead from one line to the next. The first bridges made longer had cut the road beside them in two: where a drive joins, its new line had two points in one place, and the piece of no length between them counted as the end of the map. All looked right, and a car that drove itself stopped at the line.
- `tools/streets/town.py`: two points in one place are one, and never end a road.

## School grounds keep their trees where a place plants its own streets · 26 December 2026

- `Dress.green_grounds(sheet)` plants what stands on the grounds of schools and the like. The engine's `green()` calls it first, as before: nine dressings of the test towns come out the same to the byte. A place with a `green()` of its own had courts with empty edgings, and calls it now. Kinds of the pack that the place's plants do not have are passed over there, and with none left no tree is
  set: name some in `plants.street.kinds` or in the ground's `trees.kinds`.

## A suite that ends in time · 26 December 2026

- The suite has a sixth part, `copies`: the cases for light copies took seven minutes behind everything else in `things`, and GitHub ended the whole run after fifteen. `far.main` takes `fine`, a share of the points that a vehicle is asked at, and the made-up shapes there use a tenth. Vehicles are made as before.
- **All light copies are cast by one build of the tool**, so that no two cars are thinned by different rules.
- **A windscreen is told from a glass roof by the area of its triangles**, no longer by counting corners. The Volvo's new copy would have had none. The Vios's rear window, which had counted as a roof, breaks into crumbs now as a rear window does.

## Palms with air in them from a street away · 26 December 2026

- From some 30 m a leaf of the coconut and the royal palm was a picture on panes, which closed to a blade like a banana's. It is a rib with 20 pairs of single leaflets now (`comb`). The near form is unchanged. The simple coconut has 1,490 triangles instead of 578, the royal palm 1,074 instead of 466.
- A lagoon's `shelf` may break off: the bed keeps its edge, and the water shows two colours there.
## Arches in a row, and rock that is no wood · 26 December 2026

- `tools/streets/bridge.py`: `arch` may be a list, and one of them with `half` a half arch, which springs from its lower end and is closed at the other. `deck.arched` curves the beams between their columns, `piers` are pairs of walls with a panel, ties and a plinth, `struts` and `strut` say where ribs are tied and how. The fifteen bridges of Big Sur that were there before come out as they were, byte for byte.
- `tools/landscape/crags.py`: the USGS sheet of how high plants stand counts from a smoothed ground, which cuts off the tip of a crag, and a bare rock of 25 m bore trees of 14. Rock is what the surface of the same laser shows bare and what juts out of the ground around it as far as the tree is said to be high. Some surveys give that surface at the tops of trees, an older one at half their height, so the tool measures that first, for each survey by itself. `tools/measuring/ground.py` therefore keeps in `source` which survey each point is from. `onward.py` plans the sheet of that surface as `tops.json`, if the same survey has one. Run it before `growth.py`.
- `tools/streets/town.py`: in open country a road goes on over its bridge where a drive or a track passes below, as it did over a path. Until now the bridge was left out, and Highway 1 had a gap of 178 m at Big Creek. `profile.py` said so at once. What forks right below the deck is seen as well, and one-way drives that would lead only to the cut go with it.
- Known from Big Creek Bridge of 1938 in Big Sur: two whole arches between two halves. The drawing its engineer published in 1939 and the laser survey of 2016 lie within 0.3 m of one another, the ribs fit the points within 0.08 m. `tests/country.py` builds such a row over two invented gorges, a needle of rock on two coasts, and a track and a drive below a bridge.
- A review found eight things. A first `crags.py` asked only whether the surface lies on the ground, and took a tree on a steep slope for rock; beside that, one older survey runs metres too low over whole wooded slopes, which nobody would have seen in the stretch it was made for. The surface could come from another year than the plants.
  Drives that fork right below a bridge climbed over it, which had been there before, and one-way drives led to where a way was cut and nowhere on. A single pair of columns hung below its beams, two supports in one place broke them, a column between two halves missed both, and a whole arch with its highest place near an end passed for half of one. Each has its test.
- A second review found five more. A fork whose arm crosses below the deck twice climbed over it. One-way streets, cycle lanes and private drives counted as ways out for cars, so what was cut could still trap them. A sheet that was no longer planned stayed there and was used, and holes of one year were filled with the surface of another. Half an arch was guessed from its shape, and is now said in the plan.
- `tools/polyhaven.py`: the packed picture of `gravel_road` is published without any roughness, and every track in Big Sur shone like glass. The tool looks for that now and puts in the roughness that is published beside it. Both are pinned. Fetch the surface again with `get` to have it.
- Stays out: the measures of a bridge, and where a survey has its sheets.

## Vehicle geometry and traffic lights on the Hanoi branch

Atum World gained a float32 mesh cleanup, a check across 104 vehicle files, and recovery of missing
lamp surfaces on distance copies. Removed 4,538 collapsed triangles and 8,977 unused corners. Restored
27 missing finishes and four missing halves of pairs without increasing the triangle count.
Shared lamps now keep their running colour between flashes. The renderer distinguishes a dedicated
stop lamp from a combined one and keeps secondary paint slots on Compatibility. See the vehicle READMEs
for costs, limits and fixed views.

## VF 7 benchmark · 26 December 2026

Atum World gained wheel and steering clearance calculations, checks for distinct panel cuts and a depth
sampler for exported meshes. Paint and glazing take per-finish settings with unchanged defaults.
The VF 7 uses these tools for a fresh build from the photo measurements, with an undertray, wheel liners,
an open panoramic roof, revised lamps and wheel details. Other vehicles retain their existing assets.
The VF 7 also checks the height step along both bonnet shoulders and softens the glass reflections.

## VF 7 glass, paint and tyres · 27 December 2026

Refitted the panoramic pane using estimated cross sections, joined the windscreen corners to the rails,
and turned all four tyre sidewalls outwards before baking. The vehicle packer can now preserve agreeing
normals on narrow triangles. Only the VF 7 opts in. The export tests cover all three surfaces and the seals.

## Vehicle build stages and VF 7 rear quarter · 27 December 2026

Atum World gained an offline editor for two-axle proportion studies, a shared build runner, input and
output checks for incremental builds, a lighting cache and an orthographic reflection test. The
[workflow](tools/vehicles/PIPELINE.md) covers measured cars, traffic and limits. An invented delivery van
tests the profile path independently. Only the VF 7 uses the measured runner in production.

The VF 7 rear corner now follows the photographed outline within 13 mm at the lamp and 7 mm by the glass.
The peak local change along the bonnet creases dropped from 1.126° to 0.254°. The four mesh files grew
by 325,664 bytes. Both traffic copies stay within budget. The front bumper and aerial still need
better measurements. The rest of the fleet retains its current recipes.

## Vehicle inspection and VF 7 bodywork · 27 December 2026

Atum World gained a fit stage before lighting, a measured inspection plan, a read-only wheel check,
an offline viewer for contour reports and a shared transform for fitted sections and their normals.
The VF 7 uses those tools for its bumpers, rear lamps and roof aerial. The 90th percentile error in
the same 660 contour samples fell from 16.8 to 10.7 mm. No other vehicle was rebuilt.
See the [protocol](tools/vehicles/PIPELINE.md) and [measured limits](recipes/cars/vinfast_vf7/README.md).

## VF 7 windscreen, bonnet and glass transmission · 27 December 2026

Atum World gained a [procedure for fitting adjoining panels](tools/vehicles/PIPELINE.md)
and VF 7 tests for the roof seal, bonnet heights, moving wipers and cabin daylight.
The largest errors along the windscreen and bonnet in the side view fell from 27.1 and
25.1 mm to 8.9 and 7.5 mm. The same 660 samples gave a 90th percentile of 8.8 mm.
Only the VF 7 changed. The [recipe](recipes/cars/vinfast_vf7/README.md) records where the
fit got worse and the cost of preserving the bonnet reflections.

## VF 7 surface continuity · 28 December 2026

Atum World gained [checks for moving reflections](tools/vehicles/PIPELINE.md) along
creases, on broad door surfaces, over steep joins and up curved glass. The VF 7 now
keeps the door highlights through mesh reduction, shares a rounded section between
bonnet and wing, and carries a more even bow up to the windscreen header. The four
meshes use 2.1% fewer bytes. Changes to geometry are confined to this car.
The [recipe](recipes/cars/vinfast_vf7/README.md) records the limits and tradeoffs.

## Shared fleet on the road · 29 December 2026

The [vehicle pipeline](tools/vehicles/PIPELINE.md) now builds related vehicles in dependency
order, stages the results in a separate directory and measures the tyres over a complete turn.
It checks assembled variants and both traffic meshes before reusing a build. The [fleet list](recipes/fleet.json)
records paired exports, lighting overrides and the existing attributed cars to refit.

Occupied cars can show a driver from the street and hide them from the driving camera. A detailed
cabin uses its own wheel and seats. Linear mipmaps on shop lettering and the seated cast prevent
invalid colour samples from spreading through reflections and glow on Vulkan llvmpipe.

The packed checks now include plate fit through the game's alternative formats, contact at both
traffic distances and steering clearance through the body. On the earlier 33 vehicles, 31 of 118
tyres failed the rolling check. At the middle and far distances 76 and 102 tyres respectively moved
by over 1.5 mm. Eight of 26 vehicles with plate housings had a body surface too close to the writing
and 21 lacked close support in one or more formats. These counts overlap. Nine vehicles also had
21 unintended lamp finishes on the middle-distance tyres. The reducer now ignores absent votes.
The audit checks for an unexpected wheel light even if the actual lamp is still present.

On 30 December all 33 installed models passed the same audit. The 118 tyres had
a maximum rolling radius error of 1.067 mm. Contact moved by at most 1.463 mm
at middle distance and 1.367 mm at far distance, with no stray lamps on wheels.
All 26 four-wheel models cleared the 179 sampled poses. The smallest margin
was 1.956 mm on the VW T1. Packed meshes including cabins increased from
174,093,268 to 189,957,676 bytes across the fleet. The middle and far copies
together fell from 22,281,332 to 21,856,068 bytes.

Check the VF 6 outer brake lights separately from the centre lamp. Inspect
the Defender roof rack at far distance and the narrow edge difference on
the Porsche 930. The contact and clearance tests do not judge these details.

The shared recipe helpers also replace a bus builder's import of another car. The comparison produced identical body and sheet
bytes before adjusting the bus itself.
## Shore, grounds and street detail · 30 December 2026

Shared with Atum World. Reuse the shoreline rail, supported entrance, traced elevation
courses, garden gates and lamps, planting groups and close visitor selection in another
place by supplying its own data. The camera utilities preserve roll and can reject
mismatched captures. See the module guides under tools and addons/anka_world.
The wardrobe readers come from the existing people draft. Private outfits stay external.

Tested the rail and frontage fixtures, coordinate checks and fallback figures. A full
game comparison at both quality settings and performance on player hardware remain
open at this checkpoint. Keep the map outline and the underlying source licences intact.
## A road below a roof of stone, and a girder one looks under · 26 December 2026

- `tools/streets/gallery.py`: rock sheds and avalanche galleries, which stand wherever a road runs below a face that keeps falling, from California to the Alps, Norway and Japan. Open between pillars on one side, closed on the other, a roof with earth on it, and a
  wall across each end that climbs in steps, with a gate. Its end walls can be laid stone by stone in several finishes, with a fan of stones over the gate, for walls whose stones are too large and too different for a picture that repeats.
  It writes what `bridge.py` writes, so a game draws it and stops at its railings without a new line. The streets below it stay as the map and the ground give them.
- `tools/landscape/growth.py`: `galleries` keeps plants off such roofs, which a laser takes for a wood of 12 metres.
- `tools/streets/bridge.py`: `deck.box`, one hollow girder that is deepest over its piers, as most long bridges since 1970 have, `rail.bars` with `pipe`, a railing one looks through, and `finishes` for a bridge that is newer or darker than the others.
- `tools/measuring/ground.py`: `moved` takes earth away that is gone since the survey: a road built anew above a landslide, with the slope cut above it. It is said once in the style of a road, and `onward.py` hands it to the stretches it touches. Highway 1 at Paul's Slide has such a new line since 2024, and on the
  ground of 2018 it climbed 35 m in 100. `profile.py` found it.
- `tools/streets/town.py`: a road that begins with two points in one place lost its joint, and with it the way on. Highway 1 ended for cars at Prewitt Creek, a centimetre from its bridge. The rule for such points knew every pair but the first.
  All streets agree now on which of two such points stays, the one that others join.
- `scanned.gd`: `surface(..., larger)` draws a scan at so many times its true size, for a stand-in. Two tints brighter than white were one and the same surface, because the name of a colour ends at white.
- Known from the shed at Rain Rocks and Pitkins Curve Bridge on Highway 1 in Big Sur: roof, every step of both end walls, and the line, height and parapets of the bridge are off two laser surveys to about 0.1 m. What the roof hides comes from drawings' numbers and photographs.
- `tests/country.py` builds two galleries that share nothing but their maker, open to the left and to the right, uphill and downhill, and a girder. It stands in them, beside, below and above, looks all around, and asks of the first thing on every line of sight whether it shows its
  face. That found stones laid inside out in the first minute. It also asks for daylight on the open side alone, a whole roof, a free road, and stones that cover their wall once.
- `onward.py`: `hills` plans a sheet of far hills for every stretch where the last one ends, and `onward/road.gd` finds it in the stretch's folder. The next sheet is read on another thread while one drives, drawn where nobody sees it, and shown once it is whole. The one sheet around Bixby Creek ended
  24 km further south: from McWay Falls on the hills had an edge, and at Paul's Slide, where the road goes from one stretch to the next right at a corner, one looked through a hole in the mountain at the sea. `far.py` said in its first line how far it reaches, and nobody had asked.
- `onward.py`: a stretch that a road enters on one side and leaves round a corner now draws the outer side of that bend as well. `beside` counts across the way out, so nobody drew it, and in six of fifteen stretches in Big Sur the fine ground ended 32 to 96 m from the road, with coarse hills or
  nothing beyond. The maps knew some 600 m more all the time, so no map, model or photograph changes.
- `profile.py` looks for the nearest lane within 12 m of the map's line, and not for any within 8: photographs move a road further than that, and it said that no way led through Lucia.
- A review found thirteen things, eleven of them by running it. Whoever turned back while hills were on their way got the wrong ones. The first cure for doubled points moved the fault to the second point. Ground on the outer side of a bend was taken before later stretches had theirs, which stopped a road that comes
  back along itself. A cut was planned by the ends of its line, so one right across a stretch was forgotten. The last stretch could reach beyond all hills, one bad sheet left a road without any, a girder could not stand on columns and hung a centimetre below its slab, a road that turns back above itself was
  dug by whichever arm came first, `profile.py` took another road beside it for the road, a roof in a tight bend left holes for bushes, and two tests could not fail. Each has its test, and the old code fails them.
- A second review found six more, most of them in the first repairs. A point just at the edge of a new bed belonged to it or to its slope as rounding had it. A ban on turning and a traffic light were lost with the point of a pair that went, and of
  three points in one place the wrong one could stay. A lane six metres beside the road still passed for it: `profile.py` now follows the nearest lane, its other side and what touches them. A girder was drawn every 1.5 m and missed its own deepest place, so that columns
  ended 4 to 6 cm below it. A sheet of hills with an odd frame broke the script instead of giving way. Each has its test, and the old code fails them. Nobody has read these last repairs a third time.
- Stays out: the measures of a shed, the colours of its stone.

## Shops, inns and villas up a hill · 26 December 2026

- `tools/houses/scattered.py` works without a street map: `outlines`, `ground` as a grid of heights, and the `streets` that houses look at. A game that has its hills and its road already needs nothing else to get the true houses beside them.
- `wings`: an outline whose walls run two ways is cut where it bends, and each piece measured in its own frame (`massing.wings`). A motel with two wings had been 29 boxes in steps with a roof each, and is now two houses with one long roof each.
- `roofs` in a plan says how steep a roof can be where this is, and how low its eaves. `most` and the nearest nine tenths of the points decide about tall houses with shafts and machines on the roof, instead of all of them.
- `tools/fronts`: `"fewer": true` fills a wall that is too short for its whole pattern with the beginning of that. Such walls stood blind, and nobody knew why some shops had no window.
- Nothing changes for a place that says none of these words, but for one: houses that were refused for a few far points are now measured.
- Known from 183 outlines on the hill side of Pacific Coast Highway in Malibu, 202 houses once those that bend are cut: a survey knows the roof of 191, half of them within 0.54 m.
- A review held this back. A wing took the name of another house and pushed it out, half of an outline that touches itself was lost without a word, and a guessed roof could be steeper than `roofs` allows. The first two stop now and say which house it is. A second look found the same roof too steep over a round house, and lines of two points that nobody named. Each has its test.
- `tests/lone_houses.py`: the wooded hill once more without a map, a tower with a shaft and one of boughs, an inn that bends, turned and drawn backwards, four outlines that do not, a steep gable in a country without, and walls of five lengths.
- Stays out: the outlines, the rules of which house looks like what, and what had to go from the older game to make room.

## Trees out of laser points · 26 December 2026

`tools/measuring/canopy.py` measures how high plants stand from the points of a survey themselves, a metre a cell, each echo from the ground right below it. The ready-made 2 m sheet of Malibu had trees of
twenty metres all along the foot of the bluff, where there is only earth. Four kilometres of coast take two and a half minutes and leave 6 MB.

`tools/landscape/growth.py` reads it and knows more rules for kinds: `slender` for palms and narrow cypresses, `below`, `share` for kinds that nothing tells apart, `keeps` for those whose breadth and green are their own.
`closed` finds trees along a hedge or in a wood where none is the highest, `walls` keeps crowns out of houses, `cliff` says from where on a height is rock. Without `scrub` only trees are written. `asphalt`
measures how much light the crowns reflect by the lanes and the deepest shadows of the same photograph: in Malibu half as much as it shows. None of these words, nothing changes. `tools/landscape/ways.py` can write a map folder for a place that has none (`drawn()`).

`tools/planting/grow.py`: a fan palm may wear a `skirt` of dead leaves. A bough that would leave the crown at once is left out: it stood as a tuft on the bare stem of every broad tree. **Trees grown again
lose that tuft**; those already grown stay as they are.

`tests/laser_trees.py` invents the echoes of two places, a bluff and a park on the other half of the earth, and finds each palm, cypress, hedge and lone tree again. Two squares of a survey agree with one that holds both,
also about an echo right between two cells. A wood is filled to its end, however large. A crown far broader than high whose top is flat still passes for several trees. `growth.gd` tells how far its trees reach (`span()`).

## Leaves that flashed · 26 December 2026

- Now and then one pixel at the rim of a far leaf was many times brighter than anything around, and bloom made a disc of green light of it. `planting/leaf`, `planting/stem`, `vegetation/plant`, `vegetation/cover` and `environment/foliage.gdshaderinc` now clamp what the corners of a card bring. Nothing else changes.
  **A shader of your own that draws leaves on cards and multiplies what its corners bring needs the same.** `anka_foliage_light()` clamps `crown` by itself.
- `lab/flashes.gd` counts such moments. In Malibu, whose own bushes had the fault worst: 5 in 360 moments at six places, up to 102 of 255 steps bright, and none in 660 afterwards, with trees of the engine in sight.
- `tests/anka_slivers_views.gd` needs a screen: 60,000 cards smaller than a pixel. The former leaves were up to four times as bright as the same leaves in the open, 15 pixels of them, and are not any more. The kits had no such pixel before either; their clamp is a precaution. `tests/anka_flashes.gd` needs none.

## Lit shops · 26 December 2026

- `fronts/glow.gd`: lit windows of `fronts` throw light on the street, a lamp without a shadow behind each lit pane near the ground and the eye. It works out in the script which rooms the shaders draw lit. With 64 to 118 lamps burning a frame of 1280 × 720 takes 0.2 to 0.8 ms more on an M2 (about 17 to 20 ms without), and a section that comes
  into reach 5.5 ms at the most, once. Off until a place asks.
- `signs_sight` in the styles: how far a name over a shop is read, for `signs`. 40 m as before without it. Looking for another name goes on longer now where there are many, so a place that has `signs` in its styles **may hang other names when its records are made again**. None on this branch does.
- `tests/fronts.py` hangs names along an invented road; `tests/anka_fronts.gd` has the lamps of a brick row and a glass block; `tests/anka_glow_views.gd` needs a screen and compares lamps with panes, of homes, shops and houses with dark storeys: 422 of 426 agree, and on the whole panes show 0.96 to 1.07 of what the lamps are given.
- A review found what the first tests had not: shops on a slope beside a lower house had no lamp, storeys that are dark from end to end had theirs, lamps stood before glass that is set back, and new ones were made all day after the first night. Each has its test now. Asking the wider test showed homes with one lamp under the ceiling at 2.7 times their brightness.
- Stays out: the names and styles of a place. `architecture/window_light.gd` goes on for buildings with windows of their own.

## Yards along a street · 26 December 2026

- `tools/streets/yards.py` turns yards that were sketched over an aerial photograph into a plan for `lot.py`: it takes the houses, the hill and the trees out of them, leads their entrances down to the road, sets a low wall where a yard was dug into the hill, and keeps only the stalls in which a car has room.
- `lot.py`: stalls that lie along the road (`across`), areas with `holes`, a number for `tone`. A needle of a triangle that turns over on a bend is left out instead of refusing the whole ground. A plan that says none of it gives the same ground, but for a needle turned over by less than 2 mm, which used to be drawn from below; the car park of Malibu comes out byte for byte.
- `lot.gd` draws ground that is longer than 250 m in squares, since a drawing distance counts from the middle, and stays quick with many yards. Their nodes are named `ground_asphalt`, `ground_asphalt_1` and so on; shorter ground is one node as before. `lot.gdshader` lays its scan into upright faces: **kerbs no longer show streaks**.
- `tests/yards.py`, two unlike streets. `tests/anka_lot.gd`, nine yards along two kilometres.
- `lot.gd` finds the outlines near a point by a grid: `height` beside every yard and `walks` or `drives` cost the same for one yard and for a hundred.
- Stays out: which yards there are and what they are paved with.

## The real surface of a road · 26 December 2026

- `tools/streets/worn.py` reads the surface of one road off an aerial photograph: patches, trenches, oil, tyre marks, lids, dark lanes and light shoulders. It takes out cars, shadows, cones and paint, reads on in the shade where it can, moves the photograph
  under the painted lines, fills what was hidden from the same lane elsewhere, and says how much was seen. 2.7 km at 0.1 m a pixel are 0.5 MB and take 8 seconds once the photograph is there.
- `streets/worn.gd` and `streets/worn.gdshaderinc` give it to any road shader; `streets/worn_road.gdshader` is one that is ready. Beyond the photograph the road goes on as its mirror image.
- `streets/letters.json`: the letters that American roads are painted with, as strokes.
- `tools/measuring/aerial.py` no longer refuses an area for the hair between two sheets that lie edge to edge. Whatever leaves a pixel without a known neighbour is still a gap, straight or aslant.
- A photograph in which the plan's lines or a road in the light cannot be found is refused, and what the sideways shift brings in from beyond the photograph does not count as seen.
- `tests/worn.py`, two invented roads. `tests/anka_worn.gd`; with `-- screen` it holds the shader to the same numbers.
- `planting/grove.gd` and `thicket.gd` take `"scene_fog": true`: far plants then stand in the fog of the scene's `Environment` (`far_fogged.gdshader`). Without it nothing changes. A place that uses that fog and does not say so has far trees without any haze.
- `lot.gdshaderinc` looks as before unless `LOT_WORN` is defined.
- Stays out: which photograph, and how light asphalt is in a place's own light.

## Traffic lights and street lamps · 27 December 2026

- `streets/signals.gd`: masts with arms, heads, street lamps, walk signs and push buttons, set up from rows or for the crossings of a `town.gd` network. Sizes come from `streets/signal_standards.json`: Caltrans' Standard Plans, and a plain post for places without one of their own.
- `streets/signal_clock.gd`: one set of lights with a button. Times follow from the speed, the width and the slope of the road. `must_stop` says whether a driver can still stop, and never lets one through at red who can. A driver who has begun to stop goes on stopping. `held` keeps all at red while somebody is on the road.
- `streets/signal_lens.gdshader` draws every lens of a place in one go and keeps lit ones at least 1.5 pixels wide.
- `streets/traffic.gd` tells what a crossing shows (`light`).
- `props/street_lamp.gd`: the arm can be had by itself (`reach_out`).
- `roadside/lamps.gd`, `pool.gdshader` and `star.gdshader` are taken unchanged from draft #26: light of many street lamps for the price of a few.
- `beacons` and `warns` on a mast: amber lamps that blink and the sign with a walker, where a road warns and does not stop.
- `tools/people/stand.py` takes `walk`: recorded steps out of the stance and back into it, kept with the way that they go. Six of `assets/people/lookout` can walk now, with Rocketbox's own steps. Meshes and pictures are the same bytes as before.
- `people/walking.gd`: somebody who goes along a path. The foot that carries them slides 4 to 8 % of the way. `standing.gdshader` leads from one motion over into another.
- `people/crossers.gd`: people who come along the pavement, press the button, wait, cross and go their way, and who do not step before a car that can no longer stop. They keep right on the pavement, go round no car that stands on the stripes but wait for it, and go round whoever stands in it on the road. A car that stands across it sends them back, a light that never comes sends them home, whoever is watched at the end of their way strolls back, `prepare()` does what takes long while the game loads, and `open` keeps their lines clear of masts.
- `tools/measuring/shadow.py`: how high something is, from its shadow on an aerial photograph of a known day.
- `tests/anka_signals.gd`, `tests/anka_crossers.gd`, `tests/shadow.py`: each repair of the review was taken out once to see that they notice, the kept decision of a braking driver among them.

## Kerbs · 27 December 2026

- `streets/kerb.gd`, `kerb.gdshader`: gutter, kerb and pavement along a line, lowered where one drives in and where people cross, with the bumps that a foot can feel, and painted with as much paint as is left. `height` says what one stands on. Sizes come from `streets/kerb_standards.json`: Caltrans' type A2-6 with its driveway.
- `tools/streets/kerbs.py` reads both off an aerial photograph: a person marks the runs on straightened sheets, the tool finds their ends, measures the paint against the freshest on that road and names what it cannot find.
- `tests/anka_kerb.gd`: a highway's kerb on a bend and a low granite edge without a gutter. `tests/kerbs.py`: two invented roads. `tests/invented_road.py` holds what draws those, for this test and for `tests/worn.py`.
- Stays out: which kerbs a real road has. `town.gd` keeps its own pavements, whose corners this does not do.

Review correction. The end of a run is closed along its real section, with the gutter, the slope of the face and the ramp of a lowered end, where a straight board stood out over the gutter. Bumps end with a narrow pavement. The paint reader compares colours
at the same spot, takes no neighbour of another colour for the run it was asked about, leaves out what lies behind a gap of more than 0.35 m and mostly beyond the mark, and says so where two marks lie over each other or one within another.

## Hedges and front walls · 27 December 2026

- `tools/houses/bounds.py` follows walls and hedges along a street, out of the points of a laser survey and a photograph that knows green. A wall is one from end to end, with steps in its top, also where a hedge has grown over it for a while. A hedge has its breadth and height every half metre and its colour. What is
  lower than a tree but round, a car behind a wall, and a garage that no map has are neither. `massing.py` asks it wherever a plan has `edges`.
  **`edges` holds walls only now, and `hedges` the hedges.** Before, both came in pieces of a few metres that were cut wherever a height changed: along Malibu's beach 158 pieces, of which 98 were green boards and many of those the rim of a tree. `massing.edges()` and the style word `edges.hedge` are gone. Ask for `colour`, or clipped hedges
  are missed.
- `planting/hedges.gd` draws them: a body with leaves drawn on it, twigs that break its faces near by, shade, a tone from the photograph. A short one is round. It wears the page of a plant of form `hedge` from `tools/planting/grow.py`, which now also works for a book of nothing but hedges and writes down how long a twig is.
- `planting/leaf.gdshader` takes `whole`, for one long body that changes its form where it is near and not all at once. Nothing else looks different.
- `tools/houses/dress.py` gives no garage to a house with a hedge or a wall across its way out, up to nine metres before it, and no door within three.
- `tools/landscape/growth.py` takes `hedges`: tops that stand in one of those are no trees.
- `tests/bounds.py`, a coast road and a village lane. `tests/anka_hedges.gd`.
- Stays out: which hedges a place has, of which kind they are, and what a walker bumps into.

## Reversing camera · 27 December 2026

- `vehicles/rear_camera.gd`, from Wanderlust: the picture behind a car for its screen, eighteen times a second and only in reverse, mirrored, with lines on the ground that turn with the wheels. For any car: lens, breadth of the way and distance to the rear axle are numbers. `tests/anka_vehicle.gd` checks the lines against the world for a saloon and a high van.
- Costs what one more view of 480 x 320 costs. Lines lie on flat ground. The gear and what is in the way stay with the game.

## First steps in a browser · 27 December 2026

- `smaller.gdshaderinc`, `ANKA_SMALLER(map, uv)`: how small a picture is drawn, also in the simple renderer (Compatibility), which has no `textureQueryLod`. Leaves, far plants and hair cards use it. Before, they were white there. In Forward+ it is the same call as before.
- Car glass leaves `PREMUL_ALPHA_FACTOR` out in the simple renderer, which does not know it.
- **Open:** three ground shaders take 19 to 22 pictures where a browser allows 16. Per-instance numbers run out at 1024 / 16 = 64 things with WebGL 2. Tones of paving are too bright.

## A browser build that looks like the full game · 27 December 2026

- `display/simple.gd` turns every shader of a project for the Compatibility renderer, which takes colours for sRGB and leaves scans undecoded where the full one reckons in light. `Simple.tell` keeps a number per thing without instance uniforms, of which a browser has 64. `display/stack.gd` puts repeating scans into arrays, because a browser has 16 pictures for a surface.
- `onward/later.gd` brings files after the game has begun, the nearest first, from beside the page or from the app itself.
- `tools/play/join.py` and `slim.py` join the many small pieces of a scene and store them no finer than one can see. `tools/play/web` packs the page, serves it, and mends two faults of the renderer: the sun is added after the tone curve, and rows of instances without colour are black.
- The seat, mirrors, people and far trees no longer rely on what only the full renderer can do.
- `tools/play/web/ahead.js` makes shaders while the files travel, from a list that a run of the game wrote. No more freezes when the sun sets or a new thing comes into view.
- `display/panel.gd` leaves the window's size to the page in a browser. On a Retina screen the game had filled only a part of it.
- After a review: `later.gd` fetches again what is refused or falls silent, and `trouble()` tells a game that it should say so. `ahead.js` hands over only what is proven, in the picture it was made for. Seats keep their lighter copies for distance.
- `ahead.js` no longer makes Safari stop. The list carries the mark of each shader, so Godot is not made to wait for the vertex part, the fragment part and the program one after another. What is wanted before its turn is taken over instead of made twice, and the list keeps the order of the last run that wrote it. `waited`, `hurried` and `missed` tell which came too late. A list from before today works, but counts all of its late shaders as before: write it again. If the graphics card forgets everything, the list stays whole. When a program fails, its log also has what the shader's compiler said.

## Trees pulled across the screen, and white cars · 27 December 2026

Two mistakes of Godot 4.7's Compatibility renderer that a player saw in a browser.

- `display/simple.gd` has `pour(many, rows)` for all rows of a MultiMesh at once. With numbers of their own and no colour, the simple renderer left the bits of the first two numbers in the colour's place, and near trees swayed by thousands of metres. `planting/thicket.gd` uses it. The full renderer gets the same rows as before. `tests/anka_browser.gd` refuses scripts of the addon that go around it.
- `tools/play/web/renderer.js` gives corners all four of their CUSTOM0 to CUSTOM3 when they come in bytes or halves. Only the first had arrived, so cars of `vehicles/distant.gd` were white and shrubs of `vegetation/` swayed and were shaded wrongly.
- `interface/away.gd` tells a game in a browser that nobody looks at its page any more. `interface/photo.gd` hands a photograph over as a download there.
- `planting/thicket.gd` lists the squares that it wants when the eye has moved a quarter of one, not in every frame: with 961 of them in reach that was one of the larger costs of a frame at rest.
- `Keys.code(event)` in `interface/keys.gd` is the key itself for a game that has no list yet. A browser calls Shift and 4 "$" and Shift and / "?", so such a game's guide and shortcuts did nothing there.

## Rings on a sunlit road, a grey sky and black poles · 27 December 2026

A player saw rings on the road when driving toward a low sun. Laid beside the full renderer at the player's own window size, a browser had four more faults, all of Godot 4.7's Compatibility renderer.

- `tools/play/web/renderer.js`, **shade:** the step that keeps a surface from shading itself went the wrong way on whatever is stored upside down and drawn from both sides. A road drew rings on itself. It now goes toward the eye.
- **bright:** on a dense screen the world was kept in a picture that holds nothing brighter than white, before the tone curve. The sky near the sun was one flat grey and sunlit things were dull. That picture now has halves. A card that cannot draw into them keeps the old one.
- `Simple.tinted(material)`: a standard material with colours at the corners of a mesh is read as sRGB there, and poles, rails and lamp posts were several times too dark. `props/`, `streets/signals.gd` use it. `Grounding.convert(…, plain)` makes the copy, without the field.
- `Simple.shade(material)`: a soft dark print, such as the shade under a car, was mixed as the screen shows it: too dark, too wide and violet.
- `tools/play/web/publish.mjs` lays a page out so that a new one never disturbs somebody who plays the old one: every version has a folder of its own, and equal files take their room once. A version goes only 30 days after it was replaced (`--days`), since nobody can know who still has it open. `later.gd` asks `window.atumParts` where its files are.
- `later.gd` has `bring(folder, then)`: a whole folder that comes as one parcel (`tools/play/parcel.gd`) and then lies where it always was. For whatever is far off when somebody starts, such as people on a beach.
- `interface/keep.gd` has `all(slots)`, every save that can be read with the newest first, for a game that finds out only when it tries whether a place is still there, and `aside(save)`, which keeps one that the game cannot go on with while it goes on saving. Saves now know when they were made to the millionth of a second. `foreign` reads files from before a game used it, and `Keep.stored_var` those of Godot's `store_var`.

**Upgrading:** shaders have changed, so write the list for `ahead.js` again.

## A shorter start in a browser · 27 December 2026

- `tools/play/web/courier.js` fetches in a worker. A game that fetches by itself gets nothing while it sets itself up, which is ten seconds in Malibu. How much has come is told five times a second, beginning with the first bytes. `onward/later.gd` uses it if the page has it, and `hurry()` begins with what was asked for before the next frame.
- `dressing/lighter.gd` keeps the lighter copies of a model's meshes in a file beside it, and `lighter_files.gd` writes them. `Bodywork.read` finds them by itself and makes them as before where there is none or the model has changed.
- `Gathering.set_down(…, gently)` and `Crossers.prepare(gently)` bring one party or person in each frame, for people who arrive while somebody plays. Without it everything is as before.
- `Simple.image_of(texture)` returns the picture that a script gave to a texture, if it kept it there, instead of reading it back from the graphics card.

Before this landed, a review found and these tests now hold: a yesterday's save by hand that came before today's reserve; a file replaced while it is being sent (`serve.mjs`); a graphics card that samples halves less often (`renderer.js` then leaves all as it is); a damaged file of lighter copies, which took the mesh with it; a parcel without its folder and an answer that is not 200, both taken for success; and downloads that went on after their loader was gone.

## A game that arrives over a bad line, and a ceiling with a shape · 27 December 2026

- `tools/play/web/steady.js` with `pack.mjs`: the large files of a page come in pieces, and a piece that breaks off or falls silent goes on where it stopped. Before, one break while loading left the player with an error and no game. The page says that it is trying again.
- The Model Y's lining under the windscreen's edge reflected 0.15 % of the light, less than any real black. It has 2.5 % now, as black plastic has, so that one sees its shape from the driver's seat. All dark channels of the cabin share it.

## Sound without clicks · 27 December 2026

- `tools/play/web/bridge.js`: without threads a game mixes between two pictures, and when one was late the sound broke off and came back in one sample. Now the last moment is played on, backwards from where it stopped, fades after a third of a second, and gives way within 5 ms, also when gaps follow each other. `pack.mjs` lays it before Godot's audio worklet. On a drive through Malibu 28 holes and 43 clicks in 34 s became none after the start, but for one stop of more than a second, which fades out.
- `tools/sound_bank.py` lays loops so that Godot plays their seam without a step: a run-up of one QOA frame before the beginning (`lead` in the index, read by `audio/bank.gd`), since the packing starts from nothing, and 64 samples past the end, where Godot looks before it turns back. **Upgrading:** pack a bank again to gain by it. Old banks play as before.
- `"mend": true` in a clip's recipe takes cracks and pops out of a recording and lays the sound beside them in their place.
- `tools/play/clicks.py TAPE.wav` counts holes and clicks in a recording of a game.

## Panels for the screen of a game · 27 December 2026

- `interface/` has a status bar, round buttons, a cue for what comes next, a map that turns with the traveller, a card about the place and a speedometer, all in one look with its own fonts and icons: `gauges.gd`, `tools.gd`, `cue.gd`, `chart.gd`, `card.gd`, `pace.gd`, `look.gd`. They come from the browser game Wanderlust, where they were HTML. First used in Wanderlust's Malibu and, with map and speed, in the starter.
- `tools/fonts.gd` turns a font file into a resource. A `.woff2` has to be imported first, and until then every script that shows words fails: in a fresh checkout, in a test's light copy, on a build machine.
- `interface/chart.gd` draws hardly anything while one travels: streets are one mesh as houses are, pins move instead of being drawn anew, and the line of the way is drawn only as far as the window shows and only after eight points on the screen.

## Less memory in a browser · 27 December 2026

Wanderlust's Malibu took 4.6 GB in Chrome after half a minute of driving, tab and graphics process together.

- `pictures.gd` reads pictures that were packed for the graphics card beforehand, and any PNG, JPEG or WebP as before: `Pictures.load_texture(path)`. `pictures_pack.gd` packs a folder of them. A card without that format gets them unpacked. Leave skies out (`--skip NAME`): clouds come out in shreds. All loaders of the addon use it.
- `tools/play/web/ahead.js` and `display/ahead.gd`: tags recorded programs by screen density (`dpr <= 1` vs `dpr > 1`) and by occasion (`atumAhead.at(name)`). In play `ahead.js` filters out the other density, compiles only `early` and `drive` at startup, keeps remaining occasions in compact typed arrays (~1 MB), compiles an upcoming occasion on `atumAhead.soon(names[, urgent])` (resolving when `readyFor(names)` / `pending(names) === 0`), and deletes unclaimed programs from ended occasions on `atumAhead.over(names)`. Removes Chrome's `primed`/`again` pre-compile-and-delete pass, which did not eliminate synchronous relink stalls (`tests/page.mjs`). `display/ahead.gd` provides the reusable game-side coordinator (asking, dropping, cache, curtain wait, bounded sky holds, no place-specific rules; tested headless with a page stand-in across two settings in `tests/anka_browser.gd`).
- `people/visitors.gd`, `people/gathering.gd`, and `people/crossers.gd`: spread `set_down(..., gently)` and `prepare(gently)` across frames (~10 ms budget per frame) so arriving browser parcels do not stall a single frame.
- `tools/play/web/pack.mjs` and `shell.html`: a second pack, `boot.pck`, for what is read once at the start. The game loads it, and removes it when it has what it needs.
- `onward/later.gd`: `drop_pack(folder)` removes a parcel once all in it has been read. `worn.gd`, `bodywork.gd` and `lot_cars.gd` keep less.

## Titles over the picture · 27 December 2026

- `interface/titles.gd`: a film's title with bars, how many follow, and a button to leave. A game moves its camera by the same number, so an opening is a list of shots. Made for the first morning of Wanderlust, tried with two other places in `tests/anka_panels.gd`.
- `interface/keys.gd` no longer asks a browser what is printed on a key. It cannot tell, and complained each time.

## Only the way between two places · 27 December 2026

- `tools/streets/ways.py` finds how a car gets from one point of a built town to another and back, over the lanes that traffic takes. `strip.py` cuts the map down to what lies beside that way. `build.py` ends the ground there too.
- `tools/measuring/ground.py`: `under` fills the small holes that a laser survey has below large roofs, `level` makes the ground flat where a place of its own stands and meets the old ground around it.
- Made for the first drive of Wanderlust, 3.5 km through Santa Monica. Tried in `tests/streets.py` on the invented quarter that drives on the right and on the turned one on a slope that drives on the left. LESSONS: a survey may count a hall as ground.
- `flush` among the corrections of a map: yards that lie as low as the street.
- `holes` among them: a place that brings its own street, ground and houses. `footing.places` tells feet and wheels how high it is there, and `level` in the plan of the ground takes a better survey of that place as `heights`, so that town and place meet.
- Floors of `walking/ground.gd` may be turned, for a house that does not stand on the compass. Tried in `tests/anka_walking.gd` on four bearings.
- The plain colours of `streets/town.gd` are as light as worn asphalt and old concrete are. The darker ones before turned black in the shade of a house.
## A guest room, and cloth that has fallen · 27 December 2026

First used in the room where Wanderlust's road trip begins.

- `tools/interior/guest.py`: eleven archetypes for guest rooms, inns and rented flats, among them a bed of boards on steel tube, slatted blinds, sliding closet doors, a chest of drawers, a task chair and a bath cabinet with an oval basin. `examples/inn.json` is a second, invented room with a narrow bed that uses them.
- `tools/interior/cloth.py`: `drape` lets a sheet fall on boxes and gives back its folds, the same ones for the same seed. `hemmed` gives it thickness, `pillow` is a filled pillow.

## The kerb of a street that somebody stands on · 27 December 2026

First used at the bend before that room. [tools/streets](tools/streets/README.md) goes on building whole towns.

- `tools/kerbside`: cycle lanes with their buffers, green paint, arrows and cyclists from lines traced over an aerial photograph, posts that give way, wooden poles with cross-arms and wires that sag, street lamps, and `light.py`, which bakes the sun of three hours and the open sky into the points of a place that is drawn without shadow maps.
- `tools/houses/plain.py` draws the walls, eaves, windows, doors and garage doors of the few houses that somebody stands before, from the bodies of `massing.py`. `yard.py` adds what hangs on them and stands beside them: bins, downspouts, a gable vent, an electric meter, a lantern.
- `tests/kerb_corner.py` draws a bend in California and a quay in a northern winter.
- `planting/{far.gdshaderinc,leaf.gdshader,stem.gdshader}`: a plant that trades its near form for its far one gives up its pixels after its pictures are read, not before. In the simple renderer a rectangle of dots stood round the crown, since a pixel given up early leaves its neighbours without the step from which the size of the copy is found.

## Streets as the photograph has them · 27 December 2026

Made for the drive through Santa Monica with which Wanderlust begins.

- `tools/streets/traced.py`: kerbs, pavements, islands and paint of a street as metres along a line, read off an aerial photograph. They take the place of what `build.py` guesses from the map's tags, and the map's ways, and with them traffic, move onto the real lanes.
- `"sheet": true`: all ground of a section in one surface. `tools/streets/coloured.py` gives it the colours of a photograph without what stands and drives on it, `cracks.py` draws cracks, sealed seams and patches, and `streets/sheet.gd` shows it.
- `"houses": false` leaves the plain boxes out.
- Tried in `tests/traced.py` and `tests/anka_sheet.gd` on an avenue where one drives on the right, with a photograph, and on a bending lane on the left without one.
- `tools/play/web/serve.mjs` hands out more than one game: a folder in the place with a page of its own, `publish.mjs PAGE PLACE/story`.
## A café's inside, and cars in the Compatibility renderer · 27 December 2026

- `tools/interior/cafe.py`: six more archetypes, 106 in all. `shelf_goods` (a row of cups, jars, bags and cans for the width of a shelf, ten to forty triangles a thing), `till`, `ceiling_fan`, `basket_lamp`, `skylight` and `pipe_run`. `service_counter` learned `returns` (a leg that turns the corner at the right end, with a `corner` to put things on), `slab` (how thick the top is), `handmade` and `tile_height` (tiles that stand out of line, in two glazes, square if wanted). Its old numbers draw what they drew.
- `vehicles/distant.gd` and its shader: a far car's finish and colour are now eight bytes in its two pairs of texture coordinates. They were a custom channel and the corner's colour, and the Compatibility renderer hands neither to a shader that draws many instances: every far and parked car was black in a browser. `Distant.LOOKS` says which way a copy of the engine writes them. Forward+ draws what it drew (tests/anka_lot.gd, and a bus side by side in both renderers).

## A café and its court · 27 December 2026

- `tools/interior/cafe.py`: twelve archetypes for a place that sells coffee and for the yard before it. Inside: `service_counter` (a slab on a body whose front is tiled in running bond, with an `order` to use and four places to put things), `pastry_case`, `menu_board`, `espresso_machine`, `coffee_urn`, `bracket_shelf` and `longboard` (leaning or hung). Outside: `picnic_table` (A-frame, two benches, four seats), `director_chair`, `planter_box`, `glazed_pot` (tall, bowl, urn, drum) and `picket_fence`. All take their sizes in metres and their colours by finish, as the rest of the catalogue does. First used for a café in Santa Monica in Wanderlust, where the court is one wide room with `indoors: false` whose walls the game leaves out.
- New roles in `finishes.py`: `accent.soil`, `accent.concrete`, `accent.grout`, `accent.bake`, `accent.crust`, `accent.board`.
- Boards, pickets and tiles are plain boxes: a rounded edge of 3 mm cost 110 triangles a box and nobody saw it. A counter of 260 tiles went from 30,000 triangles to 3,300.

## Review of streets, rooms and the browser · 27 December 2026

- Atum World now cancels unfinished arrivals when a crowd changes and checks the ground after each wait. The headless test interrupts a party, replaces visitors and frees their ground.
- Browser preparation releases cancelled waits and the last claimed source, hands refused links back to Godot and gives up a stalled parallel link after 60 seconds. The curtain uses the existing hold limit. Game folder redirects keep the requested name and query. A title can be edited in place or cleared.
- Routes use the town's projection and the travelled parts of directed lanes. A strip keeps roads that cross between survey points, including both arms of a bend. Replacement ground excludes the town's trees. A sparse solve fills large roof gaps and missing values beside a second survey leave the old ground alone.
- The walking grid uses the same turned floors as the walker, including edges thinner than a cell. A square hip roof has one peak. The kerb mesh writer accepts a filename and the room check refuses drawers that leave no width for the basin.

## A town house in a row, its lobby and a second storey · 28 December 2026

- `tools/houses/terrace.py`: `build(mesh, plan, at, along)` draws the front of a house that stands wall to wall with its neighbours: storeys, sash windows set into the wall with a room and curtains behind, three-sided bays with pointed or flat roofs, cornices, a railing, a stepped parapet, an iron fire escape, a porch, and a ground storey of doors, windows, shop fronts, garages or gaps for a room modelled on its own. It returns where door, porch and windows came to lie. The first one, a hotel of four storeys 7 m wide, is 4,900 triangles and 333 KB. `tests/terrace.py` builds an inn, a corner house with a shop turned by 130 degrees, and a bare wall.
- `tools/houses/row.py`: plans for a whole street of such fronts from a town's `fronts`, heights and uses and a style of the region, each house seeded by its id; `detail: far` draws a front in about 2,100 triangles, and `palettes` folds everything painted into one finish that points into a small picture of the palettes. `tests/terrace.py` dresses a street that falls by a metre in ten and a level one with garages.
- `tools/interior/hotel.py`: `reception_desk` (with an `order` to use), `key_rack`, `fireplace`, `stair_flight` (with a `climb`; `stair_steps()` gives the same treads to whoever makes floors of them), `lift_cage` and `wicker_chair`. New roles: `accent.shade`, `accent.tag`, `accent.marble`, `accent.soot`, `accent.log`, `accent.fire`, `accent.wicker`. 123 archetypes.
- A room may name the finish of its own ceiling: `finishes.ceiling`. A stair well names one that the game leaves out.
- `walking/ground.gd` knows storeys: a floor or a block with `low` and `high` counts only for feet between those heights, so that a room may lie over another. `Ground.STOREYS` tells a host that it does. Floors without them are what they were. The way-finding grid still sees one storey: see the walking README.


## Paint that knows what it lies on, and rooms behind glass · 28 December 2026

A street of fronts read as a model in one flat paint. The mesh now tells the shader what it cannot know.

- `tools/kerbside/mesh.py`: a point may say more than two map coordinates: columns 2 and 3 become a second layout, 4 to 7 its colour. `quad(extra=)` takes them for its corners.
- `tools/houses/terrace.py`: a house that is not `far`, or is `shaded`, tells of each point of its wall how high it is over the foot and how far below the ledge that sheds rain on it; its glass is one quad a window with size, seed, lamp and kind. Doors in alcoves, garage doors of pressed panels (`marks["garages"]`), awnings, rain pipes, meters, a fire brigade's inlet, bells, blocks under the cornice, deeper reveals.
- `tools/houses/row.py`: `near` names the houses one walks up to, `shaded` gives far ones the same paint and glass, `skins` and `skin_of` say what walls are rendered with (smooth, brick, stucco, boards), `fixed` what somebody saw of a house on a photograph. `painted()` folds a house's paint into one finish for the shader, and `build(..., near=)` puts those houses into a mesh of their own.
- `architecture/painted.gdshader`, `sash.gdshader`, `painted.gd`: the wall (brick, scanned stucco, lapped boards, runoff under ledges, splash at the foot) and the window (curtains, blinds, slats, a room, a lamp, a mirror of the sky), one draw each for a street, three pictures between them.
- `kerbside/pavement.gdshader`: a town's pavement scored into squares along its street, each of its own tone, with stains and gum, on a scan. Two pictures.
- `tools/kerbside/mesh.py`: `plain()` folds finishes of one plain colour into one surface. A hotel's front and its row went from 24 surfaces to 6, each drawn again in every shadow map.
- `tools/kerbside/things.py`: `strip`, `cover`, `lid`, `apron`, `hydrant`, `parking_meter`, `sign`.
- `tools/interior/schema.py`: an arch may carry a `curtain`, for a bay that the house's front draws.
- `tools/interior/build.py`: `save(knee=)` hands the bake's knee on. A lobby with a fire had walls of a dozen light steps and showed patches at night.
- `tests/shader_names.py` found a uniform of `sash.gdshader` named like a parameter of `pane.gdshaderinc` (`daylight`); it is `day_share` now.
- Checks: `tests/terrace.py` (two invented streets as the shaders want them, two fitted houses, the file read back), `tests/kerb_things.py` (a hill and a yard).

## The houses of a town, and streets that lie in their bed · 27 December 2026

- `tools/houses/scattered.py` measures the houses of a town in the city as well as those along a country road: it reads the `slope` grid and the kerb of a town that is no open country, or takes it as level. It asks the laser's archive for cells of 64 m, so that a town whose yards join up is not fetched as one box of 3 km. `known` holds a house to the height that the map has measured, or a tree over a shed becomes a windowless tower. `tests/lone_houses.py` does both kinds of town. First used for 1,028 houses of Santa Monica in Wanderlust.
- `tools/measuring/ground.py`: `streets` beds streets into the ground: level across, and evened along their own line. A model at 10 m, read every 8 m, carries the bank beside a street into its asphalt: 23rd Street in Santa Monica went from 3 % to 8 % and back every ten metres. `even` smooths a whole coarse model, and `model` may name a file beside the plan. `tests/ground.py` has a street along a bank and two that cross.
- `tools/streets/ground.py` takes painted strokes off their neighbours only, not off everything painted so far. A town with 3 km of traced streets builds in a quarter of the time. A strip up to 0.8 m wide that two traces leave open between them is road, and no longer a kerb in the middle of a crossing.
- `fronts.gd` gathers its near cells through `threads.gd`, so that it works in a browser without threads. `rehearse()` has the shaders of near cells made behind the curtain: on a drive in Chrome the first balcony had stopped the picture for 1.3 s.
## Judge the browser's light in the browser · 27 December 2026

A lesson written down: desktop Compatibility burns out in the sun, the page does not. No code.

## The car's map, laid once · 27 December 2026

`streets/dash.gd` drew every street line by line each half metre, and one frame in twenty took two. The streets are a mesh now, made when the car gets its screen. Checked by `tests/anka_ride.gd`.

## What is heard in a place · 27 December 2026

`audio/place_sound.gd` plays a place's own list of sounds: a fridge that hums, a cup set down every so often at one of the tables. First used by a café and a guest room of the road trip. Checked by `tests/anka_audio.gd` with two invented places.

## Threadless road streaming and disposable staging · 27 December 2026

- `onward/stretch.gd`: added `Stretch.Reader` for multi-frame incremental stretch loading without `WorkerThreadPool`, and clean reference release on `_exit_tree()`.
- `onward/road.gd`: added `incremental` mode (default on web) and optional `later` + `manifest.json` remote staging into a disposable temp directory outside `user://` (no PCK per stretch), with `bring()`/`ready_stretch()`/`failed_stretch()`, late-reply dropping, and full temp directory truncation/cleanup on `_leave()` and `_exit_tree()`. Native threaded behavior is unchanged.
- `onward/later.gd`: added `cancel(path)` and `Later.clear_dir(path)` for Emscripten MEMFS buffer reclamation.
- `streets/town.gd`: added optional `later` + `remote_folder` on-demand `.glb.bin` section streaming (1 section parsed per frame, cancelled when far) and `incremental` mode without `WorkerThreadPool`.
- `landscape/land.gd`: added `batch_size` (2 on web, 8 native) and `incremental` inline piece building for threadless web exports.
- `environment/scanned.gd`: falls back to `Pictures.load_texture()` when a scan file exists on disk without an editor `.import`.
- `display/panel.gd`: skips setting `SCREEN_SPACE_AA_SMAA` in `gl_compatibility` (avoids spurious 2× console warning).

## Street trees where a city counted them · 28 December 2026

- `tools/landscape/growth.py`: `known` takes a list of counted trees with their kinds, finds the crown that the laser saw at each place and gives it height, breadth and tone. `floor: false` leaves out the search for ferns. `tests/laser_trees.py` has both in two places.
- `lanes` and `shared` in the same tool. Counted trees in the island of a boulevard had been moved to the kerb, because the whole street counted as lanes: now whoever has drawn the streets says where asphalt is. And all crown that the laser saw is dealt out among the trees that are drawn. On 3.7 km of Santa Monica, within 20 m of the way, crowns had covered 70 % of what the laser's do, and now cover 78 %; part of the rest is the deck of a motorway bridge. A counted tree in the shade or in its dry season keeps its crown as well: 873 of 939 have one, 809 before. Without the two words nothing changes.
- `tools/planting/grow.py`: `together` puts all kinds of leaves into one picture, `shapes` grows a kind in several proportions, `lie` turns twigs out of the level. Meshes are rounded to what anybody sees and go to a browser at two thirds of the size.
- `planting/thicket.gd` picks the shape that is stretched least, and takes `level`, how flatly far plants are lit.
- `planting/hedges.gd`: `note()`, `follow()` and `fill()` grow the hedges of a town as one comes near.
- **Mended:** `grove.gd`, `thicket.gd` and `hedges.gd` told their shaders the eye in the node's frame, and the shaders took it for the world's. In a place away from the world's zero every plant was drawn as its picture from afar. And the pane of that picture which lies flat, for whoever looks down, stood in each
  crown like a shelf for whoever looked along it: it now grows as the eye rises above it. `tests/anka_planting.gd` asks for the first at two poses.
- `grove.gd`, `thicket.gd` and `hedges.gd` have `rehearse()`, as the fronts of houses do: their shaders are made behind the curtain.
- `tools/houses/scattered.py`: `between` draws garden walls along streets that climb. `tests/lone_houses.py`.
- `tools/streets`: `overtaking=no` paints a whole double line (`tests/along.py`), and `coloured.py --known` takes a colour (`tests/traced.py`).

First used for 3.5 km of Santa Monica: 939 trees of the city's list, 1,548 more and 245 shrubs that the laser saw, 76 hedges and 117 garden walls.

## Lighter browser roads: GPU-packed ground, streamed scans, zero-MEMFS staging, incremental dash · 28 December 2026

- `pictures.gd` & `pictures_pack.gd`: added `--bptc`, `--pad4`, and `--out-ext` options; `load_image()`/`load_texture()` read ATEX payloads directly without duplicating via `slice()`, plus `supported_packed_file()` and `texture_from_bytes()`.
- `landscape/ground.gd`: `Ground.picture()` loads ATEX (in-place or side-by-side `.atex` when supported by the GPU, falling back to `.webp`), covering `ground.webp`, `floor.webp`, and far hills; `Ground.surface()` requests only `diff`/`nor_gl` via `scans.picture()` instead of unused `arm` maps.
- `environment/scanned.gd`: caches loaded `ImageTexture`s across tinted variants (eliminating duplicate 2048×2048 VRAM copies), adds `has()`, `image()`, `picture()`, `put_bytes()` (direct streaming from `later.ask()` without MEMFS parcels), and `release_raw()`.
- `planting/growth.gd` & `onward/stretch.gd`: added `Growth.open_floor()` so roads without `"plants"` skip downloading and decompressing `growth.bin`; banded `Stretch.picture()` avoids a 74 MB float32 temporary copy; `Stretch.Reader` and `drop_staged_core()` truncate and unlink consumed staged files immediately.
- `onward/road.gd`: skips staging `growth.bin` when `"plants"` is absent, picks `.atex` vs `.webp` fallback by GPU feature support, clears `_stage_failed` on explicit `bring()` retries, and passes `consume_staged` to `Stretch.Reader`.
- `landscape/land.gd`: uses `piece_size = 128` (`batch_size = 1`) on web to cut WebGL buffer / Metal allocation count 4× with identical geometry.
- `streets/dash.gd`: added `step_budget_ms` (4 ms on web, 0 synchronous native) so laying street map ribbons never stalls a crossing or boot frame.
## The ground in a browser · 28 December 2026

The open ground of `landscape/` was plain grey in a browser: with sixteen pictures of its own no room was left for the renderer's, and the shader did not compile. Its scans now lie in two layered pictures in every renderer, unchanged in size and packing (`Stack.piled`), shared by all stretches of a road. `tests/shader_pictures.py` counts the pictures of every shader, eleven at most.
## The houses of a town, and streets that lie in their bed · 27 December 2026

- `tools/houses/scattered.py` measures the houses of a town in the city as well as those along a country road: it reads the `slope` grid and the kerb of a town that is no open country, or takes it as level. It asks the laser's archive for cells of 64 m, so that a town whose yards join up is not fetched as one box of 3 km. `known` holds a house to the height that the map has measured, or a tree over a shed becomes a windowless tower. `tests/lone_houses.py` does both kinds of town. First used for 1,028 houses of Santa Monica in Wanderlust.
- `tools/measuring/ground.py`: `streets` beds streets into the ground: level across, and evened along their own line. A model at 10 m, read every 8 m, carries the bank beside a street into its asphalt: 23rd Street in Santa Monica went from 3 % to 8 % and back every ten metres. `even` smooths a whole coarse model, and `model` may name a file beside the plan. `tests/ground.py` has a street along a bank and two that cross.
- `tools/streets/ground.py` takes painted strokes off their neighbours only, not off everything painted so far. A town with 3 km of traced streets builds in a quarter of the time. A strip up to 0.8 m wide that two traces leave open between them is road, and no longer a kerb in the middle of a crossing.
- `fronts.gd` gathers its near cells through `threads.gd`, so that it works in a browser without threads. `rehearse()` has the shaders of near cells made behind the curtain: on a drive in Chrome the first balcony had stopped the picture for 1.3 s.

## Lower Compatibility heap and GPU buffer overhead · 28 December 2026

- `landscape/land.gd`: in `gl_compatibility` (which does not render mesh LODs), builds `ArrayMesh` directly without `ImporterMesh` shadow copies or `generate_lods()`, cutting GPU buffer allocation and WASM `meshoptimizer` peaks with identical geometry; `close()` clears `_taken`, `_y`, and `heights` immediately.
- `landscape/heights.gd`: clears compressed and temporary decode buffers immediately during `Heights.read()`.
- `dressing/bodywork.gd`: skips `Lighter` LOD generation/loading in `gl_compatibility`.
- `pictures.gd` & `pictures_pack.gd`: added optional `--raw` (`FLAG_RAW`) ATEX payload mode so large streamed GPU-compressed textures can rely on HTTP `.br` compression without holding a second compressed buffer in WASM during decode.
- `people/standing.gd` & `people/seated.gd`: store weak references in `_seen` (matching `Grove`, `Pictures`, `Ground`, and `Fronts`) so person textures and meshes release when all instances of that person leave the scene (~56 MB VRAM freed when leaving a café).
## Browser road jumps and eviction · 28 December 2026

A jump cancels the previous stretch download, and a town leaving the tree releases its section requests. Otherwise Later kept the old callbacks and a return to the same path could wait forever. The shared fix covers every streamed road and town. Both failures were reproduced in the headless browser tests, which now pass.

The country suite exposed two offline scan fixtures that still implemented the old material interface. They now supply images and test sharing both layered textures across independent readers with four scans and with the optional fifth.

## A café at work · 28 December 2026

`assets/sounds/cafe`: a small and a larger group talking, a full house, steam wand, grinder, table silver and plates, out of nine CC0 recordings of FSD50K, for `audio/place_sound.gd`. Bubuey's in Santa Monica needed them, and any café or restaurant can use them.
## A town house in a row, its lobby and a second storey · 28 December 2026

- `tools/houses/terrace.py`: `build(mesh, plan, at, along)` draws the front of a house that stands wall to wall with its neighbours: storeys, sash windows set into the wall with a room and curtains behind, three-sided bays with pointed or flat roofs, cornices, a railing, a stepped parapet, an iron fire escape, a porch, and a ground storey of doors, windows, shop fronts, garages or gaps for a room modelled on its own. It returns where door, porch and windows came to lie. The first one, a hotel of four storeys 7 m wide, is 4,900 triangles and 333 KB. `tests/terrace.py` builds an inn, a corner house with a shop turned by 130 degrees, and a bare wall.
- `tools/houses/row.py`: plans for a whole street of such fronts from a town's `fronts`, heights and uses and a style of the region, each house seeded by its id; `detail: far` draws a front in about 2,100 triangles, and `palettes` folds everything painted into one finish that points into a small picture of the palettes. `tests/terrace.py` dresses a street that falls by a metre in ten and a level one with garages.
- `tools/interior/hotel.py`: `reception_desk` (with an `order` to use), `key_rack`, `fireplace`, `stair_flight` (with a `climb`; `stair_steps()` gives the same treads to whoever makes floors of them), `lift_cage` and `wicker_chair`. New roles: `accent.shade`, `accent.tag`, `accent.marble`, `accent.soot`, `accent.log`, `accent.fire`, `accent.wicker`. 123 archetypes.
- A room may name the finish of its own ceiling: `finishes.ceiling`. A stair well names one that the game leaves out.
- `walking/ground.gd` knows storeys: a floor or a block with `low` and `high` counts only for feet between those heights, so that a room may lie over another. `Ground.STOREYS` tells a host that it does. Floors without them are what they were. The way-finding grid still sees one storey: see the walking README.


## Data-driven journey simulation (`journey/trip.gd`) · 28 December 2026

- `addons/anka_world/journey/trip.gd`: pure `RefCounted` module in Basics (zero dependencies on other modules, zero place names or regional currencies). Models configurable biological needs, speed-scaled highway clock (`route_clock`), wallet and distance-based road pay, electric/fuel range with high-speed penalty, timed charging curve, consumables with capped caffeine decay, sleep/hotel breakfast, free empty-battery roadside assistance, edge-triggered low-need notices, deterministic `simulate_leg()` for riding ahead or assisted drives, and snapshot/restore.
- `tests/anka_architecture.gd` knows the module's four shaders: `painted` and `sash` came with the brick and plaster street.
- `trip.raise_to({id: level})`: after a road that was skipped, lifts needs and power that lie below a level and leaves the rest and the purse alone (28 December 2026).
- `tests/anka_trip.gd`: 45 headless checks covering a coastal EV trip in USD, an invented Hokkaido winter trip in JPY with custom needs (`warmth`/`hydration`/`stamina`), and a 100 km assisted low-battery simulation starting at 12% charge.

## Assisted pull-in and rejoin (`streets/parking.gd`) · 28 December 2026

- `addons/anka_world/streets/parking.gd`: plain-data roadside stop representation and automatic kerb-side shoulder turnout search (`Parking.turnout()`), verified against `ground.body_clear()`, water, cross-slope, grade, `traffic.parked` bays, and traffic lanes. Declines (`no_shoulder`) rather than stopping in a lane with traffic behind.
- `addons/anka_world/streets/driver.gd` & `ride.gd`: `pull_in()`, `rejoin()`, and `cancel_pull_in()` using $C^3$-smooth septic Frenet trajectories with bounded lateral acceleration (`<= 1.1 m/s²` base) and jerk (`<= 1.6 m/s³`), turn signals, TTC gap waiting, live `seen()` exposure so traffic behind passes without contact, and instant manual takeover.
- `tests/anka_parking.gd`: headless verification across a right-hand straight road (with parked car and live passing/blocking traffic) and a left-hand winding 6%-sloped road with water hazards, manual takeover, and no-shoulder pass-by.
## Vehicle impacts and destruction experiments

- Street cars in hard mode exchange momentum and spin at first contact. The same collision can move loose traffic into a third car. A centred 14 m/s rear hit with a 5 cm gap now produces zero sideways displacement on the first 60 Hz tick, previously 40 cm.
- Added an optional Jolt chassis, independent door release, vehicle blast impulse, bending supports, impact effects and synthesized sounds. An upright drop and a light fragment have regression tests. Automatic transitions between lane and free-body motion remain open.
- The [impact lab](tools/impact/README.md) records matched collisions and three free-body experiments. Capture and target-device limitations are listed there.
- Into Atum World go the reusable vehicle, street, breaking, weapons and audio changes, their tests and the capture tools.

## Street damage, breakable windows and structural failure

- A town with Solid and Wrecks hands severe impacts to Jolt, with automatic recovery on upright landing and rescue for a stranded car. The starter joins these systems and Ruins, saves dents and structural damage and enables spatial crash sounds when a bank is present.
- The shell folds over a short interval, the suspension compresses and a side load can tear free a front door. A barrier hit spreads over its contact footprint. Repeated repair and despawn have their own tests.
- Fracture can split wood on contact with moving props and divide unsupported masonry along weaker joints. The town releases upper slabs progressively. Direct hits on registered windows crack the glass before releasing physical shards. A held sheet continues blocking a ray across every crack. A six-window check bounds worker completions to one sheet per physics tick.
- The [impact lab](tools/impact/README.md) records seven more shots in two reels. It includes synchronous capture and a worker timing check. Large simultaneous fractures can still hitch. Individual pane damage, loose doors and debris are outside the saved state.
- Into Atum World go these engine changes, the starter wiring, generated-town checks and reproducible review scenes.

## Mercado collision and destruction block

- FreeChassis tracks impacts by target, sweeps mirrors against other vehicles and scenery, and accounts for steering and grip loss from wheel displacement. Detached panel names can be saved. Roadside lamps, signs, bins and fences have breakaway mounts with saved debris poses.
- Added a [playable test street](tools/impact/README.md) with a two-storey market, six panes, stock, an impulse-triggered drum and a central bay that can lose support. The lab tests controlled approaches and settled saves, including a five-minute run. The two cameras record the same simulation. The starter and existing towns retain their layouts.
- Into Atum World go the shared vehicle and roadside changes, fixtures, tests, recorder and example scene. The fictional street and its gameplay settings stay in the lab.

## Crash Lab 4.0

- Added [six playable collision trials](tools/impact/README.md) and a chaptered recorder. A second view inside the shop is accepted only when its recorded state matches the street run through the replay.
- Cars can lose a latch before a hinge, drag a torn bumper, burst a tyre and drive on a displaced suspension. A higher contact limit on breakable streets preserves the next heavy collision through loose glass. The street handoff prepares the player's damage meshes while joining the ride.
- The market can shed smaller masonry, lose fixtures on one side, expose steel and break the rear lining behind displaced cases. The revised Mercado layout uses a separate save name. Heat, directional shielding, a secondary drum, tyre marks and reduced debris settings are exercised in the lab.
- Into Atum World go the shared vehicle response, street preparation, silent recording option, playable examples and tests. The fictional sites, trial drivers, blast settings and camera cues stay in the lab.

## Crash Lab 5.0

- Added a seventh trial with a second powered approach to the same post, a live version switch, driver camera and local save slot. The [comparison recorder](tools/impact/README.md#reproduce-the-comparison) checks the timing of alternate camera takes.
- Nearby cars can use damage-shaped contacts, reduced wheel and drive response, a detachable wheel and load transferred through trapped objects. New tests probe the contact geometry and verify repair, mass and saved damage.
- Added a restrained driver pose, earlier pedestrian reactions, separate pier fatigue, folding shades and breakable sign panels. The shop can retain cracked windows, damaged supports and a bounded scatter of fragments after reload.
- Into Atum World go the opt-in vehicle behavior, playable examples, recorder and tests. The market layout, estimated loads, response timings and scripted driver inputs stay in the lab.

## Mercado 6.0

- Connected a glancing collision, shop entry, powered reverse and return in one [playable street](tools/impact/README.md#mercado-60). Two braking controls show how different inputs change the damage.
- Added tyre load and slip, separate axle losses, a detachable front cover and optional damage retention between lane traffic and free bodies. Drivers can brake for a wreck or hit it when there is too little room.
- Added load-sensitive glass remnants, buckled cold cases, cumulative vehicle damage to shop piers, heat transfer through stock and a separate settled save. The shared fracture solver skips redundant cuts while preserving cell geometry.
- Into Atum World go the opt-in vehicle and street behavior, faster cuts, tests and review tools. The junction, shop layout, damage thresholds and driver inputs stay in the example.

## Nearby objects, sound and player decisions · 30 December 2026

- `spatial/grid.gd` indexes moving points and building footprints in XZ. Square and disk searches share one result buffer. `spatial/sight.gd` checks arrivals against raised platforms, closed rooms and camera sight, and checks interaction rays against individual shapes.
- `audio/bed.gd` adds opt-in local loading at audible gain and an immediate mute path. `voices.gd` releases idle player references and `bank.gd` sweeps unused takes. The existing packed and deferred formats and default bed behaviour remain compatible.
- `stealth/pursuit.gd` shares the score behind detection and warnings, counts down searches, remembers outfits and clears them on capture. `journey/rest.gd` applies recovery costs, stamina bands and losses with protected items. `regard/regard.gd` paces standing, visits, gestures and perks from JSON.
- The lab exercises two uses of each with invented data. The spatial test uses native Jolt rays, the audio test uses a real synthetic pack, and the gameplay test reloads relationship state through JSON. See the module READMEs for APIs, costs and limits.
- On Apple Silicon, Godot 4.7.2 passed picture, impact, streets, country and light. The things group passed separately with `BLENDER` pointing directly at the 4.5.9 binary after a broken launcher and a failed symlink launch. No skips, errors or leak reports in the passing logs. Character shading and Shapely warnings remain. Six temporary faults were caught, including eviction during playback and accepting the wrong shape. No consumer build, visual judgement or listening pass here.
- Into Atum World go the six capabilities and the field lessons. After review and merge, pin the complete addon in each consumer, reconcile earlier overrides, connect the host's facts and geometry, then retire equivalent local code after parity checks. Story, settings, coordinates, actor selection, controls, UI and assets stay in the game.
