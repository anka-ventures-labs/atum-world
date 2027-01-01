# interface

What a game needs between its world and the player. The starter uses all of it: copy from there.

| File | Does |
| --- | --- |
| `keys.gd` | One list of what every key does. The game asks it what was pressed, and the hints and the full guide are drawn from the same list. Two things on one key at one time are an error at the start. `code(event)` is the key itself, also in a browser, which calls Shift and 4 "$" |
| `legend.gd` | Rows of keys and what they do as one panel. `show_rows([[["E", "Order"]], [["WASD", "Walk"]]])`. Set `columns` to minimum widths for a table, including inter-column gaps. Use `PackedFloat32Array([0])` to fit any number of columns to their contents. Only a change of rows measures the items. Long labels can make the panel wider than the window, so check `size` after `show_rows` and scale it to fit. `text` holds the same words for checks |
| `marks.gd` | Marks over things that can be used. `show_marks(camera, [{"at": point, "key": "E", "label": "Order", "near": 1.0}])`. Below 1 a mark is a dot that fades with distance. Set `edges = true` to keep off-screen or behind-camera goals at the screen edge with `←`/`→` arrows (holding their side across a two-degree dead band straight behind so they do not flicker) and vertical clamping when looking down or up while ahead; order is preserved. Set `taken` to screen-space `Rect2`s of panels to stay clear of via `plate_of()` and `Marks.beside(one, others, room)`. Leaving `edges = false` and `taken = []` keeps the original on-screen-only behaviour |
| `spots.gd` | What can be done where the player stands: one key, one label, one thing at a time. `offer(id, at, radius, label, does, vars, more)` accepts a `Vector3` or a `Node3D` (followed live, pruned if freed), `more.car` (`"no"`, `"only"`, `"also"`) and `more.first` for priority. `near(at, seated)`, `use(at, seated)`, `drop(id)`, `clear(prefix)` |
| `loc.gd` | Languages as data, with live `changed(lang)` signal. Pass config: `languages`, `tables` (path template with `%s`, folder of `<lang>.json`, or Dictionary), `variables`, `money`, `grouping` (per-language separator string or `{separator, size}` / `{separator, first, rest}`), `caps` (such as `{"[E]": "use"}`), `default_name`, `name_pattern` (tested on `value.to_lower()`), and `saving` (mapping `keep.gd` trouble strings to table keys). `t()`, `pick()`, `format_number()`, `set_language()`, `valid_name()`, `set_player_name()`, `saving()`. Tokens are resolved in one pass over the template only, so inserted text and missing variables never become key bindings |
| `dial.gd` | A small panel for the time of day and the rain, over `lighting/clock.gd` |
| `photo.gd` | Photographs without the panels, into the player's pictures, written on another thread. In a browser each is a download |
| `shutter.gd` | One clean frame of this viewport. Hides overlays for the exposure and puts them back even if the renderer stops |
| `prints.gd` | A local album for each save. Keeps one picture per stamp and the most recent loose photographs |
| `keep.gd` | Saved games: read back before they replace the last one, which stays in reserve. One from a newer version, or that cannot be opened, is never touched. An old one goes through your `upgrade`, and what it lacks comes from `like`, the second argument of `read`. `refuse(slot, why)` keeps a game safe that you cannot use today. `all(slots)` gives every one that can be read, the newest first, and `foreign` reads the files of before |
| `away.gd` | In a browser: tells the game that its page is out of sight, so that it saves and pauses, and turns off the sound meanwhile |
| `curtain.gd` | Dark for a moment, while something jumps |

The game decides what is near, what is allowed and which words to use, in the player's language. No mark is hidden behind a wall, so leave out what the player cannot see.
Key caps show what is printed on the player's keyboard. No gamepad yet. A save holds plain values only, never objects: it is somebody else's file.

## Local photographs

Godot already has viewport readback and a JPEG encoder. Use these with `Keep` when pictures belong in the game. A browser stores them with the other files under `user://` in IndexedDB. Clearing the site's data removes them. They never need a download, an account or access to the player's pictures folder.

```gdscript
var camera := Shutter.new()
var album := Prints.new("user://hike", 24)

func setup():
    add_child(camera)
    camera.taken.connect(keep_picture)

func shoot():
    if not camera.take([hud, finder]): say("Camera unavailable")

func keep_picture(frame: Image):
    if not album.add(frame, {"stamp": "gate", "title": "East Gate"}): return
    var i := album.pages.size() - 1
    title.text = album.pages[i].title
    print_view.texture = ImageTexture.create_from_image(album.image(i))
```

Only call `take` when the world is in view. It returns false when busy, outside the tree or headless. While in the tree it reports one image, or null after two idle frames without a draw. Leaving the tree cancels the shot. A stamp is an optional stable string ID. Pick a capacity with room for every stamp and any extra shots. At capacity the oldest unstamped picture makes way. `add` returns false for a duplicate stamp, a full book of stamps, an empty image or a failed write. `image(i)` returns null if that page has gone or is unreadable.

Each of the 32 slots by default stores one JPEG up to 960 × 540 and 96 KiB, plus up to 240 characters each of title, caption, stamp, date and clock. The active JPEGs use at most 3 MiB. Each slot can have one reserve, with a temporary or damaged file during recovery. Pictures stay outside normal autosaves. Opening reads and checks one slot at a time and retains only the text and page order. Decode just the page on display. Capturing reads a full frame and compresses on the main thread, so use it for stills. `tests/anka_prints.gd -- FOLDER` exercises a survey and portraits. `tests/anka_shutter.gd` checks capture and cancellation. Run the latter with a display to check pixels, or add `--disable-render-loop -- --dark` to test the timeout.

