# California Place Packages · Extraction Plan & Cut

> Source repository (read-only): `https://github.com/minhnkn22/wanderlust`, branch `main`,
> commit `a29653e2ee47ba3de5da93e102aad0eadeb07d7d` (`2027-01-02`, PR #129).
> Pattern followed: [ocean-park-package.md](ocean-park-package.md).
> Atum World base: `integrate/fourth-round` (`efb5c4e4`).

This document defines the exact cut between **place**, **story**, and **shared foundation** for California
in Wanderlust (`places/bixby` and the older `godot/malibu` + `godot/regions/malibu_*`), decides the package
topology from code and size budgets, lists Wanderlust scripts that are really reusable mechanics for the
Atum World backlog, specifies the engine repairs required before mounting, and lays out the migration path
for Wanderlust and for any other game setting a story in California.

---

## 1. Package Split Decision: Four Sibling Packages

A single monolithic California package would weigh **~1.24 GB raw (~915 MB packed)** across ~4,600 files
and 30+ `store.py` archives (counting all 17 Big Sur stretches, Santa Monica, San Francisco, and the
coastal `ProfileRoad` approaches). The code and target budgets rule out one package:

1. **Phone and browser memory/download budgets**: iOS WebKit enforces a ~2 GiB page + GPU ceiling;
   Atum World's `tools/play/web/shelf.js` caps its local OPFS pack cache at 80 MiB LRU; `places/bixby/tools/story_web.py`
   splits Santa Monica into 7 residential packs (`sm_homes`, `sm_homes_2..7`, 129.8 MB total) and loads at most
   2–3 stretches at a time (`max_stretches` in `onward/road.gd`). Shipping Santa Monica's 136 MB of residential
   blocks and 51 MB of interior venues to a game that only drives Highway 1 at Big Sur—or shipping 800 MB of Big Sur
   stretches to a game set on Bush Street in San Francisco—breaks browser/mobile packaging and forces huge unused downloads.
2. **Independent coordinate frames and loaders**: the four regions share no origin, no terrain mesh, and
   use different Atum World loaders:
   - Big Sur Highway 1: `onward/road.gd` (17 stretches, Bixby zero `36.37125 N, 121.90275 W`, NAVD88).
   - Santa Monica: `streets/town.gd` + parcel streaming (`sm_streets`), origin `34.0207775 N, 118.461037 W`, NAVD88.
   - San Francisco: `onward/road.gd` single stretch (`sf_fort`, `37.8095 N, 122.4747 W`) + `streets/town.gd` (`sf_bush`, `37.79025 N, 122.4098 W`).
   - Coast Approaches (Santa Monica → Malibu → Gorda, Big Sur → Monterey → SF): `onward/profile_road.gd` (`through/{south,central,north,city}`) + Malibu Pier/Lot/Road.
3. **Cross-package sharing is clean**: `sf_fort` only shares two plant kinds (`coyote`, `cypress`) and four ground scans
   with Big Sur; carrying those small subset assets (or mounting `california_big_sur` beside `california_san_francisco` via
   `Place.find()`) keeps every package self-contained when mounted alone and zero-conflict when all four mount side by side.

We therefore cut California into **four sibling packages** mounted side by side under `res://places/<id>/`:

| Package repo (`~/places/...`) | Place `id` | Contents | Git size (incl. `sources/`) | Mounted size (files) | Available packs (packed / raw) | Unavailable carried-over packs |
| --- | --- | --- | ---: | ---: | ---: | --- |
| `california-big-sur` | `california_big_sur` | 3 Git stretches (`bixby`, `little_sur`, `point_sur`), 14 stretches' Git `houses/`+`roadside.json`+`swell.*`, `far.*`, `plants/big_sur`, 15 CC0 Poly Haven scans, cleaned `place/road/views/services.json`, `sources/` | 44.62 MB (529) | 251.90 MB (2,249) | 6 packs: 220.96 MB / 239.23 MB | 14 stretch packs (`big_creek`..`willow_creek`, 583.15 MB packed / 643.39 MB raw) carried byte-for-byte in `store.json` as `optional_packs` (`store_strip: "game/"`); 14 `*_map` packs in `sources/store.sources.json` |
| `california-santa-monica` | `california_santa_monica` | `sm` town, `sm_berkeley`, `sm_bluff`, `sm_sea`, `sm_streets`, `sm_street*`, `sm_houses*`, `sm_homes`+`sm_homes_2..7`, `sm_plants`, cleaned `sm_dewey` (house + street block, no host), cleaned `sm_bubueys` (café architecture + lane + trees + plants + scans, no guests/menu/cast), `sources/` | 13.58 MB (462) | 282.07 MB (1,243) | 12 packs: 76.93 MB / 282.06 MB | None (split into 12 packs so games can use `--pack` to mount core streets without all 7 `sm_homes` packs) |
| `california-san-francisco` | `california_san_francisco` | `sf_fort` (Golden Gate Bridge + Fort Point + sea wall + Marin hills), `sf_bush` (700 block + 43 row fronts + dress), cleaned `sf_golden_gate` (775 Bush St front + lobby + upper room + procedural art), `sf_bush/{plants,scans}`, `sources/` (excluding reference photos) | 2.90 MB (64) | 34.30 MB (181) | 4 packs: 21.97 MB / 34.30 MB | None (fits mobile/web standalone) |
| `california-coast-approaches` | `california_coast_approaches` | `through/{south,central,north,city}`, `appearance.json`, `connections.json`, cleaned `registration.json`, cleaned `malibu_landing` (no `photo_stop`), `malibu_parking`, `malibu_road`, `plants/southern_coast`, `pacific_light.json` + `skies/{low,high}.webp`, `sources/through/` | 5.84 MB (72) | 150.19 MB (670) | 7 packs: 145.66 MB / 150.13 MB | None (split by leg: `through_{south,central,north,city}`, `malibu`, `plants`, `skies`) |

---

## 2. Complete Cut Inventory

Rule applied everywhere: **what stands there whoever comes by is the place** (road, ground, bridges, houses, shops,
plants, sea, sky/light, public room architecture & furniture, geographic service coordinates); **who is there, what
they say, what they want, what they sell, and what happens is the story**; **generic cars, people, shaders, audio,
boulders, charging posts, and runtime systems already live in Atum World**.

### 2.1 `places/bixby/game/data/`

| Path | Size / Files | Verdict | Package / Destination | Why & Split Rule |
| --- | --- | --- | --- | --- |
| `data/place.json` | 3.6 KB (1) | **Place (split)** | `california_big_sur` (`data/place.json`) | Lat/declination/sea/look/sights/roadside/hills are place facts; rewrite `res://assets/plants/big_sur` and `res://data/far` to package-relative paths (`assets/plants/big_sur`, `data/far`). Drop game-specific `cars: 26` and `calls` audio path into Wanderlust overlay (or keep `calls` as foundation asset ref in game). |
| `data/road.json` | 5.1 KB (1) | **Place** | `california_big_sur` (`data/road.json`) | Ordered 17-stretch Highway 1 geometry & join offsets from `tools/landscape/onward.py`. |
| `data/views.json` | 9.0 KB (1) | **Place** | `california_big_sur` (`data/views.json`) | Named fixed camera viewpoints along Bixby, Little Sur, Point Sur and south stretches; pure geometry for verification and rendering. |
| `data/services.json` | 25.7 KB (1) | **Place (cleaned)** | `california_big_sur` (`data/services.json`) | OSM ODbL 1.0 geographic coordinates & service kinds (`restroom`, `fuel`, `charge`, `water`, `food`, `lodging`) projected into the 15 stretches. Keeps geographic `id`, `stretch`, `at`, `lat`, `lon`, `services`, `radius`, `osm`. Wanderlust's invented display brand names (`Redwood Fuel`, etc.) remain neutral geographic labels or can be overlaid by any game. |
| `data/far.{bin,json,webp}` | 2.97 MB (3) | **Place** | `california_big_sur` (pack `far`) | 10 m USGS 3DEP + Sentinel-2 distant coastal hills around Bixby. Exclude `far.webp.import`. |
| `data/stretches/bixby/` | 31.84 MB (493) | **Place** | `california_big_sur` (pack `bixby` + Git `houses/`, `roadside.json`, `swell.*`) | Full Big Sur stretch #1 (Bixby & Rocky Creek Bridges). Strip `.import`/`.uid`. |
| `data/stretches/little_sur/` | 33.84 MB (587) | **Place** | `california_big_sur` (pack `little_sur` + Git `houses/`, `roadside.json`, `swell.*`) | Full Big Sur stretch #2 (Little Sur River Bridge). Strip `.import`/`.uid`. |
| `data/stretches/point_sur/` | 51.48 MB (1052) | **Place (cleaned)** | `california_big_sur` (pack `point_sur` + Git `houses/`, `roadside.json`, `swell.*`) | Full Big Sur stretch #3 (Point Sur Lightstation & Naval Facility). **Exclude stray `point_sur/town2t00782p/` (104 temp files, 3.05 MB)** committed accidentally in Wanderlust, plus `.import`/`.uid`. |
| `data/stretches/{big_creek,big_sur,esalen,gamboa,gorda,kirk_creek,lucia,mcway,molera,nepenthe,pacific_valley,partington,plaskett,willow_creek}/` | 9.91 MB Git (140 files) + 611.6 MB in store | **Place (carried-over packs)** | `california_big_sur` (Git holds `houses/`, `roadside.json`, `swell.*`; `store.json` carries all 14 pack entries & SHA-256 hashes unchanged as `optional_packs` with `store_strip: "game/"`) | The 14 `.tar.xz` archives live on an unreachable drive. Keeping their exact `store.json` records (immutable tar paths `game/data/stretches/<id>/...`, `contents`, `sha256`) means those packs mount with zero rebuild as soon as a machine has the store. |
| `data/cast.json` | 2.9 KB (1) | **Story** | Stays in Wanderlust | Wanderlust's characters, names, roles, dialogue traits. |
| `data/journey.json` | 38.3 KB (1) | **Story** | Stays in Wanderlust | Chapter progression, checkpoints, stamps, opening/closing cards, trip narrative. |
| `data/traveller.json` | 3.1 KB (1) | **Story** | Stays in Wanderlust | Player avatar customization presets for Wanderlust. |
| `data/words.json` | 7.9 KB (1) | **Story** | Stays in Wanderlust | Wanderlust UI strings, dialogue lines, menu descriptions. |

### 2.2 `places/bixby/game/data/story/` & `game/data/venues/`

| Path | Size / Files | Verdict | Package / Destination | Why & Split Rule |
| --- | --- | --- | --- | --- |
| `data/story/sm/` | 29.45 MB (956) | **Place** | `california_santa_monica` (pack `sm_town`) | 3.5 km Santa Monica town mesh/network (Dewey St → 23rd → Ocean Park → 28th → Stewart → Nebraska → Berkeley). |
| `data/story/sm_berkeley/` | 226.6 KB (24) | **Place** | `california_santa_monica` (pack `sm_streets_core`) | Town block around Berkeley Street (22 streets, 25 buildings). |
| `data/story/sm_bluff/` | 1.33 MB (3) | **Place** | `california_santa_monica` (pack `sm_streets_core`) | Santa Monica Palisades bluff relief mesh. |
| `data/story/sm_sea/` | 1.34 MB (4) | **Place** | `california_santa_monica` (pack `sm_streets_core`) | Santa Monica Bay bathymetry/sea mesh. |
| `data/story/sm_streets/` | 1.67 MB (8) | **Place** | `california_santa_monica` (pack `sm_streets_core`) | Parcel index, road network, and street corridor metadata. |
| `data/story/sm_street/`, `sm_street_olympic/`, `sm_street_shore/` | 8.23 MB (9) | **Place** | `california_santa_monica` (pack `sm_streets_core`) | Surveyed street ground/kerb geometry for Dewey–Berkeley, Olympic Blvd, and Ocean Ave/Incline. |
| `data/story/sm_houses/`, `sm_houses_olympic/`, `sm_houses_shore/` | 11.29 MB (16) | **Place** | `california_santa_monica` (pack `sm_streets_core`) | Surveyed roadside houses along the three corridors. |
| `data/story/sm_homes/`, `sm_homes_2..7/` | 130.18 MB (14) | **Place** | `california_santa_monica` (7 packs `sm_homes_1`..`sm_homes_7`) | 1,028 lidar-measured Santa Monica house/yard blocks streamed 2–3 stretches at a time. Splitting into 7 packs lets mobile/web or small games omit unused parcels via `--pack`. |
| `data/story/sm_plants/` | 16.76 MB (46) | **Place** | `california_santa_monica` (pack `sm_plants`) | 939 City of Santa Monica street trees (13 species, CC0 leaves/bark, ODC-BY 1.0 tree inventory). |
| `data/story/sm_dewey/` | 31.25 MB (46) | **Place (split)** | `california_santa_monica` (pack `sm_dewey`) | Bend of Dewey St (`block.glb.bin`, `homes.glb.bin`, `ground.bin`, `plants/`, surveyed textures). **Exclude `sm_dewey/host/` (820 KB, 5 files)**—the host NPC character belongs to Wanderlust's story. Strip `.import`. |
| `data/story/sm_bubueys/` | 14.61 MB (34) | **Place (split)** | `california_santa_monica` (pack `sm_bubueys`) | Café architecture, court, furniture, baked lightmaps, lane, trees (`room.*`, `yard.*`, `lane.*`, `room_light/`, `trees/`, procedural textures). **Split**: drop `menu.json` (1.2 KB, Wanderlust dishes/prices) and strip `people`, `guests`, `cars` from `place.json` into Wanderlust's overlay (`place.gd`). Strip `.import`. |
| `data/story/sf_fort/` | 8.73 MB (51) | **Place** | `california_san_francisco` (pack `sf_fort`) | Golden Gate Bridge (`bridge/`), Fort Point brick fort (`fort/`), stretch `fort_point/`, sea wall boulders (`shore/`), `road.json`, `place.json` (rewrite `res://data/story/sf_fort/bridge` → `data/sf_fort/bridge`, `res://assets/plants/big_sur` → `assets/plants/sf_fort`). |
| `data/story/sf_bush/` | 7.09 MB (75) | **Place** | `california_san_francisco` (pack `sf_bush`) | 700 block of Bush St town, 43 row fronts (`row.glb.gz.bin`), kerbside dress (`dress.glb.gz.bin`), buildings & street network. Strip `.import`. |
| `data/story/sf_golden_gate/` | 9.01 MB (33) | **Place** | `california_san_francisco` (pack `sf_golden_gate`) | 775 Bush St hotel front, lobby, upper room, baked lightmaps, procedural wall prints (`pictures/`), `place.json` (rewrite `town`/`row` paths to package-relative). Strip `.import`. |
| `data/story/malibu_landing/` | 921.9 KB (5) | **Place (split)** | `california_coast_approaches` (pack `malibu`) | Malibu Pier mesh, planks, palms, signs, `place.json`. **Split**: strip `photo_stop: "cross-creek"` from `place.json` into Wanderlust overlay. |
| `data/story/malibu_parking/` | 906.1 KB (1) | **Place** | `california_coast_approaches` (pack `malibu`) | Surveyed Malibu Pier car park layout (`lot.json`, kerbs, bays, markings). |
| `data/story/malibu_road/` | 429.8 KB (2) | **Place** | `california_coast_approaches` (pack `malibu`) | Calibrated NOAA worn pavement strip (`worn.json`, `worn.webp.bin`) reused across approach roads. |
| `data/story/pacific_light.json` | 15.8 KB (1) | **Place** | `california_coast_approaches` (`data/pacific_light.json`) | California coastal marine-layer/sunlight table + OSM coastline polygon. |
| `data/story/town/` | 80.2 KB (13) | **Story / Dev Test** | Excluded (stays in Wanderlust) | Synthetic test street (`model` town fixture, not a real California place). |
| `data/venues/sm_dewey.json` | 2.0 KB (1) | **Place + Story (split)** | `california_santa_monica` (`data/venues/sm_dewey.json`) | **Place**: `id`, `kind`, `name`, `address`, `area`, `letter`, `scene`, `at`, `yaw`, `reach`, `rooms`, `heard`, `way_out`. **Story overlay**: `welcome`, `action_label`, `shell`, `outside`. |
| `data/venues/sm_bubueys.json` | 12.0 KB (1) | **Place + Story (split)** | `california_santa_monica` (`data/venues/sm_bubueys.json`) | **Place**: `id`, `kind`, `name`, `address`, `area`, `letter`, `scene`, `at`, `reach`, `skip_floors`, `hours`, `rooms`, `heard`. **Story overlay**: `staff` ("Sunny"), `welcome`, `action_label`, `default_order`, `default_tip`, `menu`, `shell`. |
| `data/venues/sf_golden_gate.json` | 569 B (1) | **Place + Story (split)** | `california_san_francisco` (`data/venues/sf_golden_gate.json`) | **Place**: `id`, `kind`, `name`, `address`, `area`, `letter`, `sign`, `scene`, `at`, `yaw`. **Story overlay**: `staff` ("Ellis"), `guest_print`, `breakfast`, `welcome`, `approach`, `action_label`, `shell`. |

### 2.3 `places/bixby/game/data/through/`

| Path | Size / Files | Verdict | Package / Destination | Why & Split Rule |
| --- | --- | --- | --- | --- |
| `data/through/south/` | 68.21 MB (362) | **Place** | `california_coast_approaches` (pack `through_south`) | Highway 1 `ProfileRoad` stretches Santa Monica → Malibu → Gorda. |
| `data/through/central/` | 14.08 MB (62) | **Place** | `california_coast_approaches` (pack `through_central`) | Highway 1 `ProfileRoad` stretches Big Sur north → Carmel / Monterey. |
| `data/through/north/` | 43.46 MB (188) | **Place** | `california_coast_approaches` (pack `through_north`) | Highway 1 `ProfileRoad` stretches Santa Cruz → Half Moon Bay → SF edge. |
| `data/through/city/` | 2.37 MB (14) | **Place** | `california_coast_approaches` (pack `through_city`) | San Francisco approach stretches into Fort Point / Bush St. |
| `data/through/appearance.json` | 9.5 KB (1) | **Place** | `california_coast_approaches` (`data/through/appearance.json`) | Road surface, markers, street lighting, ground reflectance, and roadside cover parameters. Rewrite `wear.sheet` to package-relative `data/malibu_road/worn.json`. |
| `data/through/connections.json` | 2.0 KB (1) | **Place** | `california_coast_approaches` (`data/through/connections.json`) | Stretch-to-stretch handoff geometry between the four approach legs and Big Sur / SM / SF. |
| `data/through/registration.json` | 21.5 KB (1) | **Place (split)** | `california_coast_approaches` (`data/through/registration.json`) | **Place**: `version`, `ends`, `aprons`, geographic `services` (with `estimated` flag). **Story overlay**: `marks` (Wanderlust photo-stop captions like `"Salt air opens up..."`). |

### 2.4 `places/bixby/game/assets/`

| Path | Size / Files | Verdict | Package / Destination | Why |
| --- | --- | --- | --- | --- |
| `assets/cars/*` (6 cars) | 44.59 MB (48) | **Already in foundation** | Atum World `assets/cars/` | Shared vehicles installed via `engine.py add`. Never duplicated into place packages. |
| `assets/forecourt/charging_post/` | 871.6 KB (4) | **Already in foundation** | Atum World `assets/forecourt/` | Generic 1.68 m unbranded charging post already in foundation. |
| `assets/people/{lookout,players}/` | 17.10 MB (60) | **Already in foundation** | Atum World `assets/people/` | Generic Rocketbox pedestrians/players installed via `engine.py add`. |
| `assets/sounds/{cafe,central_california,everyday,falling_water}/` | 9.81 MB (21) | **Already in foundation** | Atum World `assets/sounds/` | Shared engine sound packs installed via `engine.py add`. |
| `assets/stones/boulders/` | 4.96 MB (14) | **Already in foundation** | Atum World `assets/stones/` | Shared Poly Haven boulder pack installed via `engine.py add`. |
| `assets/plants/big_sur/` | 16.98 MB (32) | **Place** | `california_big_sur` (pack `plants`) | Big Sur species (`coyote`, `sage`, `redwood`, `tall_redwood`, `cypress`, `alder`, `fern`); subset (`coyote`, `cypress`) also usable by `california_san_francisco` (either mounted beside Big Sur or packed as `sf_fort` plants subset). |
| `assets/plants/southern_coast/` | 11.16 MB (27) | **Place** | `california_coast_approaches` (pack `plants`) | Southern California coastal species (`blue_gum`, `pine`, `sycamore`, `live_oak`, `laurel_sumac`, `cypress`, `fan_palm`, `date_palm`). |
| `assets/scans/polyhaven.json` | 14.6 KB (1) | **Place** | `california_big_sur` (`assets/scans/polyhaven.json` + restored CC0 `scans` pack) | Pins 15 CC0 Poly Haven terrain/bridge/house scans (`grass_ground`, `dry_ground_rocks`, `rock_face_03`, `aerial_rocks_02`, `forest_leaves_04`, `clean_asphalt`, `concrete_wall_008`, `gravel_road`, `roof_slates_03`, `rustic_stone_wall_02`, `sandstone_blocks_05`, `seaworn_stone_tiles`, `weathered_brown_planks`, `weathered_plank_siding`, `weathered_planks`). Restored via `tools/polyhaven.py restore` and packed into `scans` so Big Sur renders standalone without network access. |
| `assets/story/sf_bush/{plants,scans}/` | 2.85 MB (38) | **Place** | `california_san_francisco` (pack `sf_bush_assets`) | Bush St street trees (3 species) and 4 CC0 Poly Haven scans (`asphalt_04`, `concrete_floor_worn_001`, `walnut_veneer`, `white_stucco_02`). Strip `.import`. |
| `assets/story/sm_bubueys/plants/`, `scans/` | 3.73 MB (66) | **Place** | `california_santa_monica` (pack `sm_bubueys`) | 12 courtyard plant species + 6 CC0 Poly Haven scans (`asphalt_04`, `concrete_floor_worn_001`, `corrugated_iron_03`, `painted_plaster_wall`, `weathered_brown_planks`, `white_planks_clean`). Strip `.import`. |
| `assets/story/sm_bubueys/guests/` | 0.97 MB (6) | **Story** | Stays in Wanderlust | Three seated café patrons (`f03`, `f13`, `m06`) specific to Wanderlust's breakfast chapter. |

### 2.5 `places/bixby/game/story/` and Top-Level `places/bixby/game/*.gd`

| Path | Size / Lines | Verdict | Package / Destination | Why |
| --- | --- | --- | --- | --- |
| `game/story/places/sm_dewey/` (assets: `room.glb`, `hall/room.glb`, baked lightmaps, CC0/procedural textures & room shaders) | 19.79 MB (98) | **Place (assets only, cleaned)** | `california_santa_monica` (pack `sm_dewey_rooms`) | Interior geometry, baked lighting, and surface shaders of the Dewey Street guest room & hall. Strip `.import` and **exclude `host.gdshader`** (host NPC shader belongs to Wanderlust). |
| `game/story/places/sm_dewey_block/*.gdshader*` | 2.3 KB (4) | **Place (shaders)** | `california_santa_monica` (`shaders/sm_dewey_block/`) | Surface shaders for the Dewey Street block foliage/fences/props. |
| `game/story/places/pier.gdshader` | 5.1 KB (1) | **Place (shader)** | `california_coast_approaches` (`shaders/pier.gdshader`) | Pier timber/concrete/rail shader paired with `malibu_landing/pier.bin`. |
| `game/story/skies/{low,high}.webp`, `CREDITS.md` | 1.69 MB (3) | **Place** | `california_coast_approaches` (`assets/skies/`) | Half-res CC0 cloud decks paired with `pacific_light.json`. Strip `.import`. |
| `game/story/pacific_veil.gdshader` | 6.0 KB (1) | **Mechanic (backlog)** | Stays in Wanderlust for now; backlog for Atum World `sky` | Coastal marine-layer aerial veil shader; reusable mechanic, not place data. |
| `game/story/traveller/` (13 files, 116 KB) & `traveller.gd` | 135 KB | **Story** | Stays in Wanderlust | Wanderlust's player figure customizer and textures. |
| `game/story/{album,album_page,cast,counter,hands,hud,lesson,plate,words}.gd`, `shells/` | ~85 KB | **Story** | Stays in Wanderlust | Wanderlust's photo album, NPC cast, café ordering counter, steering hands, HUD, driving lessons, licence plates, dialogue words. |
| `game/{main,story,journey,ears,hud,older}.gd`, `game/story/{through,pilot,wayside,pacific_light,heard,shell,approach}.gd`, `game/story/places/*.{gd,tscn}` | ~320 KB | **Story / Mechanics (backlog)** | Stays in Wanderlust for now; mechanics listed in §4 | Scripts are NEVER copied into place packages or into the foundation in this change. Venue `.tscn` wrappers currently hardcode `res://story/places/...` scripts, so the packages carry the clean `.glb`/`.json`/textures/shaders while games assemble or instantiate them via `place.gd`. |

### 2.6 `places/bixby/sources/`

| Path | Size / Files | Verdict | Package / Destination | Why |
| --- | --- | --- | --- | --- |
| `sources/rebuild.sh`, `far*.json`, `houses.json`, `plants.json`, `services.py`, `tracks.py`, `validate_services.gd`, `leaves/`, `road/`, `stretches/<17 big sur>/` | ~31.7 MB | **Place recipe (`sources/`)** | `california_big_sur` (`sources/`, NOT in `holds`) | Rebuild recipe and survey metadata for Big Sur. **Exclude** `sources/road/views/*.jpg` (dev render snapshots, optional/redundant) and keep `*_map` `.osm` packs in `store.sources.json` (dev-only). |
| `sources/streets/{sm,sm_coast}/`, `sources/venues/{sm_dewey,sm_bubueys,streetside.py}` | ~13.7 MB | **Place recipe (`sources/`)** | `california_santa_monica` (`sources/`, NOT in `holds`) | Rebuild scripts, lidar DEMs, OSM cuts, and `plan.json` for Santa Monica, Dewey St, and Bubuey's. Exclude `sm_bubueys/views/*.jpg` render snapshots if not needed, and exclude `sm_dewey/host.py` (story cast). |
| `sources/stretches/sf_gate/`, `sources/streets/sf_bush/`, `sources/venues/sf_golden_gate/` | ~6.4 MB | **Place recipe (`sources/`)** | `california_san_francisco` (`sources/`, NOT in `holds`) | Rebuild recipes for Golden Gate/Fort Point, Bush St, and 775 Bush St. **Exclude `sources/stretches/sf_gate/views/photos/`** (2 Wikimedia Commons reference photographs: `fort_point_view_caryxz5_cc0.jpg` and `gg_ftpoint_bridge_2_david_ball_cc_by_2_5.jpg`) per AGENTS.md §6 ("Photographs that only carry measurements stay out of Git and out of builds"). |
| `sources/through/` | 5.51 MB (62) | **Place recipe (`sources/`)** | `california_coast_approaches` (`sources/`, NOT in `holds`) | 3DEP/NAIP/OSM rebuild scripts, relief requests, imagery catalogue, `malibu_landing/` bake recipe, and withheld Vandenberg NAIP patch. |
| `sources/people/`, `sources/story/`, `sources/words/` | 63.5 KB (5) | **Story** | Stays in Wanderlust | Cast/story/menu-word generation scripts. |

### 2.7 `godot/malibu/` and `godot/regions/malibu_*` (Older Malibu)

| Path | Size / Files | Verdict | Why |
| --- | --- | --- | --- |
| `godot/malibu/` (52 files, 2.8 MB, incl. `addons/` pinned to Atum World `2f56795b`) | 2.8 MB | **Superseded / Archive only** | 342+ commits behind current Atum World; 45 custom GDScripts hardcode a finite 2.9 km Malibu corridor, Moonbucks café, Carbon Beach Studio, beachgoers, and custom pre-`onward` shaders. |
| `godot/regions/malibu_{lot,road,trees}/` | 17.8 MB | **Already ported to `places/bixby`** | Their surveyed outputs already live in `places/bixby/game/data/story/malibu_{parking,road}` and `game/assets/plants/southern_coast`. |
| `godot/regions/malibu_{boulders,fronts,hillside,hedges,kerbs,shops,yards,beach,coast,forecourt,highway,plates}/` & `*.json` | 7.6 MB | **Reference archive (leave out of packages)** | Built by an older Three.js + Playwright browser-extraction pipeline (1.57 GB RAM preloaded) with obsolete coordinate frames and mixed Wanderlust story venues (`malibu_shops` Moonbucks, `roadside_cafe.json`). Useful only as future survey references (notably 727 lidar `malibu_boulders` and `malibu_fronts`/`malibu_hillside` facades) if someone later upgrades `california_coast_approaches` around Malibu Pier. |

---

## 3. Malibu Comparison: Which Version Wins?

| Dimension | Older Malibu (`godot/malibu` + `godot/regions/malibu_*`) | Current Malibu (`places/bixby` `through/south` + `malibu_landing` + `malibu_parking` + `malibu_road`) |
| --- | --- | --- |
| Engine generation | Pinned to `2f56795b` (342+ commits behind; incompatible shaders, old `road.gd`, custom `pacific.gd`/`flora.gd`/`scenery.gd`) | Current Atum World `ProfileRoad`, `Lot`, `Worn`, `Thicket`, `Roadside`, `Place` |
| Continuity | Dead-end 2.9 km corridor around Malibu Pier; cannot drive to Santa Monica or Big Sur | Continuous 160+ km `south` leg from Santa Monica through Malibu Pier to Gorda |
| Runtime cost | Preloads entire 2.9 km GLB corridor (~1.57 GB RAM); requires Vite + Playwright build | Streams per-stretch `.land`/`.rgb` tiles within browser/mobile budgets |
| Story entanglement | Deeply mixed: Moonbucks café, Carbon Beach Studio, beachgoers, bespoke HUD/boarding/music | Clean separation: only one key (`photo_stop`) in `malibu_landing/place.json` touches story |
| Strengths | Higher local detail on 2.9 km (727 boulders, surveyed hillside/front facades, hedges, kerbs) | Complete, live, engine-current, surveyed pier + lot + worn NOAA pavement + 8 coastal plant species |

**Winner: Current Malibu in `places/bixby`** (packaged into `california_coast_approaches`). The older `godot/malibu`
is NOT packaged; its surveyed `malibu_boulders`, `malibu_fronts`, `malibu_hillside`, `malibu_hedges`, and `malibu_kerbs`
remain documented as raw reference candidates if Malibu Pier's immediate 2.9 km is later upgraded onto `ProfileRoad` extras.

---

## 4. Mechanics Backlog (Wanderlust Scripts → Atum World)

None of these scripts are copied into the California packages or into Atum World in this change. Each row identifies
the exact Wanderlust file and lines, what Atum World already provides, and the thin reusable piece missing from the foundation.

| Mechanic | Wanderlust file & lines | What Atum World already has | Thin remaining gap for Atum World backlog |
| --- | --- | --- | --- |
| **Multi-leg through-road & stretch-to-stretch scene handoff** | `game/story/through.gd:1-217`, `game/story.gd:790-995, 1760-1876` | `onward/road.gd`, `onward/profile_road.gd`, `onward/later.gd` (single road streaming & origin shifting) | A small `onward/corridor.gd` coordinator that reads `connections.json`, triggers pre-staging of the next road/town at approach distance, hands over car velocity/pose seamlessly across scene boundaries, and tears down the previous road without a black frame. |
| **Through-road look builder & scan pre-warmer** | `game/story.gd:488-555, 649-757`, `game/main.gd:94-133` | `environment/scanned.gd`, `onward/road.gd`, `streets/roadside.gd` | Helper in `onward/` to construct a `road.look` dictionary directly from a place's `place.json` + `Place.ref()`, resolving scans/plants/hills relative to a mounted place package and pre-warming scans within a frame budget. |
| **Highway turn-outs, lane autopilot & cruise control** | `game/story/pilot.gd:1-516`, `game/story.gd:1661-1700, 3489-3534` | `driving/driver.gd`, `driving/follow.gd`, `driving/autopilot.gd`, `driving/ride.gd` | Pull-out / pull-in state machine (slowing to a shoulder/bay offset, parking clear of traffic, waiting for a gap, and merging back cleanly) plus user-nudged speed-limit cruise wrapper over `driving/autopilot.gd`. |
| **Wayside stops & auto-service pull-ins** | `game/story/wayside.gd:1-368`, `game/story.gd:3280-3409`, `game/journey.gd:215-395` | `driving/ride.gd`, `landscape/lot.gd` | Generic spatial stop-registry & apron-builder (rendering service aprons/chargers from geographic `services.json`/`registration.json` stops and guiding a car into/out of a pull-off bay). Keep prices/fuel-economy rules in games. |
| **Coastal marine layer & latitude/hour sky atmosphere** | `game/story/pacific_light.gd:1-295`, `game/story/pacific_veil.gdshader:1-155` | `sky/sky.gd`, `sky/light.gd`, `sky/air.gd` | Optional coastal marine-layer veil & cloud-deck driver in `sky/` fed by a place's coastline polygon + aerosol/humidity curve (no California constants hardcoded). |
| **Walkable interior/exterior venue shell & multi-storey footing** | `game/story/shell.gd:1-279`, `game/story/approach.gd:1-88`, `game/story/places/{sm_dewey,sm_bubueys,sf_golden_gate}.gd` | `landscape/ground.gd` (with `STOREYS`), `interior/` tools, `streets/town.gd` | Generic `interior/venue.gd` loader that mounts a data-driven venue (`place.json` + `.glb` rooms + baked lightmaps + `Floors`/`Solids`/`Anchors`/`rooms`/`heard`) without writing 400–1,300 lines of bespoke GDScript per building. |
| **Room-aware acoustic attenuation & ambient beds** | `game/story/heard.gd:1-221`, `game/ears.gd:1-100` | `audio/coast_sound.gd`, `audio/fall_sound.gd`, `audio/ambient.gd` | Room polygon indoor/outdoor muffling (`shut`/`open` dB per `rooms` polygon) and point/line ambient emitter scheduler driven by venue `heard` entries. |
| **City street parcel streamer & corridor dressing** | `game/story/places/sm_streets.gd:1-864`, `sm_coast.gd:1-154`, `sm_dewey_block.gd:1-287`, `sm_bubueys_lane.gd:1-113`, `sf_bush_looks.gd:1-41` | `streets/town.gd`, `streets/roadside.gd`, `planting/thicket.gd` | Generic parcel-streaming wrapper over `streets/town.gd` that pages heavy `homes` GLB strips (`sm_homes_1..7`) and coastal bluff/sea tiles in and out around the player, plus reusable street-lamp/kerbside dresser. |
| **Highway edge barriers, street lighting & pier/parking extras** | `game/story/places/highway_edge.gd:1-93`, `road_lighting.gd:1-107`, `malibu_landing.gd:1-364`, `pier_parking.gd:1-168`, `sf_fort_point.gd:1-169` | `onward/profile_road.gd`, `landscape/lot.gd`, `streets/roadside.gd` | Generic stretch-extras hook on `onward/road.gd` and `profile_road.gd` so landmarks (bridges, piers, sea walls, parking lots, highway lamps) attach declaratively from a stretch's JSON manifest rather than game-specific callbacks. |
| **Fixed-view studio photographer for venues/places** | `game/story/places/look.gd:1-188` | `tools/play/draw.py`, `addons/anka_world/pictures.gd` | Allow `tools/play/draw.py` to photograph arbitrary venue `place.json` view lists directly without a per-place `look.tscn` script. |
| **Save-game schema upgrade & read-only legacy import** | `game/older.gd:1-149` | `system/keep.gd` | Optional versioned migration hook in `system/keep.gd` so games can upgrade older saves on read without mutating the old save slot. |

---

## 5. Engine Repairs Required (in `atum-world`)

Building and mounting the four California packages exposed three concrete engine gaps, all fixed generically
(with zero place names in `addons/` or `tools/` and failing-first invented-data tests in `tests/place.py`):

1. **Carried-over packs with a prefix (`store_strip`) and partial/unavailable packs (`optional_packs` + `--pack`) in `tools/play/place.py`**:
   - Wanderlust's 14 unavailable Big Sur stretch archives in `store.json` have immutable tar paths starting with
     `game/data/stretches/<id>/...` and SHA-256 `contents` computed over those exact paths.
   - `place.package.json` (format 1, backwards-compatible) gains two optional fields:
     - `"store_strip"`: string prefix (e.g. `"game/"`) stripped from unpacked `store.json` paths **after** `store.unpack()`
       verifies the archive against its original unchanged `holds`, `leave`, `size`, `files`, `contents`, and `sha256`.
       Post-strip paths are validated for safety, non-emptiness, and `store.apart()`. `_reusable_pack_files()` prepends
       `store_strip` when re-verifying already-mounted packs for hard-link reuse.
     - `"optional_packs"`: list of pack names in `store.json` that may be absent from the configured store/mirror/cache.
       If an optional pack is **missing/unreachable**, `place.py take` warns, skips it, and records it in `places.lock.json`
       under `"missing_packs"`. If an optional pack IS found but is **corrupt / hash-mismatched / tampered**, `place.py`
       **still fails hard**! Re-running `place.py take` once the store gains those packs mounts them incrementally while
       hard-linking already-mounted unchanged packs.
   - `place.py take` also gains repeatable `--pack NAME` so a game can mount a chosen subset of a place's `store.json`
     packs (e.g., core Santa Monica streets without all 7 `sm_homes` packs). Explicitly requested packs that are unknown
     or missing from the store always fail. `place.py list` and `place.py check` report/verify partial mounts cleanly.
2. **Reading partially-mounted roads & stretches from inside a mounted place package (`addons/anka_world/onward/road.gd`)**:
   - `road.gd`'s `open()` previously truncated `list = got.slice(0, i)` at the **first** stretch missing `town/town.json`!
     If a game mounts a non-prefix subset of stretches (e.g. via `--pack`, or with an unmounted gap in the middle), `open()`
     either failed completely or dropped valid mounted stretches.
   - Fixed `open()` to keep every stretch that is local or in `manifest.json`, and to mark `open` on any stretch whose
     neighbour in `road.json` is not present so road ends close cleanly at either end of a partial mount.
   - Also ensured `road.gd` works seamlessly when `path` and `from` lie inside a read-only `res://places/<id>/...` mount.
3. **Multi-package discovery and package-relative asset refs (`addons/anka_world/place.gd`)**:
   - `Place.mounted() -> PackedStringArray`: scans `res://places/` for mounted packages containing `place.package.json` (sorted).
   - `Place.ref(id: String, value: String) -> String`: resolves a package-relative path (`"assets/plants/big_sur"`) to
     `"res://places/<id>/assets/plants/big_sur"`, passes through explicit `"res://..."` paths unchanged, and refuses unsafe traversal.
   - `Place.find(ids: Array, rel: String) -> String`: returns the first existing `res://places/<id>/<rel>` across a list of sibling packages.

---

## 6. What Was Left Out of the Packages (and Why)

| Item | Reason excluded |
| --- | --- |
| 14 Big Sur stretch `.tar.xz` binaries (`big_creek`..`willow_creek`, 611.6 MB raw) | Archives sit on an unreachable external drive. Their exact `store.json` entries and SHA-256 hashes are carried over unchanged in `california_big_sur/store.json` (`optional_packs`) so they mount as-is when the store is attached. |
| `game/data/stretches/point_sur/town2t00782p/` (104 files, 3.05 MB) | Accidental temp build directory committed in Wanderlust Git. |
| `sources/stretches/sf_gate/views/photos/` (2 JPEGs, 675 KB) | Reference-only Wikimedia Commons photographs (`fort_point_view_caryxz5_cc0.jpg`, `gg_ftpoint_bridge_2_david_ball_cc_by_2_5.jpg`); kept out of Git and builds per AGENTS.md §6. |
| `sources/road/views/*.jpg`, `sources/venues/*/views/*.jpg`, `sources/stretches/sf_gate/views/*.{jpg,png}` | Dev comparison renders (not needed to rebuild the place; keeps package repos lean). |
| `game/data/story/town/` (80 KB) | Synthetic test street fixture, not real California geography. |
| `game/data/story/sm_dewey/host/` (820 KB), `game/story/places/sm_dewey/host.gdshader`, `sources/venues/sm_dewey/host.py` | Story NPC character ("host") specific to Wanderlust. |
| `game/assets/story/sm_bubueys/guests/` (970 KB), `game/data/story/sm_bubueys/menu.json`, `people`/`guests`/`cars` in `sm_bubueys/place.json` | Story cast ("Sunny", seated guests), parked story vehicles, and Wanderlust café menu/prices. |
| `photo_stop` in `malibu_landing/place.json`, `marks` in `through/registration.json`, story keys in `data/venues/*.json` | Wanderlust chapter captions, NPC names, dialogue lines, and menu prices—moved to Wanderlust overlays. |
| `game/data/{cast,journey,traveller,words}.json`, `game/story/traveller/`, `web/`, `CAST.md` | Wanderlust storyline, cast, player customizer, trip guide photos (68 CC BY/BY-SA photos), opening film, and web wrapper. |
| `game/assets/{cars,forecourt,people,sounds,stones}/` (77.3 MB) | Already part of the shared Atum World foundation (`engine.py add`). |
| `godot/malibu/` and `godot/regions/malibu_*` | Older prototype 342+ commits behind; superseded by `places/bixby` Malibu. |
| All `.import` and `.uid` sidecar files | Forbidden in place packages by `place.py`; Godot regenerates them locally on `--import`. |
| Licence audit check | Every single file placed in all four packages was traced back to Wanderlust's `CREDITS.md`, `polyhaven.json`, `southern_coast/CREDITS.md`, `skies/CREDITS.md`, or `sources/*/README.md` (USGS 3DEP/CoNED public domain, USDA NAIP public domain, NOAA public domain, Sentinel-2 Copernicus free with notice, OSM ODbL 1.0, LARIAC LA County open licence, City of Santa Monica ODC-BY 1.0, DataSF PDDL 1.0, Poly Haven & ambientCG CC0 1.0, SIL OFL 1.1 Inter, procedural geometry/textures by Wanderlust). No asset without a licence record was included. |

---

## 7. Migration Guide: Wanderlust (`places/bixby`) Step by Step

### What Wanderlust does instead
1. **Update Atum World pin** in `places/bixby/atum.lock.json` to include the `place.py` / `place.gd` / `onward/road.gd` commit from `feat/california-place`.
2. **Mount the four California packages** via `place.py take`:
   ```sh
   python3 atum/tools/play/place.py take ~/places/california-big-sur <COMMIT> --store "$ATUM_STORE" --engine ~/Projects/atum-world
   python3 atum/tools/play/place.py take ~/places/california-santa-monica <COMMIT> --store "$ATUM_STORE" --engine ~/Projects/atum-world
   python3 atum/tools/play/place.py take ~/places/california-san-francisco <COMMIT> --store "$ATUM_STORE" --engine ~/Projects/atum-world
   python3 atum/tools/play/place.py take ~/places/california-coast-approaches <COMMIT> --store "$ATUM_STORE" --engine ~/Projects/atum-world
   ```
   On machines with the full Big Sur store drive attached, all 17 Big Sur stretches mount automatically. On machines without the drive, the 14 optional stretch packs are skipped cleanly and recorded in `places.lock.json` `missing_packs`.
3. **Create Wanderlust story overlays** under `game/data/overlays/`:
   - `overlays/california_big_sur/place.json`: `{"cars": 26, "calls": "res://assets/sounds/central_california"}`
   - `overlays/california_santa_monica/venues/sm_dewey.json`: `welcome`, `action_label`, `shell`, `outside`
   - `overlays/california_santa_monica/venues/sm_bubueys.json`: `staff`, `welcome`, `action_label`, `default_order`, `default_tip`, `menu`, `shell`
   - `overlays/california_santa_monica/sm_bubueys/place.json`: `people`, `guests`, `cars`
   - `overlays/california_san_francisco/venues/sf_golden_gate.json`: `staff`, `guest_print`, `breakfast`, `welcome`, `approach`, `action_label`, `shell`
   - `overlays/california_coast_approaches/malibu_landing/place.json`: `{"photo_stop": "cross-creek"}`
   - `overlays/california_coast_approaches/through/registration.json`: `{"marks": {...}}`
4. **Switch path lookups in Wanderlust's GDScripts** from `res://data/...` to `Place.path("<id>", ...)` / `Place.load_data("<id>", ..., "res://data/overlays/...")` / `Place.ref("<id>", ...)`:
   - `main.gd` & `story.gd`: open Big Sur `Road` from `Place.path("california_big_sur", "data/road.json")` and `Place.path("california_big_sur", "data/stretches")`; resolve `place.look` paths with `Place.ref("california_big_sur", ...)`.
   - `story/through.gd`: read `through/` legs, `appearance.json`, `connections.json`, and merged `registration.json` from `california_coast_approaches`.
   - `story/places/sm_*.gd` & `sm_*.tscn`: point mesh/texture/town loads at `california_santa_monica`.
   - `story/places/sf_*.gd` & `sf_golden_gate.tscn`: point mesh/texture/town loads at `california_san_francisco`.
   - `story/pacific_light.gd`: read `pacific_light.json` and `assets/skies/{low,high}.webp` from `california_coast_approaches`.
5. **Update `export_presets.cfg` and `tools/story_web.py`**:
   - Add `places/*.bin,places/*.txt,places/*.land,places/*.rgb,*CREDITS.md` to `include_filter` for macOS and Web presets.
   - Update `story_web.py` parcel pack paths from `game/data/story/sm*` to `game/places/california_santa_monica/data/...` (and `california_big_sur`, `california_coast_approaches`, `california_san_francisco`).
   - Run `package_mac.py game --check macOS` and `--check Web --notices NOTICES.txt` (combining all four `CREDITS.md` files automatically).
6. **Delete migrated place data & recipes from Wanderlust**:
   - Delete `game/data/stretches/`, `game/data/far.*`, `game/data/{place,road,views,services}.json`, `game/data/through/`, `game/data/story/{sm*,sf_*,malibu_*,pacific_light.json}` (keeping `game/data/story/sm_dewey/host/` and `game/data/story/sm_bubueys/menu.json` in Wanderlust's story folder), `game/assets/plants/{big_sur,southern_coast}/`, `game/assets/scans/`, `game/assets/story/{sf_bush,sm_bubueys/{plants,scans}}/`, `game/story/skies/`, `game/story/places/sm_dewey/` assets (except `host.gdshader`), `sources/{stretches,streets,through,venues,road,leaves,far*.json,houses.json,plants.json,services.py,tracks.py,rebuild.sh}`, and `places/bixby/store.json`.
   - Keep in Wanderlust: `game/data/{cast,journey,traveller,words}.json`, `game/data/overlays/`, `game/story/` scripts & `traveller/`, `game/assets/story/sm_bubueys/guests/`, `game/data/story/sm_dewey/host/`, `game/{main,story,journey,ears,hud,older}.gd`, `web/`, and foundation assets pinned via `atum.lock.json`.

### What can go wrong during migration
- **Hardcoded `res://` strings inside `.tscn` and `.gdshader` files**: `sm_dewey.tscn`, `sm_bubueys.tscn`, `sf_golden_gate.tscn`, and `sm_dewey_block.gd` currently hold literal `res://data/story/...` and `res://story/places/...` paths. Every one must be updated (or loaded dynamically via `Place.path()`) and verified with a clean Godot `--import` and headless render pass before deleting the old folders.
- **Export filter omissions**: `.land` and `.rgb` files inside `california_coast_approaches/data/through/` are non-Godot binary extensions and will be silently omitted from `.pck` exports unless `places/*.land,places/*.rgb` are in `include_filter`. `package_mac.py --check` catches this immediately.
- **Web parcel manifest paths**: `tools/story_web.py` rewrites `manifest.json` and splits `sm_homes_1..7` for browser streaming; forgetting to update its source root from `game/data/story/` to `game/places/california_santa_monica/data/` will break web chunking.
- **Partial mounts vs savegames**: if a developer mounts `california_big_sur` without the external store drive (3 stretches present, 14 in `missing_packs`) and opens a savegame parked on `mcway`, `story.gd`'s existing `_set_aside_missing_save()` fallback handles it gracefully, but QA must verify full 17-stretch releases with `missing_packs` empty.
- **Dual-repo licence compliance**: `package_mac.py --notices` pulls every `places/*/CREDITS.md`; Wanderlust's web build must also ship the combined `NOTICES.txt` (including ODbL 1.0, Copernicus Sentinel-2, ODC-BY 1.0, PDDL 1.0, LARIAC, MIT Rocketbox, and SIL OFL 1.1).

---

## 8. How Another Game Sets a Story in California

Any independent Godot 4.7.2 game with zero Wanderlust code can set its story on Highway 1, in Santa Monica, or in San Francisco in four steps:

1. **Pin Atum World**: `python3 tools/play/engine.py add /path/to/atum-world <COMMIT>` (plus any shared foundation cars/sounds/people desired).
2. **Mount only the California package(s) it needs**:
   - A Big Sur driving story mounts `california-big-sur` alone (~112 MB packed for 3 stretches, or ~658 MB for all 17).
   - A Santa Monica neighbourhood mystery mounts `california-santa-monica` alone (and can pass `--pack sm_town --pack sm_streets_core --pack sm_plants` to skip the 130 MB of extra residential parcels if not needed).
   - A Golden Gate / Bush Street noir mounts `california-san-francisco` alone (~18 MB packed).
   - A full coast road trip mounts all four side by side; `Place.mounted()` discovers them at runtime.
3. **Add its own story overlays**: drop JSON overlays under `game/data/overlays/<place_id>/...` (new venue hours, new signs, locked doors, new characters/stops) and read merged data with `Place.load_data("<place_id>", "data/...", "res://data/overlays/...")`.
4. **Drive Atum World modules directly**: open `onward/road.gd` with `Place.path("california_big_sur", "data/road.json")` and `Place.path("california_big_sur", "data/stretches")`, or `streets/town.gd` with `Place.path("california_santa_monica", "data/sm")`, and wire its own camera, vehicles, cast, and missions on top.

---

## 9. Built Packages & Measured Proof

### 9.1 Built Packages & Private Asset Branches (`anka-ventures-labs/atum-world-assets`)

Shared local store built with `tools/play/store.py put` under `~/places/california-store` (15 CC0 Poly Haven scans restored and SHA-256 verified via `tools/polyhaven.py restore`). Every repo was verified clean of `.import`, `.uid`, `.DS_Store`, `town2t00782p`, `host/`, `guests/`, `menu.json`, and `views/photos/`. To keep every archive under GitHub's 100 MB per-file limit, `california-big-sur`'s `scans` pack (95.75 MiB / 100.40 MB) was split by content into `scans_terrain` (62.71 MiB, 21 files) and `scans_surfaces` (33.04 MiB, 24 files); the largest archive across all four packages is `through_south` at 68.11 MiB (71.42 MB). All four packages declare their non-default texture import rules in `place.package.json` `"pictures"` and are pushed to the **PRIVATE** repository `anka-ventures-labs/atum-world-assets` as eight branches:

| Place `id` | `place/...` branch & commit | Git size (files) | `packs/...` orphan branch & commit | Mounted size (files) | Available packs (packed / max pack) | Optional carried-over packs |
| --- | --- | ---: | --- | ---: | ---: | --- |
| `california_big_sur` | `place/california-big-sur` (`9f3ae1ac829e`) | 44.62 MB (529) | `packs/california-big-sur` (`e3976ee1ec0f`) | 251.90 MB (2,249) | 7 packs: 220.96 MB (max 65.75 MB) | 14 packs (`big_creek`..`willow_creek`): 583.15 MB packed / 643.39 MB raw, unchanged hashes (`store_strip: "game/"`) |
| `california_santa_monica` | `place/california-santa-monica` (`5ab90dbea894`) | 13.59 MB (462) | `packs/california-santa-monica` (`fb5a2f6ec26c`) | 282.07 MB (1,243) | 12 packs: 76.93 MB (max 23.41 MB) | None |
| `california_san_francisco` | `place/california-san-francisco` (`e1938df138d2`) | 2.90 MB (64) | `packs/california-san-francisco` (`5ece35d92926`) | 34.30 MB (181) | 4 packs: 21.97 MB (max 9.53 MB) | None |
| `california_coast_approaches` | `place/california-coast-approaches` (`61cc14c87f1c`) | 5.84 MB (72) | `packs/california-coast-approaches` (`c694dd2a6847`) | 150.19 MB (670) | 7 packs: 145.66 MB (max 71.42 MB) | None |
| **Total (mounted / available)** | 4 place branches | **66.95 MB (1,127)** | 4 orphan pack branches | **718.46 MB (4,343)** | **30 packs: 465.52 MB (all < 72 MB)** | **14 packs: 583.15 MB / 643.39 MB** |

### 9.2 Standalone Test Game & Fresh Remote-Clone Proof

- **Mount, export & seam crossing** (verified in a standalone test game with zero Wanderlust code or data, later cleaned up after remote-clone verification):
  - All 4 packages mounted side by side (`4,343` files); the 14 unreachable Big Sur stretch packs were skipped with warnings and recorded in `places.lock.json` `missing_packs`. `godot --headless --import` succeeded, followed by `place.py check` passing with zero errors across all 4 packages.
  - `package_mac.py --check macOS` and `--check Web --notices` passed, verifying that every non-Godot place file (`.bin`, `.txt`, `.land`, `.rgb`, `*CREDITS.md`) is covered by `export_presets.cfg` and combining all four `CREDITS.md` files into `NOTICES.txt`.
  - `verify_california.gd`: `Place.mounted()` returned all 4 sibling package IDs; `Place.load_data()` merged an independent game overlay over `california_santa_monica/data/venues/sm_bubueys.json` without modifying the read-only package; `onward/road.gd` crossed **Seam 1 (`bixby -> little_sur`)** with origin shift `(-960, 0, -3648)` and ground height continuity diff **0.0223 m**, and **Seam 2 (`little_sur -> point_sur`)** with origin shift `(-1344, 0, -4224)` and ground continuity diff **0.0086 m**; `streets/town.gd` + `streets/sheet.gd` stood on 23rd Street (`y = 34.09 m`) and walked `4.13 m` (`end y = 34.26 m`).
- **Fresh remote-clone round-trip proof (`anka-ventures-labs/atum-world-assets`)**: cloned all 8 branches (`place/california-*` and `packs/california-*`) into a brand-new empty directory, mounted all 4 packages into a fresh test game using ONLY those clones (no `~/places` references), verified `place.py check` passes across all 4 packages and automatic `.import` sidecar generation from `place.package.json` `"pictures"`, then removed the temporary clones and test games while keeping `~/places`.

### 9.3 Visual Comparison, Texture Packing Proof & Alternating-Turn Cost

Rendered in Godot 4.7.2 Compatibility (Mesa llvmpipe software OpenGL, `960×540`, MSAA disabled on both sides, game-only cars/people disabled on Wanderlust for apples-to-apples place rendering) across **3 alternating turns** (`WL -> TG`, `TG -> WL`, `WL -> TG`). Twelve side-by-side comparison JPGs (**865.6 KiB**, `< 2.5 MB`) are published on the unmerged orphan branch **`pictures/california-place`** (`cfb8100e`).

#### Texture Memory Before vs After `tools/play/pack.gd` + `place.package.json` `"pictures"`

Before the `feat/place-pictures` fix, `tools/play/pack.gd` printed `PACKED 0 pictures, 0 MB` on the mounted test game and left all 160 Godot-imported textures under `res://places/` uncompressed (`compress/mode=0`, `mipmaps/generate=false`), causing 3× texture memory. After adding `"pictures"` support in `place.py` / `pack.gd` / `packed.py` (which also packs the 32 mounted `*.leaf.bin` foliage sheets into `res://data/pictures/` and re-imports updated `.import` sidecars into VRAM-compressed S3TC/BPTC + ETC2/ASTC `.ctex`), `pack.gd` packed 28 deduplicated foliage sheets (9 MB) and re-imported all 160 place textures (110 S3TC + 10 BPTC + 110 ETC2 + 10 ASTC, plus lossless lightmaps/masks/skies), `packed.py` returned `0`, `place.py check` passed, and texture memory dropped below Wanderlust's on every view:

| View | Test Game BEFORE `pack.gd` | Test Game AFTER `pack.gd` | Memory change | Wanderlust (`places/bixby`) | `compare_views.py` (Before -> After) | `compare_views.py` (After vs WL) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `bixby_overlook_day` | 733.3 MB | **224.7 MB** | **-508.6 MB (3.26× smaller)** | 248.7 MB | 1.49 / 255 (0.57%) | **1.24 / 255** (down from 2.21) |
| `point_sur_road_day` | 868.9 MB | **269.5 MB** | **-599.4 MB (3.22× smaller)** | 293.5 MB | 0.85 / 255 (0.31%) | 2.23 / 255 (was 2.10) |
| `sm_23rd_st_day` | 357.1 MB | **115.9 MB** | **-241.2 MB (3.08× smaller)** | 117.8–121.5 MB | 3.42 / 255 (0.87%) | **13.73 / 255** (down from 16.81) |

By eye, the packed views are cleaner than the uncompressed renders: Bixby Bridge concrete and distant slopes lose high-frequency shimmer and match Wanderlust even more closely (`2.21 -> 1.24 / 255`), Point Sur stays crisp with zero color banding, and Santa Monica 23rd Street's foreground asphalt (`grit.jpg` + `walk.jpg` + `stucco.jpg`) gains smooth mipmaps without grainy sparkle (`16.81 -> 13.73 / 255` vs Wanderlust, leaving only the async-vs-sync house-streaming difference).

#### Fixed-View Comparison (Turn 1 Pre-Pack Baseline: 6 Views × Day & Night = 12 Pairs)

| View | `compare_views.py` mean diff | Points > threshold | Draws (WL / TG) | Triangles (WL / TG) | Texture MB (WL / TG pre-pack) | Buffer MB (WL / TG) | Static MB (WL / TG) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `bixby_overlook_day` | 2.21 / 255 | 2.26% | 1,167 / 1,167 | 3,934,770 / 3,934,770 | 248.7 / 733.3 | 88.3 / 88.3 | 143.0 / 144.2 |
| `bixby_overlook_night` | 0.49 / 255 | 0.04% | 1,088 / 1,088 | 3,477,800 / 3,477,800 | 248.7 / 733.3 | 88.3 / 88.3 | 143.0 / 144.2 |
| `bixby_road_day` | 2.29 / 255 | 1.36% | 1,262 / 1,262 | 4,516,638 / 4,516,638 | 248.7 / 733.3 | 88.4 / 88.4 | 144.2 / 145.4 |
| `bixby_road_night` | 0.39 / 255 | 0.00% | 1,123 / 1,123 | 3,848,978 / 3,848,978 | 248.7 / 733.3 | 88.4 / 88.4 | 144.2 / 145.4 |
| `little_sur_bridge_day` | 4.48 / 255 | 6.83% | 500 / 500 | 2,707,939 / 2,707,939 | 260.6 / 768.1 | 78.6 / 78.6 | 156.2 / 157.4 |
| `little_sur_bridge_night` | 0.60 / 255 | 0.91% | 374 / 374 | 1,908,076 / 1,908,076 | 260.6 / 768.1 | 78.6 / 78.6 | 156.2 / 157.4 |
| `point_sur_road_day` | 2.10 / 255 | 3.49% | 392 / 392 | 2,223,134 / 2,223,134 | 293.5 / 868.9 | 118.8 / 118.8 | 195.3 / 196.6 |
| `point_sur_road_night` | 0.15 / 255 | 0.01% | 339 / 339 | 1,710,794 / 1,710,794 | 293.5 / 868.9 | 118.8 / 118.8 | 195.3 / 196.6 |
| `sm_23rd_st_day` | 16.81 / 255 | 19.10% | 176 (T1) / 405 (T2–3) vs 302 | 594,868 / 993,189 vs 1,145,423 | 117.8–121.5 / 357.1 | 17.4–74.7 / 46.5 | 105.9–130.5 / 84.3–86.8 |
| `sm_23rd_st_night` | 3.29 / 255 | 6.15% | 78 / 155 | 412,628 / 643,012 | 117.8 / 357.1 | 17.9 / 46.5 | 107.1 / 86.8 |
| `sm_berkeley_st_day` | 10.83 / 255 | 8.16% | 169 / 99 | 336,758 / 222,895 | 116.8 / 352.3 | 65.7 / 27.3 | 131.0 / 81.1 |
| `sm_berkeley_st_night` | 1.39 / 255 | 2.18% | 145 / 49 | 375,277 / 142,056 | 116.8 / 352.3 | 65.7 / 27.3 | 131.4 / 81.1 |

#### 3-Turn Alternating Timing & Memory Ranges (Software llvmpipe, Shared 7.6 GB Host)

| Metric | Wanderlust (`places/bixby`) | Standalone Test Game (mounted packages) | Interpretation |
| --- | --- | --- | --- |
| Time to first picture (`bixby_overlook_day`, 3 turns) | `39.8 – 99.9 s` (`39.8 / 55.3 / 99.9 s`) | `52.5 – 119.3 s` (`52.5 / 59.5 / 119.3 s`; `56.1 s` after `pack.gd`) | Wide spread is shared-host CPU contention across concurrent lanes (software llvmpipe noise, not a package-mount bottleneck). |
| Big Sur draws / triangles / buffer MB | Exact match across all 8 shots (`339–1,262` draws, `78.6–118.8 MB` buf) | Exact match across all 8 shots (`339–1,262` draws, `78.6–118.8 MB` buf) | Zero runtime overhead from mounting out of `res://places/california_big_sur/`. |
| Texture memory (`bixby` / `point_sur` / `sm_23rd`) | `248.7` / `293.5` / `117.8–121.5 MB` | `733.3` / `868.9` / `357.1 MB` before `pack.gd` -> **`224.7` / `269.5` / `115.9 MB` after `pack.gd`** | 3× gap eliminated completely (now 2–24 MB lower than Wanderlust because `pack.gd` also BPTC-packs mounted `.leaf.bin` sheets). |
| Static memory (Big Sur peak) | `143.0 – 195.3 MB` | `144.2 – 196.7 MB` | Within `+1.4 MB` (equivalent). |

#### Visual Differences Seen by Eye
- **Big Sur (8 views, Day & Night)**: Geometry, bridge arches/piers, cliffs, coastal scrub, distant `far.*` headlands, road striping, sea foam, and night moonlight silhouettes are visually identical. After `pack.gd`, Bixby Overlook drops to `1.24 / 255` against Wanderlust; remaining tiny diffs are shader `TIME` phase on animated ocean surf, Little Sur river ripples, and foreground foliage sway.
- **Santa Monica (4 views, Day & Night)**: Road geometry, kerbs, medians, green bike-lane markings, sidewalks, and `sm_plants` street trees align pixel-for-pixel. After `pack.gd`, foreground asphalt/sidewalk mipmaps match Wanderlust cleanly (`16.81 -> 13.73 / 255` on 23rd St); remaining differences reflect Wanderlust's 864-line `sm_streets.gd` parcel streamer & dressing script (logged in the §4 mechanics backlog) vs the test game's synchronous `Homes.open()` of `sm_homes`/`sm_homes_2`/`sm_homes_7`. Night views on both sides are dark because street lamps are driven by `road_lighting.gd` (also on the backlog).

### 9.4 What Is Proven and What Is Not
- **Proven**: Clean extraction and publication of all 4 packages + 30 available packs (< 72 MB each) as 8 branches on PRIVATE `anka-ventures-labs/atum-world-assets`; fresh remote-clone mount + `place.py check` from those clones alone; Godot `--import`, `package_mac.py --check macOS/Web --notices` (and real Mac/Web exports on Mac); Big Sur seam crossing across `bixby -> little_sur -> point_sur` (`0.022 m` and `0.009 m` ground continuity); Santa Monica street standing/walking; exact Big Sur draw/triangle/buffer parity day & night; 3× texture memory reduction via `place.package.json` `"pictures"` + `tools/play/pack.gd` + `tools/play/packed.py` proved both on invented places (`slate_cove`, `pebble_pier` in `tests/place.py`, seen failing first) and on California (`733.3 -> 224.7 MB`, `868.9 -> 269.5 MB`, `357.1 -> 115.9 MB`).
- **Not proven**: The 14 unreachable Big Sur stretch archives (`big_creek`..`willow_creek`) could not be unpacked or driven on this machine (carried over byte-for-byte with unchanged hashes and validated structurally by `store_strip` + `optional_packs` tests on invented data); real GPU/M2/phone frame timing and VRAM measurements on Apple Silicon / WebGL 2 (measured on Mesa llvmpipe Compatibility on a shared 7.6 GB Linux host); indoor room/venue renders of `sm_dewey`, `sm_bubueys`, and `sf_golden_gate` with the new lossless lightmap/slope-map rules (only `.import` settings and headless loads were verified); live migrated Wanderlust build; `tests/road.py` (`shapely` unavailable on host).
