# Salt Watch (Veille du Sel)

Second story game example built outside the repository by following [GAME_PLAYBOOK.md](../../../GAME_PLAYBOOK.md) word by word, then checked into `starter/examples/salt_watch/` (text and JSON data only, ~70 KB).

## How it differs from `starter/story/`

- **Setting & palette:** crisp north-sea stone breakwater and whitewashed 3.2 m watchtower (`56.2° N`, `06:45`), slate-navy UI plates with brass-amber accents (`before_ui()`).
- **Languages:** English (`en`) and French (`fr`) with full accents and live switching.
- **Cast:** 3 NPCs (Claire, Henri with an 08:00 schedule shift, Nadia) + player Watchman.
- **Story:** 2 connected missions (`dawn_watch` and `morning_signal`), choice with consequence (`tower` vs `sluice`), opening hours (`08:00–13:00`), structured tide-ledger paper (`interface/leaf.gd` table + stamp), 3 `Cinema.talk` scenes with moods & gestures, delayed fog notice, and 3 lessons with touch variants.
- **Mechanic beyond the sample:** real iron-ladder climbing up to and down from a stacked 3.2 m stone balcony switched on purely by data (`"mechanics": {"climb": true}` in `manifest.json` and `"climbs"` in `place.json`, via `addons/anka_world/story/mechanics/climb.gd` over `walking/climb.gd`), with automatic `climb` key/gamepad/touch action, mid-climb save refusal, and save/reload on top of the tower. `game/main.gd` keeps only its colours, brass lantern cap and fixed-view capture.

Checked by `tests/example_salt_watch.py` in `tests/run.sh light`.
