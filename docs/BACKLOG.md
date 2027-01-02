# One foundation: what moves, and who switches

The aim: a new story game comes out of Atum World almost alone, and every game runs on the best version there is of everything.
A game keeps its story, dialogue, missions and rules. Written on 1 January 2027 from a comparison of *Veil*, *Novino*,
*Wanderlust* and *Mirasa* with the engine. What happened is in the [change log](../CHANGELOG.md). This is only what is left.

How it works while every game is being worked on:

- Nobody stops. Each row comes over as a small change. The engine merges first, then one game switches and deletes its own copy.
- A row is done when the part is in `main`, tested in two unlike settings, **and** the first game runs on it without its own copy.
- Take a row in a pull request before starting. The names of the files are where the comparison found them: read them again first.
- Places are shared too, as packages beside the engine. The engine keeps no names of places.

State: `open`, `building`, `here` (in `main`, no game switched yet), `done`.

## Now

| # | What | Best version today | What comes with it | First to switch | State |
| --- | --- | --- | --- | --- | --- |
| 1 | One engine again: `integrate/ocean-park` into `main` | both | Its later commits in small merges | all | here, [pull request 144](https://github.com/anka-ventures-labs/atum-world/pull/144). Novino runs on `main` (5766681f) with `integrate/ocean-park` at 577f2ebb on its branch since 2 January 2027, and uses our `pursuit`, `spots`, `loc` and `marks`. Novino plans our third round for its release nine. Done when that branch is merged there |
| 2 | Story shell, small parts: what can be done here, marks at the edge of the screen, languages, lesson card | Novino `game/place/spots.gd`, `marks.gd`, `loc.gd`. Wanderlust `story/lesson.gd` | A font with Vietnamese and other letters in `look.gd` | Novino | here |
| 2a | The arrow for a goal behind the player stays on one side | Novino `marks.gd`, six lines | | Novino | here |
| 3 | One browser and phone pipeline in `tools/play/web` | Veil for phones, the engine for shader warm-up and publishing | Veil `shelf.js`, `lighten.mjs`, `thin.gd`, `regions.mjs`, its mended Godot fixes. Mirasa `pack-select.js` | Veil | here |
| 3a | Phones: fewer WebGL calls, shaders compiled side by side, walls redone less often | Veil `tools/web/renderer.js`, `occlusion.js` and `game/pace.gd`, `game/web_warm.gd` in its `main` (b904774) | Needs a switch: it reports every shader as compiled, so a broken one is no longer seen on a phone. Measured only in a slowed Chrome: a fight from 23.5 to 32.6 pictures a second | Veil | here |
| 3b | Smaller and safer packs for a browser | Mirasa `foundation/export_web.py`, `foundation/kit/pack.py`, `budgets.py`, `light_check.mjs` | Scripts packed plainly before Brotli (56 to 70 KB less a pack there). Pictures made smaller, those that cover least first, until a pack fits its budget. A check for two textures on one unit in WebGL2. Measured in one flat only | Mirasa, then Veil | here: options of `tools/play/web/pack.mjs` and `publish.mjs`, and `checkUnits` in `renderer.js`. 15.6 KiB less for eleven scripts. Not tried in a real browser. Done when Mirasa switches |
| 3c | What a browser version of *Novino* finds wrong or missing in the engine | Novino, `docs/engine-wishes/` | Its owner asked for that version, with touch controls and a pass for speed, on 2 January 2027. It uses `tools/play/web`, `display/simple_files.gd` and `interface/touch.gd`, and our lanes leave these files alone meanwhile. The first run of the third and fourth round in a real browser | Novino | Novino began on 2 January 2027. No patch has come yet |

## A story game from a command

| # | What | Best version today | What comes with it | First to switch | State |
| --- | --- | --- | --- | --- | --- |
| 4 | Missions as data | `journey/line.gd` | Opening hours, delayed events and lost branches from Veil `story.gd`. The queue that pays once from Novino `story.gd`. A step host from Novino `missions.gd` | Novino | here |
| 5 | Scenes | `staging/cinema.gd` | Two-shot talks and reading time from Novino `scenes.gd`. Hurry, wall check and drift from Veil `cinema.gd` | Novino, then Veil | here |
| 6 | Choices, mission cards, papers, menu, settings | Novino `game/ui`. Veil `settings.gd` | One theme: Novino's `kit.gd` goes into `look.gd` | Novino | here. The games have not switched |
| 6a | What keeps Novino on its own screens, read from the code on 2 January 2027 (`docs/ENGINE_MAIN.md` there) | Novino `game/ui` | Choice: five or six answers beside a way out, no forced Leave, and the result says whether somebody cancelled or ran out of time. Cards: a full card that passes by itself, with rewards and a picture, and an act queued after a mission. Papers: live ones such as a chat with bubbles, stamps, fields, tables and a badge. Menu: a live figure, a checked name, clothes, a choice of practice. `presenting.gd`: a story that keeps its own queue, and waits for an orbit, a film or a second card. Journal: papers and moves from a game's own lists | Novino | here, off until a game asks: `interface/` with the new `leaf.gd`, and [what Novino deletes](plans/novino-screens.md). The words of all shared screens are edited, in both languages. Not tried on a phone, a gamepad or a television. Done when Novino switches. Same lane: words read by somebody who writes, "Use Stick to walk" among them |
| 7 | Gamepad and changing keys in `interface/keys.gd` | Veil `controls.gd` | | Veil | here |
| 8 | A journal with map, missions, people, papers, lessons | nobody has a clean one. Veil `ui/book.gd` shows what belongs in it | | Novino | here: `interface/journal.gd` |
| 9 | The game plays itself in a test, and a checker reads the story | Veil `game_ways.gd`, `game_hours.gd`. Novino `play_missions.gd`, `check_story.py` | Spoilers and people in two places at once, which nobody checks yet | Novino, Veil | here |
| 10 | `starter/new.py --story` with two sample missions | nobody | 2 to 9 | the next game | here: a playable story with title, talk, choice, papers, opening hours, saves and two languages. The story is data, 690 lines of wiring are still in the game: next row |
| 10a | The wiring of a story game in the foundation: `starter/story/game/main.gd` becomes a module that a game extends, with the journal, touch buttons, moods and gestures beside each line, and nothing in it that names a task or a person of the sample | `starter/story/game/main.gd`, and what Veil's `game/` and Novino's `game/place/` do by hand | 8, 10 | the next game | here: `story/`, 89 lines were left in the sample, and 61 more since then that only draw its test pictures. Upright and lying phones, sharp screens and small windows are laid out since the third round, drawn on an M2. Nobody has held it in a hand: a real phone, a notch and a gamepad are open |
| 11 | [GAME_PLAYBOOK.md](../GAME_PLAYBOOK.md), from an idea to a game that runs | pull request 133 | Every file, flag and function that it names is checked (`tests/game_playbook.py`) | the next game | here. Proven by a second small game made by it, [Salt Watch](../starter/examples/salt_watch/README.md), 141 lines of its own. What it lacked is the next row |
| 11a | A mechanic is switched on by data in a story game: a ladder, a ride, a horse, a fight, guards are rows in the place or the missions, with their keys, touch buttons, camera, steps, conditions and saves, and no code in the game | nobody. Salt Watch needed some 100 lines for one ladder | The five gaps that it found: a ceiling where nobody said one, touch buttons that hide when they do nothing, one way to hand the player over, the ink on the lesson card, words of a goal | the next game | here, in the fifth round: five mechanics, *Salt Watch* lost 139 lines. Nobody has played them, on a phone or otherwise. Left: horse carts, things to throw at guards, clothes that change with an outfit, a whole town with traffic |
| 11b | What *Wanderlust*'s own scripts do that any story on a road needs: pulling out and stopping by the way, rooms of several storeys from data, sound that knows inside from outside, sea haze, houses and kerbs that come along a town's streets, lamps and barriers of a highway, old saves brought forward | Wanderlust `places/bixby/game/story/`, files and lines in [the plan](plans/california-package.md), part 4 | Much overlaps with 11a and 27a: only what those leave | Wanderlust | here, in the fifth round: `interior/rooms.gd`, rooms in `audio/acoustics.gd`, pulling in and stopping in `streets/`, `onward/corridor.gd`, numbered steps for old saves. [What *Wanderlust* deletes](plans/road-story-parts.md). Its Golden Gate Hotel stands from data and looks like its own. Houses, kerbs and lamps along a street are in 27a. A room cannot yet name the wall over its door (`ground.overheads`, in `main` since 2 January 2027), so the eye behind somebody still goes through it there. Nobody has driven, heard or played it, and no old save of a player was tried. Done when *Wanderlust* switches |

## People

| # | What | Best version today | What comes with it | First to switch | State |
| --- | --- | --- | --- | --- | --- |
| 12 | One person for all games. There are four today, and they do not face the same way | `people/actor.gd`, turned to face -Z | Novino's feet, wrists, gestures, moods and words. Veil's hooks for seats and scenes | Novino | the engine half of slices 1 to 6 of [the plan](plans/one-person.md) is here. Left: the games switch (Novino after row 1 and its release seven, then Veil), then the old ones go |
| 12a | The gestures that two people or a thing need: handshake, fist bump, give, take, toss, catch, phone, laugh, arms crossed, a stool, a chair, lean, clap | Novino `gestures.gd`, where they stay after slice 3 | The distance between two people and the height of a seat come from the caller | Novino | here: `people/gestures.gd` and `gestures/pair.gd`. Novino switches after its release seven |
| 13 | Guards who see, hear, search and can be fooled | Veil `senses.gd`, `hunt.gd`, `disguise.gd` on `stealth/pursuit.gd` | Novino's tables of offences, zones and lures | Novino | here |
| 14 | Fights | `fighting/` with `host.gd`, `grab.gd`, `props.gd`, `lesson.gd` | Novino's host, Wing Chun and props. Veil's grab and disarm | Novino, then Veil | here, in the fourth round. [What both delete](plans/fights.md). Nobody has played it: weight, timing and the camera are judged from still pictures only. A fighter costs 0.2 to 0.4 ms a step on an M2, one with a prop in a hold up to 0.8. Done when Novino and Veil switch |
| 15 | Horses and riding. Two wheels | Veil `animals/`, `game/riding/`. Novino `astride.gd` | | Veil, Novino | horses, riding, carts and riders together are here (`horses/`), seats on anything that moves as well. Two wheels (`people/astride.gd`), the harness of a driven horse and its long reins are since the third round. The reins cost half of what they did since the fifth round, and nothing out of view. Done when Veil and Novino switch |
| 16 | Climbing, ladders, bow, rope | Veil | `walking/vault.gd` stays for jumps | Veil | here: `walking/climb.gd`, `walking/rope.gd`, `weapons/bow.gd`. Veil switches. Left: from one rope to another in the air, left-handed archers, round corners |
| 17 | How people feel about the player | `regard/regard.gd` | Veil's next step, Novino's meetings by the hour | Novino, Veil: both ignore the shared one | here. The games have not switched |
| 18 | Camera that changes between walking, fighting, riding, aiming, talking | `camera/` with Veil `view.gd` | Novino's light on faces at night, `camera/face_light.gd` | Veil | here, `camera/view.gd`. Nobody has watched it move, no game has switched |
| 18a | Light on faces at night for a whole street: a warm key and a cool rim that reach 60 m, on people and crowds, and follow the lamps nearby | Novino `faces.gd`. `camera/face_light.gd` has one close light | Goes into `face_light.gd` as settings | Novino | here, since the third round: `use_street()`, off until a game asks. Done when Novino switches |
| 18b | A house cut open from above: from the eyes of a visitor to a plan in depth and back, turn, tilt, pinch, tap a room to stand in it | Mirasa `class Cutaway` in `foundation/godot/tour.gd`, with its four tests | Costs nothing while closed there. The sharpness that follows the number of pixels, `sharp.gd`, beside `display/panel.gd` and `ladder.gd` | Mirasa | here: `camera/cutaway.gd`, and `pixel_budget` in `display/ladder.gd`, off until a game asks. Nobody has turned it by hand. [What Mirasa deletes](plans/mirasa-parts.md) |

## World

| # | What | Best version today | What comes with it | First to switch | State |
| --- | --- | --- | --- | --- | --- |
| 19 | Lakes and wet streets that mirror | Novino `water`, `shore`, `mirror`, `skyline` | Goes into `lagoon/` and `paving/`, as settings. Novino now changes our shaders by replacing text at run time (`mirror`, `shade`, `turf`, `shops`). When a line moves it warns and falls back to the plain look. Until then leave as they are: `void vertex() {`, the tests on `HAS_ROOMS && back != 3` and on `!glass && !inside`, and the line of `rule` in `fronts/shell.gdshader`, the lamp pools in `roadside/pool.gdshader`, and dull glass in the cell and shell shaders | Novino | here, since the third round: `environment/mirror.gd`, `skyline.gd`, settings of `paving/` and `lagoon/`, off until a game asks. [What Novino deletes](plans/novino-walls-and-water.md). Done when Novino switches |
| 20 | Evening light of a city, shade in narrow streets, lamp halos, beams, spray, lawns | Novino `rig`, `air`, `shade`, `halo`, `beams`, `spray`, `turf` | Same. Also Novino's picture pass thirteen (445a1a4): guests behind panes who move, light strips that are calm near by, far crowns with depth. Its `turf.gd` searches for a line in the far plant shader (`ROUND`): leave it | Novino | here, since the third round, as settings that are off until a game asks. [What Novino deletes](plans/novino-evening-light.md). On an M2 at 1600 by 900 all of it together cost up to 4 ms in most views of an invented street, with much noise. The halo is made for damp air: choose its strength with the night of the place, or it looks like a disc on a clear one. Done when Novino switches |
| 20a | Shop windows and walls seen from afar | Novino `shops.gd`, `walls.gd`, which extends `fronts.gd` | Settings of `fronts/` instead of changed shader text | Novino | here, with 19: settings of `fronts/`. Done when Novino switches |
| 21 | Sea mist along a coast. Fields and villages to the horizon | Wanderlust `pacific_light.gd`. Novino `delta`, `village` | | Wanderlust, Novino | here: `weather/sea_mist.gd`, `landscape/far_country.gd` |
| 21a | Country to the horizon that keeps a place's own roads, water, land and surface tones where its town is not loaded | Novino `ground.gd`, `delta.gdshader`, `village.gdshader` | Settings of `landscape/far_country.gd`, and silhouettes of villages | Novino | here, off until a game asks: settings of `landscape/far_country.gd`, and [what Novino deletes](plans/novino-far-country.md). On an M2 0.5 to 1.2 ms more in most views. Setting it up takes 0.3 to 0.5 s in one piece instead of 0.05: behind a loading screen only. Done when Novino switches |
| 22 | Sound behind walls, echo of a street, delay of a far bang | Veil `sound/sound.gd` | | Veil | here, off until a game asks. Nobody has listened to it |
| 23 | Far blocks of an authored city as one mesh | Veil `city/kit/plain.py` | | Veil | here: `tools/houses/far_blocks.py`, `architecture/blocks.gd` |
| 24 | Turning round in a narrow road, parking in a lot | Wanderlust `godot/malibu/motor.gd` | | Wanderlust | here (`vehicles/manoeuvre.gd`, `driver.turn_round()`). Nobody has watched it in a real street. Done when Wanderlust switches |
| 24a | Far vehicles cost only where they are seen: in the picture that paint mirrors, and behind the eye | Novino `game/place/life.gd` `_reflect()` and its notes in `docs/PLACE_LIGHT.md` | | Novino | the picture is done (`vehicles/distant.gd` `picture`, 12 to 35 ms less in the frame that draws it on an M2). Vehicles behind the eye still cost 1.2 to 1.4 ms in Novino's fullest streets: batches by stretch of street, building on `feat/vehicles-in-view` since 2 January 2027, for the sixth round. Done when Novino switches |
| 25 | Road signs, bus stops and furniture from the map, for any country | Wanderlust `hanoi/tools/furniture.py` | Rules of a country become data | Novino | here: `tools/streets/furniture.py`, `streets/furniture.gd`, rules for Vietnam, the United States and the United Kingdom. Tried on invented towns only, not on a real map |
| 26 | Ground under shoes from any mesh | Wanderlust `godot/footing.gd` | | Wanderlust | here (`walking/surface.gd`, in every ground). Done when Wanderlust switches |

## Places as packages

| # | What | Size | State |
| --- | --- | --- | --- |
| 27 | `place.package.json` and `tools/play/place.py`: a place has its own small repository, heavy files in `store.py`, and is mounted read-only under `res://places/`. `place.gd` lays a game's own facts over it | | here. Tried on an invented one of 190 MB and on Ocean Park, on Linux and on a Mac |
| 27a | A mounted place stands by one call: its town, finish, ground, landmarks, water, furniture, lamps, shop signs, porches and far country, all from the data that lies in the package. Today each game writes this itself, *Novino* in `game/place/` (`landmarks.gd`, `water.gdshader`, `furniture.gd`, `porch.gd`, `shopfronts.gd`, `ground.gd`) | | here, in the fifth round: `place/mounted.gd`. One line in `data/place.json` of a fresh game stands all of Ocean Park, seen in twelve views by day and night at both qualities, and Santa Monica in three. A game without a place carries nothing of it. A package names the shared folders it draws with, and a game gets them with it. On an M2 a street of Ocean Park takes 25 ms at full quality, 21 at middle and 15 at low (1280×720); 35 before the sixth round, when the mirror of a hidden lake was the dearest part. Plants cost 3 to 5 of it, the sun's shadows 3, a lake in view 7. Left: the GTX 1650 took 41 to 46 ms before that and was not measured again. Big Sur stands by its test only, San Francisco and the coast road were not tried. A loading picture while it stands (5 s on the M2, 24 to 51 s on the Acer with everything at once). Seven textures are not given back when the game ends, always seven however often a place is stood. Not laid beside Novino's own pictures. Done when *Novino* deletes [its own](plans/mounted-place.md) |
| 28 | Ocean Park, Hanoi | 79 MB mounted, 42 MB packed, without the pictures that each game packs for itself | built as `ocean_park_hanoi` from the best of both games, mounted in a test game and drawn by day and night, on 2 January 2027 also at full quality on an M2. [The plan](plans/ocean-park-package.md). It lies in the private `atum-world-assets`, branches `place/ocean-park-hanoi` (82848300) and `packs/ocean-park-hanoi`, and was mounted from there. Left: a repository of its own (asked the owner on 2 January 2027), Novino mounts it, then Wanderlust. Novino pins a branch of Wanderlust until then, which must not be deleted |
| 29 | California, as four packages side by side: Big Sur, Santa Monica, San Francisco, the coast road between them | 718 MB mounted, 466 MB packed, and 14 more stretches of Big Sur of 643 MB | built on 2 January 2027 from Wanderlust a29653e2, without its story, mounted in a test game and drawn beside *Wanderlust*: Big Sur alike, Santa Monica without what *Wanderlust*'s own scripts add. [The plan](plans/california-package.md), which also lists eleven mechanics to take over. They lie in the private `atum-world-assets`, branches `place/california-*` and `packs/california-*`, and were mounted from there. `pack.gd` now packs the pictures of a mounted place: 225 to 270 MB at Big Sur where it was 733 to 869. Left: the 14 stretches lie on a drive that the Acer does not reach, a real graphics chip, and *Wanderlust* mounts it |
| 30 | Veil's three cities | 447 MB | open, after 31 |

## Every game on the current engine

| # | What | State |
| --- | --- | --- |
| 31 | Veil, 798 commits behind. Uses 9 modules. First an export list of what it uses, or the browser game swells from 185 engine files to 614. Then the engine in one step, with pictures before and after. Then its own copies go | open. Nothing in the engine holds it up, `main` at 0191d3ab is the one to take. Veil finishes its films first |
| 32 | Mirasa | on a branch, 2 January 2027: on `main` at 0191d3ab, reviewed there, 72 pairs of pictures alike in Chrome and on a Mac, 27 KB more for a first visit, 0.9 ms more in its open plan on a Mac (cause unknown). It gave up its own cutaway, sharpness and sampler count, 656 lines. Not published, what is live is untouched. It found six faults in our cutaway, `ladder.gd`, `check.py` and `renderer.js`, all repaired in the fifth round. Then its two guards go |
| 32a | `tools/play/web/lighten.mjs`: refuse a picture format that it does not know, and reckon how many maps must shrink before it packs again (108 s for each try on Mirasa's desktop pack) | open, after Novino's browser version brings its changes to the same folder |
| 33 | Wanderlust's older `godot/malibu`, 342 behind. `places/bixby` is current | open |
| 34 | Quality that follows the device is `display/ladder.gd`, off until a game asks, taken from Veil's `game/pace.gd`. Touch controls are `interface/touch.gd`, from Veil's `ui/touch.gd`, without its reading of Veil's game. Building: buttons that a player moves. Left: a hand on a real phone | here. Veil switches |
| 35 | Linting, drawing without a screen, a list of the modules that a game uses for its export, `engine.py` with a light check, offline `store.py`: `tools/play/`. | here. Veil, Novino and Mirasa delete theirs |
| 35a | What a game must know that takes single files and not the whole addon: folders stay as they are (`walking/` needs `underfoot.gd` above it), new roles of a palette (`tools/interior/finishes.py`, 13 in this step) are named in the change log. An acceptance run that goes on where it stopped | Mirasa `foundation/atum/sync.py`, `foundation/acceptance/run.py` | here: [SINGLE_FILES.md](SINGLE_FILES.md), `tools/play/files.py`, `check.py --resume` |
| 35b | No stock Godot picture when a game starts, in any game (the owner, 2 January 2027: "we should also be removing the stock Godot splash screen from all games right") | starters and `package_mac.py` here. Novino and Wanderlust's Malibu have pictures of their own. Veil, Mirasa, and Wanderlust's Bixby and Hanoi started with Godot's and were asked on 2 January 2027. Novino, Mirasa, Bixby and Hanoi name no icon in their project either. *Veil*'s main shows its own name there since 38dc44e4. *Wanderlust*'s released version is rid of it since 2 January 2027 (v-009a25a50c45, its own report). *Mirasa* has it on its branch. The same for any game: `tools/play/start_picture.gd`. Done when each game's released version starts without it |

## Last: does the foundation cover it?

A game keeps its storyline, dialogue and missions, its places and characters, and the numbers that tune them. Mechanics belong here, because
another game can use or adapt them, also when only one game has them today.

36. Bring each existing game onto the foundation, one at a time: Novino, Veil, Wanderlust, then Mirasa. Go through every file that the game still
    has of its own and give it one of four names: *story* (stays), *tuning* (stays, as data), *glue* (stays, as little as possible) or *mechanic*
    (comes here, and gets a row above). Count them. A game is done when no mechanic is left, it plays from start to end by `lab/walker.gd`, and it
    **runs on the best the foundation has**. "No worse than before" is not enough:
    - It is on the current engine, and follows it: each release of the engine is taken up, not skipped.
    - For every system in the [table](../PLAYBOOK.md) that the game has a use for, it uses the best version, switched on. Much of what comes here is off
      until a game asks, so that nothing breaks on the day it lands. An old way still in use is a debt with a row, a reason and a date.
    - The same goes for people, cars, places, light, sound and materials: the best the foundation holds, not what the game started with.
    - Pictures and motion are compared with reality and with the best of the other games, not with the game's own past.
    - When one game gets something better, that goes here and the others take it up.
37. Make a small new story game from the foundation alone, and write down everything that had to be made by hand. Each of those gets a row too.

Where the count starts, Godot code outside the engine copy, tests and tools, on 2 January 2027. Nobody has sorted it into the four names yet:

| Game | Own code | Where most of it is |
| --- | --- | --- |
| Veil | 3,070 KB | `ui`, `game`, `people` |
| Novino | 1,214 KB | `game/place` |
| Wanderlust | 1,074 KB | `godot/malibu` (the older game), `places/bixby/game` |
| Mirasa | 166 KB | `foundation/godot` |

## Nobody has it yet

A signed Mac release. A save a browser player can take along. A test that catches a phone running out of memory. Sound of
scooters in traffic. Buying something from a person. Stalls, flags and steps that lead to the very door.
