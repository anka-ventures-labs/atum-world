# California Place Packages · Visual Comparison (`pictures/california-place`)

Unmerged orphan branch holding 12 side-by-side comparison JPGs (865.6 KiB total) between
Wanderlust (`places/bixby`, commit `a29653e2`) on the left and the standalone Atum World test
game mounting the extracted California place packages (`california_big_sur`,
`california_santa_monica`, `california_san_francisco`, `california_coast_approaches`) on the
right, rendered in Godot 4.7.2 Compatibility (Mesa llvmpipe, 960x540 per side, MSAA disabled).

| View | `compare_views.py` mean diff | Points > threshold | Draws (WL vs Test Game) | Notes |
| --- | ---: | ---: | --- | --- |
| `bixby_overlook_day.jpg` | 2.21 / 255 | 2.26% | 1167 vs 1167 | Identical geometry/draws/tris (3,934,770); minor scan mipmap/compression & ocean surf phase diff |
| `bixby_overlook_night.jpg` | 0.49 / 255 | 0.04% | 1088 vs 1088 | Identical geometry/draws/tris (3,477,800) |
| `bixby_road_day.jpg` | 2.29 / 255 | 1.36% | 1262 vs 1262 | Identical geometry/draws/tris (4,516,638); minor asphalt scan compression diff |
| `bixby_road_night.jpg` | 0.39 / 255 | 0.00% | 1123 vs 1123 | Identical geometry/draws/tris (3,848,978) |
| `little_sur_bridge_day.jpg` | 4.48 / 255 | 6.83% | 500 vs 500 | Identical geometry/draws/tris (2,707,939); animated river ripples & alder wind sway phase |
| `little_sur_bridge_night.jpg` | 0.60 / 255 | 0.91% | 374 vs 374 | Identical geometry/draws/tris (1,908,076) |
| `point_sur_road_day.jpg` | 2.10 / 255 | 3.49% | 392 vs 392 | Identical geometry/draws/tris (2,223,134); scrub wind & ocean surf phase |
| `point_sur_road_night.jpg` | 0.15 / 255 | 0.01% | 339 vs 339 | Identical geometry/draws/tris (1,710,794) |
| `sm_23rd_st_day.jpg` | 16.81 / 255 | 19.10% | 176 (T1) / 405 (T2-3) vs 302 | Road/kerbs/trees align; test game synchronously opens `sm_homes`/`sm_homes_2`/`sm_homes_7` showing 23rd St houses while WL `sm_streets.gd` streams parcels async |
| `sm_23rd_st_night.jpg` | 3.29 / 255 | 6.15% | 78 vs 155 | Same house-streaming difference under night sky |
| `sm_berkeley_st_day.jpg` | 10.83 / 255 | 8.16% | 169 vs 99 | Road/kerbs/trees align; WL async streamer paged `sm_homes_5`/`sm_homes_6` on Berkeley St while test game only mounted `sm_homes`/`sm_homes_2`/`sm_homes_7` |
| `sm_berkeley_st_night.jpg` | 1.39 / 255 | 2.18% | 145 vs 49 | Same parcel subset difference at night |
