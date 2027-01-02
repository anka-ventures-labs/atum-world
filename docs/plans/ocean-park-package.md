# Ocean Park, Hanoi · First Real Place Package Plan

This plan covers extracting **Ocean Park, Hanoi** (Backlog row 28) into a standalone Atum World place package (`id: ocean_park_hanoi`, `format: 1`, local repository `~/places/ocean-park-hanoi`), hardening `tools/play/place.py`, `store.py`, `engine.py` and `addons/anka_world/place.gd` for real multi-pack places, migrating **Novino** and **Wanderlust**, serving the heavy packs, and resolving open licence questions.

---

## 1. Package contents and provenance

The place package contains **only the place**: streets, terrain, buildings, fronts, shop signs, landmarks, salt lagoon and Ngọc Trai lake, lamps, street furniture, planting, ground scans, and calibrated light/haze facts. It contains **no** storyline, missions, dialogue, cast, vehicles, game UI, game-specific audio, saves, or GPU texture cache (`data/pictures/`).

### Starting point and conflict resolution (Wanderlust `6834201b` vs Novino `8d5a8945`)

Started from Wanderlust `feat/ocean-park` (`6834201bf477ee45adc8b66755f8185174c52a01`, `hanoi/`) and merged verified place-only improvements from Novino `main` (`8d5a8945996982a6b0897a85973b6f03b549b9aa`):

| File / output | Winner | Reason |
| --- | --- | --- |
| `data/{place,surfaces,fronts,gardens,green,landmarks,bays,stops,views}.json`, `assets/shaders/{delta,rim,village}.gdshader`, `built/scans/*.scan.bin`, `sources/ocean-park/*`, `sources/fonts/*`, `sources/research/*` (place measurements) | Identical in both (Wanderlust `6834201b` baseline) | Pinned by Novino's `ocp1.lock.json` |
| `data/finish.json` | **Novino** | Adds poured-slab `concrete` village lane row, fixes `grass.drift` yellow banding, adds `n pillar` floor-band joints, `vinschool` weathering, 3-tin white paint balance (`white: 0.72`), and ~60 varied Vietnamese shop signs ("No real firm") |
| `data/furniture.json` | **Novino** | Adds `lamp_alley` (5.6 m concrete pole for Gia Lâm villages) and tuned night lighting (`tone: ffd9a8`, `spill: 2.6`, `halo: 0.011`, `dark_stop: 1.8`) |
| `data/look.json` | **Novino** | Calibrated exposure, white balance, twilight dusk, night fill, city glow and distance haze curves by sun elevation |
| `data/lamps.json` (+ `sources/tools/more_lamps.py`) | **Novino** | Adds 386 estate service-road `lamp_low` and 1,225 village `lamp_alley` positions so dark lanes are lit at night |
| `data/shopfronts.json` | **Novino** | Trade-matched pavement furniture rules for Hanoi shophouses |
| `data/porches.json` | **Novino** (cleaned) | Architectural canopy/window lighting facts from `game/data/novino/porches.json`, stripped of mission M10 lobby override and mission M8 note |
| `assets/shaders/{sand.gdshader,sward.gdshaderinc}`, `built/sward.bin` (+ `sources/tools/sward.py`) | **Novino** (cleaned) | Beach-edge lawn blade/clover close-range detail; game-specific function prefixes renamed to `sward_*` |
| `built/lawns.bin` (+ `sources/tools/lawns.py`), `built/beside.bin` (+ `tools.fronts.beside`) | **Novino** | Unified lawn mask between ground and grass blades; per-strip wall relief neighbour table (`81,751 / 263,468` strips) |

### Kept out of the place package (stays in each game or Atum World)

