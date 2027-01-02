# Moving Novino's screens onto the ones of Atum World

Backlog row 6a. Read from both sides: Novino `feat/living-town-7` at `402b32f` (its `docs/ENGINE_MAIN.md`, "Further candidates for the picture and interface team", and the files in `game/ui/` and `game/place/`) and
`addons/anka_world/interface/` with `story/`. Nothing of Novino was changed. Line numbers below are those of that commit.

Every addition is off until a game sets it. A question with `leave`, a card that waits, a paper of pictures and a menu of rows look and answer as before.

## What was missing, and what does it now

| Novino has | The module had | It has now |
| --- | --- | --- |
| `choice.gd`: six answers beside Leave, −1 for Leave, Escape and the clock | Two to four, and Leave had to be one of them | Any number in a list that scrolls, `way_out` pinned below it, `otherwise: ""` |
| The caller reads `choice._left` to tell Leave from too late, and to reckon a tip | `chosen(id, by)` only | `await ask_for(question)` gives `{"id", "i", "by", "left"}` |
| `close()` before a load leaves whoever waits hanging | The same | `by` is `shut`, so the coroutine ends |
| `card.gd`: full cards that go after 5 to 9 s, and cannot be held | Only the strip went by itself | `passes`, never shorter than it takes to read, with Keep open |
| Chips of money, unlocks and papers, a stamp that lands | Rows of names and values | `gains`, `picture`, `lands` |
| The act behind the last mission of an act | Two calls in a row | `then`, which nobody else's card can get in front of |
| Busted cannot be closed by Escape | Escape closes everything | `least`, at most ten seconds |
| `artifact.gd`: memo, camera still, flyer, notebook, chat, badge, wristband, ledger, keepsake | Pictures and typed pages | `leaf.gd`: fields, stamp, table, chat, badge, `hole`, `bar`, `edge`, `ruled`, `under` |
| `things.gd` lays the same sheet into the world (`reader._sheet`, line 288) | Nothing | `leaf.gd` is a `Control` of its own |
| The title and the reaction around a paper | The title | `about` and `thought` |
| `menu.gd`: a senior in the town beside the page, name with a count and a check, hair, clothes, practice whose arena the camera looks at, a large title at the left or right | Rows, slots, credits | `figure`, `write`, `pick`, `lit`, `compose` |
| The sandbox asks the story once a picture, and waits for an orbit, a film and a second card | A signal, and a callback for each | `{"show", "while", "after"}`, `waits`, asking without a signal |
| No journal. `acquired`, `inspected`, `learned` in the story, `moves.json` | Papers and lessons from `line.gd` | `moves`, `taken()`, `asks`, `new`, `seen` |

## File by file