## Panels

A bar with the hour and how one is, round buttons, what comes next, a map that turns, a card about the place, and the speed. Each is a `Control` that is handed plain values as often as you
like and draws only when they have changed. None knows a place, a stage or a file of the game. Sizes are points at 1280 by 720: put them into one `Control` and scale that.

| File | Is handed |
| --- | --- |
| `look.gd` | One look for all: colours, fonts (Barlow, Barlow Condensed and Inter with Vietnamese and Latin-extended fallbacks) and icons, which are paths of an SVG. Change `Look.accent` and the others, add to `Look.icons`, or call `Look.add_fallback(font)` for other scripts before you make the panels |
| `gauges.gd` | `show_state("8:06 AM", [["food", 0.77], ["battery", 0.4]], "$50.00")` |
| `tools.gd` | `show_tools([{"id": "auto", "icon": "wheel", "label": "Autopilot", "key": "G", "on": false}])`. Tells `pressed(id)`. Let a button call what its key calls |
| `cue.gd` | `show_cue("right", "300 ft", "Harbour Street", "Coast road")`. Without an icon it hides |
| `pace.gd` | `show_pace(45, "mph", "D", 0.3, "Electric estate")` |
| `chart.gd` | `show_ground` once: route, water, sand, parks, houses, streets, in metres as x and z. `show_place(at, yaw, along, title, state, below)` every frame. `pins`, `head_for`, `day`, `zoom_by`. `Chart.lanes(net)` makes the streets out of a town's network. The ground is one mesh for each colour, so 2,700 houses cost as much as ten, and nothing is fetched while one plays |
| `titles.gd` | `show_title({"kicker", "title", "body", "grand"}, 0, 3, 0.4)`: a film's title over the picture, with bars, how many follow and a button to leave. The game moves its camera by the same number |
| `card.gd` | `show_card({"kicker", "title", "story", "photo", "credit", "focus"}, "3 / 12 visited")`. Tells `asked("next")` and `asked("back")`. The player folds it to a tab |
| `lesson_card.gd` | A small optional key card (`292` pt wide) that wraps text and emits `dismissed` on click. `present(row, full, cap, fallback_key := "Look", hide_label := "Hide tips")` redraws only when text, key cap or dismiss text changes; `fits()` checks every wrapped line and header against the card width |

`tests/anka_panels.gd -- FOLDER` draws all of them for two invented places. `tests/anka_story_shell.gd` checks `spots.gd`, `marks.gd`, `loc.gd`, `lesson_card.gd` and Vietnamese/Latin-extended glyph coverage in `look.gd` across two invented settings. Whoever shows map data writes its credit beside the map: OpenStreetMap asks for it.

### Fonts and other scripts

The fonts are Barlow, Barlow Condensed and Inter under the SIL Open Font License 1.1: each family lies beside its `LICENSE`, and `fonts/CREDITS.md` records maker, source address, date, licence and SHA-256 of every cut. `tools/play/package_mac.py` puts both into the notices. They are resources made by `tools/fonts.gd`, so that they need no import and a fresh checkout runs at once.

Each of the five Latin base faces (`TITLE`, `STORY`, `LOGO`, `NUMBER`, `PLAIN`) attaches its Vietnamese and Latin-extended cuts from the same family as fallbacks at load time (193,984 bytes added across ten `.res` files), and `Look.inter(weight)` applies the requested `wght` variation to Inter's Vietnamese and Latin-extended fallbacks as well. Latin text hits the base face first and renders unchanged.

For another script (Japanese, Arabic, Korean, Devanagari, and so on), load your own `FontFile` and call `Look.add_fallback(font)` once at startup: it appends the fallback to all five base faces and to every cached or future `Look.inter(weight)` face. `marks.gd` still draws with `ThemeDB.fallback_font`.

### Story shell cost and limits

- `spots.gd`: linear scan over active rows on `near()` / `use()` in the XZ plane (`FLAT`); vertical distance is ignored, so stacked floors need separate spot sets or caller filtering.
- `marks.gd`: `beside()` checks `O(N^2)` candidate corners against `taken` plus earlier marks; fine for a handful of HUD panels and a few goal marks, not for dozens of marks at once. If no free spot fits inside the viewport, `beside()` keeps the clamped starting point.
- `loc.gd`: loads every configured JSON table once at `_init()`. Token rendering scans the template string once with a single compiled `RegEx`; nested placeholders inside substituted values are never expanded. `name_pattern` is matched against `value.to_lower()`, and `format_number()` formats integers only.
- `lesson_card.gd`: fixed width (`292` pt), splits on ASCII spaces (`split(" ", false)`), and skips redraw when text, key cap and dismiss text are unchanged. Scripts without spaces between words need explicit line breaks or a custom wrapper.

### Water on the chart

Use `Chart.water(land.heights, land.water, 2)` for the `water` entry in
`show_ground` when opening a place. The input is a decoded, finite Heights grid.
You can set a different elevation for a lake. A level of `-INF` leaves it dry.
It reads every second sample in this example and always keeps the last column and
row. At full detail omit the third argument.

The chart interpolates water crossings along each sampled row. Where the number
of channels changes, each row covers half of the interval. An island narrower
than the sample spacing can disappear. This is a map layer, unsuitable for
physics and navigation. Keep using the actual land for both. Sampling costs
one pass over the chosen rows and columns. Memory scales with the number of
wet spans, drawn as one mesh. Generate once at arrival and let the chart
rotate it. The caller supplies decks, beaches, walks, buildings and labels.