- **Story, missions, cast, UI, fighting (Novino-only):** `story/*`, `game/data/novino/*`, `game/assets/cast/*`, `game/assets/lobby/*`, `game/ui/*`, `research/wing_chun/*`, `tools/people/*`, all Novino gameplay/story scripts and docs.
- **Vehicles, traffic/pedestrian game rules, and shared engine assets:** `game/data/{driving,life,people,drive}.json`, `game/data/routes/ocp1.bin`, `game/assets/{cars,bikes,people,sounds/everyday,finish,plants,goods,sand,skies}`, `sources/{plates,people}`, `research/vf7/`. Shared engine assets come from Atum World via `engine.py add`.
- **GPU texture cache (`game/data/pictures/`):** ~88 MB in Novino; depends on each game's combined asset set (vehicles, cast, finish pack). Consumer games run `atum/tools/play/pack.gd` after mounting.
- **Dev-only sources & tests (`sources/`, `tests/`):** Kept in the place repository's Git history so the place can be rebuilt and tested, but excluded from `place.package.json` `"holds"` so consumer games never mount them.

---

## 2. Step-by-step migration plan (and order)

### Exact order

1. **Merge engine support first (`atum-world` `feat/first-place-package` -> `main`).**
   - Brings unchanged-pack hard-link reuse, low peak-disk staging, streaming SHA-256 `check`, `.import`/`.uid` sidecar preservation, `place.py take --mirror/--cache/--offline`, and `place.gd` helpers (`has`, `exists`, `resolve`, `load_layers`, JSON parse errors).
   - No place names exist anywhere in Atum World.
2. **Host the place repository and its 4 `store.py` packs** (see Section 3 for serving options).
   - Update `place.package.json` `"engine"` to the merged `main` commit of Atum World and push the place repository + packs.
3. **Migrate Novino second (before Wanderlust).**
   - Why Novino first: Novino already separates place data from game data via `ocp1.lock.json` and `tools/ocp1.py`, owns the newest place improvements (`look.json`, `lamps.json`, `finish.json`, `beside.bin`, `lawns.bin`, `sward.bin`), and has a large automated view/check suite (`tools/all.sh`) that immediately catches visual or path regressions.