| Novino file or block | On the switch | Instead |
| --- | --- | --- |
| `game/ui/choice.gd` | Delete | `interface/choice.gd` with `holds = false`, as the town goes on behind a question |
| `game/place/activities.gd` `_ask` (128) | Keep the function, change its three lines | See [Questions](#questions). The two that read `sandbox.choice._left` (200, 270) read `told.by` and `told.left` |
| `game/place/missions.gd` (409, 603, 1090) | Change the calls | The same. These have no Leave today, so they get neither `leave` nor `way_out` |
| `game/ui/card.gd` | Delete | `interface/story_card.gd` and one function of about thirty lines that turns a mission, an act, an arrest and a bout into a card. It stays in Novino, for it knows `missions.json` |
| `game/ui/artifact.gd` | Delete | `interface/paper.gd` and one function that turns a row of `artifacts.json` into a page. See [Papers](#papers) |
| `game/place/things.gd` `_sheet` (282) | Change one line | `leaf.write(page_of(entry))` into its `SubViewport`. `across` is the width in pixels |
| `game/ui/menu.gd` | Delete | `interface/menu.gd` and the pages as data. `settings.gd` and `settings_screen.gd` for its settings |
| `game/ui/side.gdshader`, `game/ui/pier.png` | Delete with the menu, once nothing else names them | `compose.ground`, `menu.backdrop` |
| `game/place/sandbox.gd` from `var event := story.presentation()` (770) to the end of `_closes`, and `_token`, `_finished`, `_card_closed` | Delete | `presenting.gd`. See [The queue](#the-queue) |
| `game/ui/picture.gd` | **Stays** | Its drawings (`gate_camera`, `class_photo`, the haircuts) are Novino's. Hand them over as a Callable that makes a `Control` |
| `game/ui/kit.gd`, `hud.gd`, `workshop.gd` | **Stay** | They draw the panels of play and the workshop. They are not part of this row |
| `game/place/story.gd` | **Stays** | `presentation()` and `finish(token)` are what `presenting.gd` asks for. The saves do not change |

## Questions

```gdscript
func _ask(question, answers: Array, options := {}) -> int:
	var asked := {"ask": question, "way_out": "hud.prompt.leave", "vars": options.get("vars", {}), "options": []}
	if options.has("over"): asked.over = options.over
	if options.has("seconds"): asked.merge({"seconds": options.seconds, "otherwise": ""})
	for i in answers.size():
		asked.options.append({"id": str(i), "text": answers[i].text, "note": answers[i].get("note", ""), "shut": not answers[i].get("on", true)})
	told = await sandbox.choice.ask_for(asked)
	return told.i
```

`told.by` is `left` for Leave and `time` for too late. The test of `_left` in the class (200) becomes `if told.by != "time": return false`.
A player who takes twice the time in the settings has up to 24 seconds left of 12, and the café pays by the seconds that are left. Use `minf(told.left, 12.0)` there, or `"strict": true`, which no setting lengthens. The first is kinder.

## Cards

| Novino | Card |
| --- | --- |
| `show_mission_complete(mission, gained)` | `{"kicker": "hud.mission_complete", "title": mission.title, "note": mission.stinger, "passes": 6.0, "gains": [{"icon": "coin", "says": "hud.vnd", "vars": {"amount": n}}, {"icon": "flag" or "text", "says": title}], "then": act card or null}` |
| `show_act_complete(act, 6, ending)` | The card in `then`: `{"kicker", "title", "note", "grand": true, "passes": 6.0}` |
| `show_act(act)` | `{"kicker": act.name, "title": act.title, "note": act.line, "passes": 9.0}` |
| `show_busted(kind, fine, seconds)` | `{"title", "note", "vars": {"fine": n}, "accent": Look.danger, "lands": true, "least": seconds, "passes": seconds}` |
| `show_bout(won, place, title, note)` with 3600 s | The same words without `passes`: it waits until somebody goes on. The arena calls `drop()` when it takes the card away itself |

Look at `+` before a sum: Novino puts it there in code, the card shows what the words say. Put it into `hud.vnd` of the chip, or into a key of its own.

## Papers

The nine were put through `leaf.gd` in a script outside both repositories, with the words of `artifacts.json` in Vietnamese. Each has all of its words, and none needed anything beyond this:

| `kind`, `visual` | Page |
| --- | --- |
| all | `heading`, `stamp`, `ground`, `ink`, `accent` and `wide` from `SHEETS`, `round` 22 or 4. Of the paper: `title`, `about`, `thought` from `reaction` |
| `memo`, `keepsake`, `ledger` | `bar: true` |
| `flyer`, `pass`, `chat_print` | `edge: accent`. The flyer also `middle: true`, the pass `hole: true` |
| rows with `label` and `value` | `fields`, with `mark` |
| `columns` | `table: {"columns", "rows": [{"cells", "mark"}], "right": [1]}` |
| `chat_print` | `chat`. Split `label` at ` (` into `who` and `when`. `own` is whoever writes first |
| `notebook` | `ruled: true`, and `under` for the margin and the two stains |
| `cctv_still`, `polaroid_and_ticket` | `image: func(room): return Kit.picture(room, Picture.gate_camera)`, and `image_says` |
| `sign` | `sign`, and `sign_face` for the slanted type |

`paper.opened` is Novino's `inspected`: connect it to `story.inspect_artifact`. `put_away` is its `closed`. In the world a chat shows all its lines at once, as `there` of a sheet is −1.

## The title, the senior and practice

```gdscript
menu.pages.title = {"rows": ["continue", "new", {"id": "practice", "says": "menu.practice"}, {"id": "language", "says": "menu.language"}, "settings", "quit"],
	"compose": {"side": "left", "size": 76, "over": "", "note": "game.subtitle", "shade": func(): return 0.32 if been else 0.0}}
menu.pages.new = {"says": "custom.title", "figure": true, "rows": [
	{"id": "name", "write": true, "says": "custom.name", "value": loc.t("custom.name_default"), "most": 12, "offers": [...]},
	{"id": "hair", "says": "custom.hair", "pick": [{"id": "crop", "says": "...", "picture": func(room): return portrait("crop", room)}, ...]},
	{"id": "outfit", "says": "custom.outfit", "pick": [{"id": "uniform", "says": "...", "colours": Picture.OUTFITS.uniform}, ...]},
	{"id": "start", "main": true, "needs": ["name"]}]}
menu.pages.practice = {"rows": [{"id": "sapphire4", "says": "arena.sapphire4", "icon": "fist"}, ...]}
```

- `changed` is its `worn`: `vista.wear(menu.values.hair, menu.values.outfit)`. `lit("practice", id)` turns the camera to the arena. `picked` stands for the five signals of before.
- `figure: true` leaves the town undarkened at the left, as now. `figure_room()` says where the senior must stand, also in an upright window, where that is above the page. Move the camera by it.
- A name is checked by `loc.valid_name`, which Novino's `name_pattern` in `interface/loc.gd` already feeds. Names for a gamepad are new: somebody has to choose a few.
- Four hair drawings use `Picture.HAIRS`. They and the four outfits need names in both languages, as a colour alone says nothing to a screen reader.

## The queue

```gdscript
presenting = Presenting.new(story, {
	"card": {"show": func(event): card.show_card(mission_card(event.id)), "while": card.busy},
	"stinger": {"show": begin_orbit, "while": func(): return not _orbit.is_empty(), "after": func(): show_player(false)},
	"scene": {"show": func(event): return scenes.play(event) or scenes.talk(story.dialogue(event.id), _where(event)), "while": scenes.playing}},
	{"waits": func(): return menu.visible or paper.is_open() or arena.state != "" or street.state != ""})
```

It is asked once a picture, so `story.gd` needs no signal. The kinds that Novino's queue holds must all be named, or be handled at `unknown`. On a load: `presenting.cancel()`, close the screens, restore the story, `presenting.go_on(true)`.

## A journal, if Novino wants one

That is a decision about the game and not part of the switch. What it would take:

```gdscript
journal.papers = func(): return Journal.taken(artifacts, story.acquired, {"pages": func(row): return [page_of(row)], "note": "about", "new": func(row): return not story.inspected.has(row.id)})
journal.moves = func(): return Journal.taken(moves, story.learned, {"title": "name", "text": "line", "note": "coach_tip", "group": "discipline", "actions": func(row): return caps_of(row.keys)})
journal.seen.connect(func(section, id): if section == "papers": story.inspect_artifact(id))
```

Looking at a paper pays what it `gives`, so decide first whether reading its row in the book counts as having looked.

## Order, and what to look at

1. Papers. They change no flow, and the sheets in the world come with them.
2. Questions, then cards, then the queue, each with a load in the middle of every kind.
3. The title and the senior last, for the camera has to follow `figure_room()`.

Look at each on an upright and a lying phone. Novino's own screens were made for a window of 1280 by 720, so there is nothing to compare them with there.

## Not proven

- Novino has not been switched, and none of this has been played in it. The code above was written against its source and not run there, apart from the nine papers.
- No real phone, gamepad, television or screen reader has shown the new screens, only their events and sizes.
- The pages of this plan call words of Novino's tables that may not exist. Its own check of words finds them.