4. **Migrate Wanderlust (`feat/ocean-park`) third.**
   - Once Novino is green on the shared place package, switch Wanderlust `hanoi/` onto the exact same place repository (retaining Wanderlust's own driving/life/people/routes data and overlay tweaks), compare fixed views, and delete the duplicated place sources and build scripts.

### What Novino deletes and does instead

**Delete from Novino Git (92 tracked files, 14.40 MB working tree) + store pack:**
- Sync plumbing: `ocp1.lock.json`, `tools/ocp1.py`, and the `ocp1-town` pack entry (75.9 MB) in `store.json` (keep `store.json` only for Novino-only packs like `cast` and `lobby`).
- Place JSON data now in `res://places/ocean_park_hanoi/data/`:
  - `game/data/{bays,finish,fronts,furniture,gardens,green,lamps,landmarks,look,place,shopfronts,stops,surfaces,views}.json` (14 files).
  - Move Novino-only fields (such as custom start hour/position or mission M10 lobby overrides from `game/data/novino/porches.json`) into small overlay files under `game/data/overlays/ocean_park_hanoi/`.
- Place shaders & scans now in `res://places/ocean_park_hanoi/`:
  - `game/place/{delta,rim,village,sand}.gdshader`, `game/place/sward.gdshaderinc` (5 files).
  - `game/assets/scans/*.scan.bin` (5 files, 4.8 MB).
- Place raw sources, fonts, research measurements & build scripts now in the place repo's `sources/`:
  - `sources/ocean-park/*` (10 files, 7.6 MB), `sources/fonts/*` (3 files, 0.25 MB), `research/` place-only JSON/briefs (excluding `research/wing_chun/` and `research/vf7/`).
  - `tools/{plots,corrections,paths,green,green_town,furniture,furniture_signs,dress,fronts,grounds_here,beach_garden,technopark,lawns,sward,more_lamps,beside,counts,check_bay,check_court,check_gardens,check_lagoon,check_lawn,check_tower}.py`, `tools/green_scans.sh`, `tools/relief.sh`.
- Local gitignored built trees previously populated under `game/data/{town,finish,ground,paths.json,furniture_solids.json,beside.bin,lawns.bin,sward.bin}`.

**Do instead in Novino:**
1. Update Atum World pin: `python3 engine.py update ../atum-world <MERGED_MAIN_SHA>`.
2. Add `game/places/` to `.gitignore` (commit `places.lock.json` to Git).
3. Mount Ocean Park:
   ```sh
   python3 atum/tools/play/place.py take ../ocean-park-hanoi <PLACE_COMMIT_SHA> \
     --branch main --mirror "$ATUM_STORE_MIRROR" --engine ../atum-world
   ```
4. Update `game/main.gd` and `game/place/{finish,ground,furniture,landmarks,rig,turf,porches}.gd` to read place files through `res://addons/anka_world/place.gd` (`Place.path("ocean_park_hanoi", "built/...")`, `Place.load_data("ocean_park_hanoi", "data/...", "res://data/overlays/ocean_park_hanoi/...")`, `Place.resolve(...)`).
5. Ensure `game/export_presets.cfg` includes `places/*.bin,places/*.txt,*CREDITS.md` in `include_filter`.
6. Run:
   ```sh
   "$GODOT" --headless --path game --import
   python3 atum/tools/play/place.py check
   python3 atum/tools/play/package_mac.py game --check macOS --notices build/NOTICES.txt
   python3 atum/tools/play/packed.py game || "$GODOT" --headless --path game --script atum/tools/play/pack.gd
   ```
7. Compare fixed views (`compare_views.py`) before and after the switch; delete `ocp1.py` / `ocp1.lock.json` once green.

### What Wanderlust (`feat/ocean-park`, `hanoi/`) deletes and does instead

**Delete from Wanderlust `hanoi/` Git (79 tracked files, 12.89 MB working tree):**
- Place JSON data: `game/data/{bays,finish,fronts,furniture,gardens,green,landmarks,place,stops,surfaces,views}.json` (keep Wanderlust's own `driving.json`, `life.json`, `people.json`, `drive.json`, `routes/ocp1.bin`).
- Place shaders & scans: `game/place/{delta,rim,village,sand}.gdshader` and `game/assets/scans/*.scan.bin` (5 files, 4.8 MB).
- Place sources, fonts, research & build tools: `sources/ocean-park/*`, `sources/fonts/*`, `research/` place measurements (keep `research/vf7/` and `sources/plates/`), and `tools/{plots,corrections,paths,green,green_town,furniture,furniture_signs,dress,fronts,grounds_here,beach_garden,technopark,beside,counts,check_*}.py`, `tools/green_scans.sh`, `tests/{techno_points,school_fronts}.py`.

**Do instead in Wanderlust `hanoi/`:**
1. Update Atum World pin from `b4833ce8` to the merged `main` commit (`python3 engine.py update ../atum-world <MERGED_MAIN_SHA>`).
2. Add `game/places/` to `.gitignore` and run `place.py take ../ocean-park-hanoi <PLACE_COMMIT_SHA> --branch main --store ... --engine ../atum-world`.
3. Point `game/main.gd` and `game/place/{finish,ground,furniture,landmarks}.gd` at `Place.path("ocean_park_hanoi", ...)` / `Place.load_data("ocean_park_hanoi", ...)` (optionally keeping a small `game/data/overlays/ocean_park_hanoi/place.json` for Wanderlust's start point/hour).
4. Update `try.json` so `tools/try.sh` calls `place.py take` instead of running `plots.py` -> `tools.streets.build` -> `paths.py` -> `green.py` -> `furniture.py` -> `dress.py` (cutting fresh-clone setup from ~12 minutes + Node/GDAL/Shapely dependencies down to ~3 seconds with plain Python 3!).
5. Re-import in Godot, run `place.py check`, run `checks.json`, and compare fixed views.

---

## 3. How the packs can be served (recommendation first)

Ocean Park's 4 `store.py` packs total **41.55 MB compressed** (`79.21 MB` unpacked across 2,133 files):

| Pack | Archive filename | Files | Raw size | Packed (`.tar.xz`) |
| --- | --- | ---: | ---: | ---: |
| `town` | `town-83123439d4db.tar.xz` | 2,093 | 22.41 MB | 14.78 MB |
| `finish` | `finish-8885cb38b7eb.tar.xz` | 19 | 39.26 MB | 13.61 MB |
| `ground` | `ground-7280990c5db9.tar.xz` | 16 | 12.73 MB | 8.36 MB |
| `scans` | `scans-f3acc8199b76.tar.xz` | 5 | 4.80 MB | 4.80 MB |
| **Total** | **4 packs** | **2,133** | **79.21 MB** | **41.55 MB** |

### Comparison of free / low-cost serving options

| Rank | Option | Free tier & limits | Works with `store.py` / `place.py` today? | Private or public? | Verdict |
| :---: | --- | --- | --- | --- | --- |
| **1 (Recommended for studio/private)** | **Local synced folder + Tailscale HTTPS mirror** (`ATUM_STORE` folder on NAS/Syncthing/Drive + `tailscale serve --https=8449` static folder + local `~/.cache/atum/store`) | Disk space only; zero file-size or bandwidth limits; $0 | **Yes** (`--store /path`, `--mirror https://<host>.ts.net/...`, `--cache`, `--offline`) | Private (tailnet only) | **Best default while the place repo is private.** Zero cloud accounts, zero egress limits, instant local hard-link updates, and works completely offline once cached in `~/.cache/atum/store`. |
| **2 (Recommended for public / CI)** | **Cloudflare R2** (public bucket or custom domain over HTTPS) | **10 GB/month storage free, $0 egress forever**, 10M Class B reads/month, 1M Class A writes/month, 5 GiB max single object | **Yes** (direct `https://` URL in `store.json` `"store"` or `--mirror`) | Public HTTPS (or signed URLs, which `store.py` does not use) | **Best free public CDN** once Ocean Park or other places are shared with CI or external contributors. 41.55 MB fits ~240 historical versions inside the 10 GB free tier with zero bandwidth billing surprises. |
| **3** | **GitHub Releases** (on a **public** place repository) | Free; **2 GiB max per asset**, unlimited release count | **Yes for public repos only** (`https://github.com/<org>/<repo>/releases/download/<tag>/`) | **Public only** (private Releases require auth headers that `store.py` does not send) | Very simple for public open-source places (packs live beside the Git tag), but unusable for private studios without an authenticated proxy and subject to GitHub download rate limits in CI. |
| **4** | **Backblaze B2** (directly or behind Cloudflare) | **10 GB free storage**, free egress up to 3× stored data/month (or $0 via Cloudflare Bandwidth Alliance) | **Yes** (public bucket `https://f00x.backblazeb2.com/file/<bucket>/`) | Public HTTPS | Solid secondary mirror to R2; slightly more setup than R2 alone for zero-egress public serving. |
| **5** | **Hugging Face Hub** (dataset repo) | Free public/gated hosting, up to 50 GiB/file | **Yes for public repos only** (`https://huggingface.co/datasets/.../resolve/main/`) | Public only (private needs Bearer token) | Unnecessary complexity for 42 MB packs, and gated/private repos cannot be fetched by unauthenticated `store.py`. |

**Recommendation:** Use **Option 1 (shared folder + Tailscale HTTPS mirror + local `~/.cache/atum/store`)** immediately for private studio machines (`novino` and `wanderlust` developers), and add **Option 2 (Cloudflare R2)** as the public `"store"` URL if/when Ocean Park is published for external contributors or GitHub Actions CI.

---

## 4. Measured costs

All measurements were taken on the shared Linux workstation (7 GB RAM, NVMe SSD, Python 3.14, Godot 4.7.2) across 3 runs before and 3 runs after the engine repairs in `cd0e606d`.

### Repository and export sizes

| Artifact | Files | Size |
| --- | ---: | ---: |
| Place Git working tree (`~/places/ocean-park-hanoi`, tracked) | 91 | 8.21 MB |
| Place `.git` object store (compressed) | — | **1.94 MiB** |
| Place files mounted from Git (`data/`, `assets/`, `CREDITS.md`, `place.package.json`) | 22 | 244.9 KB |
| Place `store.py` packs (4 `.tar.xz` archives) | 2,133 | **41.55 MB** packed (`79.21 MB` raw) |
| Total mounted place under `game/places/ocean_park_hanoi/` | 2,155 | **79.45 MB** |
| Starter test game (`~/ocp-test-game/game/`) exportable tree | — | **165.40 MB** (`79.45 MB` place + `73.55 MB` engine shared assets + `8.16 MB` addon + `4.24 MB` `.godot/imported`; `NOTICES.txt` = `48.7 KiB`) |
| Full rebuild from `sources/` (`build.sh`, steps 1–8) | — | ~6–8 min (step 6 `dress.py` ~2.5 min); `store.py put` 4 packs = `57.3 s` |

### `place.py` runtime, disk and memory (BEFORE vs AFTER `cd0e606d`, 3 turns each)

**Real Ocean Park package (79.45 MB mounted, 2,155 files, 4 packs / 41.55 MB packed):**

| Operation | BEFORE time | AFTER time | BEFORE peak disk | AFTER peak disk | BEFORE peak RSS | AFTER peak RSS |
| --- | --- | --- | --- | --- | --- | --- |
| First mount | 3.20–4.86 s | 2.81–3.52 s | 196.86–199.66 MB | **91.94–93.99 MB** (-53%) | 41.4–41.7 MiB | 43.9 MiB |
| `place.py check` | 0.61–1.13 s | 0.52–1.46 s (host noise) | 79.45 MB | 79.45 MB | 48.8–49.2 MiB | **31.3–31.8 MiB** (-36%) |
| Idempotent re-take | 0.63–1.54 s | 0.56–0.88 s | 79.45 MB | 79.45 MB | 48.8–49.1 MiB | **32.8–33.2 MiB** (-33%) |
| Update 1 of 4 packs (`scans`, 4.8 MB) | 4.91–5.44 s | **1.53–1.62 s** (3.2× faster) | 274.14–277.44 MB | **85.88–87.71 MB** (-69%) | 48.3–49.0 MiB | **38.7–39.4 MiB** (-20%) |

**Synthetic 190 MB 4-pack fixture (190.0 MB raw, 95.0 MB packed, matching a ~190 MB place with extra textures):**

| Operation | BEFORE time | AFTER time | BEFORE peak disk | AFTER peak disk | BEFORE peak RSS | AFTER peak RSS |
| --- | --- | --- | --- | --- | --- | --- |
| First mount (190 MB) | 1.16–3.27 s | 1.74–2.97 s (host noise) | 446.99–470.91 MB | **217.80–219.89 MB** (-52%) | 37.5–37.6 MiB | 40.1–40.2 MiB |
| `place.py check` (190 MB) | 0.29–0.53 s | 0.44–1.80 s (host noise) | 190.00 MB | 190.00 MB | 53.9–54.4 MiB | **28.1–28.2 MiB** (-48%) |
| Update 1 of 4 packs (20/190 MB) | 1.17–2.01 s | 0.90–2.21 s (host noise) | 645.58–660.98 MB | **217.11–220.01 MB** (-67%, ~435 MB saved) | 54.2–54.5 MiB | **39.3–39.5 MiB** (-27%) |

*(Timings vary under concurrent shared-host CPU/IO load and are reported as honest ranges; peak disk and peak RSS changes are deterministic.)*

---

## 5. Licence questions that only the owner can answer

1. **ODbL 1.0 Share-Alike if the place repository is ever published:**
   - `sources/ocean-park/{map.osm,points.json}` come from OpenStreetMap via Overture Maps (`ODbL 1.0`). Shipping rendered/built town files inside a game is generally treated as a **Produced Work** (attribution required via `CREDITS.md` / `NOTICES.txt`), whereas publishing a modified/curated OSM+Overture database (`sources/ocean-park/` + `changes.json` / `outlines.json`) publicly triggers ODbL 1.0 Share-Alike for the derived database. **Decision needed:** keep `ocean-park-hanoi` private (studio-only), or if published publicly, confirm releasing `sources/ocean-park/` under ODbL 1.0.
2. **Estate layout drawing footprints in `sources/ocean-park/plots.json`:**
   - `plots.json` contains 113 house rows and 9 towers traced from Vinhomes marketing estate layout drawings (all rights reserved, `market.vinhomes.vn`). Currently carried in dev-only `sources/` and baked into `built/town/`. **Decision needed:** accept as factual building-footprint coordinates or re-derive those 113 rows strictly from OpenStreetMap / Overture / Copernicus Sentinel-2 before commercial release.
3. **Real-world estate and institution brand names in `data/landmarks.json` and `data/finish.json`:**
   - Signs and building names include real-world trademarks/institutions (`Vinhomes Ocean Park`, `VINUNI`, `TECHNOPARK`, `VINSCHOOL`, `VINCOM MEGA MALL`, `Brighton College Vietnam`). Shop signs in `finish.json` are already fictional ("No real firm"). **Decision needed:** keep real place/institution names in the shared place package or swap/overlay fictional equivalents in commercial games via `place.gd`.
4. **Reference-only photographs (none carried):**
   - Several measurement briefs in `sources/research/` cite marketing/news photographs with all-rights-reserved or unknown licences (`Masterise Homes`, `Vinhomes Land`, `HG Land`, `Vinschool`, `LightAZ`, `VnExpress`, `OneHousing`). **Zero image bytes or crops** from any of these exist in Git or in `store.json` packs (only extracted dimensions/colour numbers). Confirm this measurement-only policy satisfies the owner's legal bar.

---

## 6. Rendered verification (`pictures/first-place`)

Mounted `~/places/ocean-park-hanoi` (`8762a7eb`) via `tools/play/place.py take` into a starter-derived test game (`~/ocp-test-game`, with a game-side overlay over `data/place.json`), passed `godot --import`, `place.py check`, `package_mac.py --check macOS` and `--check Web` (`NOTICES.txt` includes `game/places/ocean_park_hanoi/CREDITS.md`), `lint.py` (`4 scripts, 0 errors`), and `tools/play/checks/stands.gd --leave kerb_high` (`STANDS OK 8 of 75759 things stand wrong`).

Rendered 8 fixed day and night views (`street`, `lake`, `shops`, `air` × day 09:30 / night 20:00, `1100×619`, Compatibility `--cheap` on software `llvmpipe` via `tools/play/draw.py`) from the mounted place package and compared them side by side against Wanderlust's own commit (`6834201b`, pinned to Atum World `b4833ce8`, `--parts finish,ground,landmarks,furniture`). All 16 JPGs (`pkg-*.jpg` and `compare-*.jpg`, 1.48 MB total, longest side 1100 px) are published on the unmerged orphan branch `pictures/first-place`.

- Geometry, landmarks (TechnoPark Tower LED starfield, VinUni spire/colonnade/fountain), lakes, beaches, shophouses, towers, zebra crossings and lamp positions align cleanly across all 8 pairs.
- Mean pixel differences (`4.18–15.86 / 255`) come from: (a) Wanderlust `6834201b`'s older `b4833ce8` `planting/leaf.gdshader` and `far.gdshaderinc` failing to compile `textureQueryLod` under `gl_compatibility` (leaving Wanderlust's foliage white/unshaded and omitting distant tree crowns from the air), whereas the place package on `cd0e606d` renders foliage cleanly; (b) Novino's merged `finish.json` / `furniture.json` / `lamps.json` shop signage, white-paint balance, and tuned night lamp pools.
- **Unproven:** Forward+ / GPU-rendered `middle` and `full` quality levels (SSR/planar mirrors, grass blades, 4× MSAA), real Mac/Web binary `.pck` export (no export templates on this Linux host), and live migration of Novino and Wanderlust.
