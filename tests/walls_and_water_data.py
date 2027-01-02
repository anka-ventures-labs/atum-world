#!/usr/bin/env python3
"""Generate two invented towns (front records, beside.bin, paving maps, lagoon shores and lamp lists)
for testing fronts, paving, lagoon, mirror and skyline settings without any place data.

    python3 tests/walls_and_water_data.py OUT_DIR

Creates OUT_DIR/place_a (bright harbour quarter) and OUT_DIR/place_b (northern brick market town).
"""
import json
import math
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from shapely.geometry import box

HERE = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE))
from tools.fronts.bake import bake
from tools.lagoon import shores

# Place A: invented sunlit avenue with deep shops, balconies, blind walls, wet boulevard and sandy lake.
STYLES_A = {
    "true_colour": True,
    "skins": {
        "plaster": {"metres": 2.4, "rough": 0.85, "own": 0.25},
        "bright": {"metres": 1.6, "rough": 0.45},
    },
    "palettes": {
        "cream": {
            "wall": ["#dfd7c8", "plaster"],
            "accent": ["#c6b499", "plaster"],
            "trim": ["#efeae0", "bright"],
            "frame": ["#3b3835", "bright"],
            "rail": ["#343230", "bright"],
            "base": ["#a9a094", "plaster"],
            "roof": ["#6b5d54", "plaster"],
            "sign": ["#b8422b", "bright"],
            "door": ["#4c4640", "bright"],
            "louvre": ["#525852", "bright"],
            "glass": ["#8b7e6d", 0.22],
            "clear": ["#a8b8c0", 0.18],
            "deck": ["#7e7a72", "plaster"],
            "light": ["#ffe0b0", 1.0],
            "lived": 1.0,
            "age": 0.65,
            "curtains": 1.0,
        },
        "ochre": {
            "like": "cream",
            "wall": ["#d4bd98", "plaster"],
            "accent": ["#b68e62", "plaster"],
            "age": 0.8,
        },
    },
    "kinds": {
        "blank": {"back": "blind"},
        "pier": {"back": "blind", "proud": 0.24},
        "shop": {
            "left": 0.25, "right": 0.25, "sill": 0.0, "head": 0.75, "deep": 0.22,
            "panes": 2, "room": 9.5, "shelves": 0.9, "lit": 1.45,
            "hood": 0.65, "hood_out": 0.18, "hood_slot": "sign", "signs": 1.0,
        },
        "shutter_shop": {
            "left": 0.25, "right": 0.25, "sill": 0.0, "head": 0.75, "deep": 0.25,
            "back": "shutter", "slats": 0.08, "room": 9.0, "shelves": 0.9, "lit": 1.45,
            "hood": 0.65, "hood_out": 0.18, "hood_slot": "sign", "signs": 1.0,
        },
        "flat": {
            "left": 0.45, "right": 0.45, "sill": 0.85, "head": 0.45, "deep": 0.18,
            "panes": 2, "transom": 1.9, "room": 4.5, "out": 0.85, "rail": "bars",
            "washing": 0.45, "plants": 0.55, "shut": 0.35, "screen": 0.3, "ac": 0.4,
        },
        "upper": {
            "left": 0.5, "right": 0.5, "sill": 0.9, "head": 0.45, "deep": 0.18,
            "panes": 2, "room": 4.5, "band": 0.18, "band_out": 0.14,
            "plants": 0.4, "shut": 0.3,
        },
        "cap": {"body": "hip", "inset": 0.35},
    },
    "usual": "avenue",
    "signs": [
        {"say": "CORNER CAFE", "trade": "cafe"},
        {"say": "NORTH BOOKS", "trade": "books"},
        {"say": "LINEN HOUSE", "trade": "clothes"},
        {"say": "OLD BAKERY", "trade": "bakery"},
        {"say": "HARBOUR GROCER", "trade": "grocer"},
        {"say": "APOTHECARY", "trade": "pharmacy"},
    ],
    "styles": {
        "avenue": {
            "storey": 3.1,
            "palettes": ["cream", "ochre"],
            "unit": 9.0,
            "face": "wide",
            "zones": [
                {
                    "floors": 1,
                    "height": 3.5,
                    "rows": {
                        "front": {"repeat": [["shop", 4.0], ["pier", 0.9], ["shutter_shop", 3.6]], "plain": "blank"},
                        "side": "blank",
                        "party": "blank",
                    },
                },
                {
                    "rows": {
                        "front": {"repeat": [["flat", 3.4], ["upper", 2.8], ["pier", 0.9]], "plain": "blank"},
                        "side": "blank",
                        "party": "blank",
                    },
                },
            ],
            "roof": [{"kind": "hip", "pitch": 25, "over": 0.25}],
        },
    },
}

# Place B: completely unlike northern brick town (deep red brick, slate, stone quays, darker water, different trades).
STYLES_B = {
    "true_colour": True,
    "skins": {
        "brick": {"metres": 1.4, "rough": 0.92, "own": 0.35},
        "slate": {"metres": 1.8, "rough": 0.55},
    },
    "palettes": {
        "redbrick": {
            "wall": ["#7c392d", "brick"],
            "accent": ["#5c2d24", "brick"],
            "trim": ["#c7bfb2", "slate"],
            "frame": ["#272b2f", "slate"],
            "rail": ["#222528", "slate"],
            "base": ["#595652", "slate"],
            "roof": ["#393e44", "slate"],
            "sign": ["#243b4a", "slate"],
            "door": ["#2d3339", "slate"],
            "louvre": ["#3d4248", "slate"],
            "glass": ["#6b7c88", 0.28],
            "clear": ["#90a2ad", 0.16],
            "deck": ["#4c5156", "slate"],
            "light": ["#ffe6be", 1.0],
            "lived": 0.95,
            "age": 0.75,
            "curtains": 0.9,
        },
        "brownbrick": {
            "like": "redbrick",
            "wall": ["#6a4b3c", "brick"],
            "trim": ["#b8b2a6", "slate"],
        },
    },
    "kinds": {
        "blank": {"back": "blind"},
        "pier": {"back": "blind", "proud": 0.18},
        "shop": {
            "left": 0.3, "right": 0.3, "sill": 0.0, "head": 0.7, "deep": 0.2,
            "panes": 3, "room": 8.5, "shelves": 0.95, "lit": 1.5,
            "hood": 0.6, "hood_out": 0.15, "hood_slot": "sign", "signs": 1.0,
        },
        "sash": {
            "left": 0.5, "right": 0.5, "sill": 0.95, "head": 0.4, "deep": 0.16,
            "panes": 2, "transom": 1.8, "room": 4.2, "surround": 0.14, "cornice": 0.28,
            "plants": 0.25, "shut": 0.45,
        },
        "gable": {"body": "hip", "inset": 0.0},
    },
    "usual": "market",
    "signs": [
        {"say": "IRONMONGER", "trade": "hardware"},
        {"say": "QUAY BOOKS", "trade": "books"},
        {"say": "MILL BAKERY", "trade": "bakery"},
        {"say": "NORTH CHEMIST", "trade": "pharmacy"},
    ],
    "styles": {
        "market": {
            "storey": 3.0,
            "palettes": ["redbrick", "brownbrick"],
            "unit": 5.0,
            "face": "wide",
            "zones": [
                {
                    "floors": 1,
                    "height": 3.3,
                    "rows": {
                        "front": {"repeat": [["shop", 4.2], ["pier", 0.8]], "plain": "blank"},
                        "side": "blank",
                        "party": "blank",
                    },
                },
                {
                    "rows": {
                        "front": {"repeat": [["sash", 2.6], ["pier", 0.6]], "plain": "blank"},
                        "side": "blank",
                        "party": "blank",
                    },
                },
            ],
            "roof": [{"kind": "gable", "pitch": 38, "over": 0.2}],
        },
    },
}


def write_town(folder: Path, houses: list[dict]) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    walls, sections, rows, grouped = [], [], [], {}
    for k, h in enumerate(houses):
        key = (math.floor(h["shape"].centroid.x / 64), math.floor(h["shape"].centroid.y / 64))
        grouped.setdefault(key, []).append(k)
    for (i, j), some in sorted(grouped.items()):
        first = len(walls)
        for k in some:
            h = houses[k]
            c = np.array(h["shape"].exterior.coords)
            if h["shape"].exterior.is_ccw:
                c = c[::-1]
            walls += [[*b, *a, h["top"]] for a, b in zip(c, c[1:])]
        sections.append({"id": f"s_{i}_{j}", "walls": [first, len(walls) - first]})
    for k, h in enumerate(houses):
        minx, minz, maxx, maxz = h["shape"].bounds
        # Wide east-west edges face the boulevard and lake; narrow side edges stay blind side walls.
        edges = [[float(maxx), float(maxz), float(minx), float(maxz)], [float(minx), float(minz), float(maxx), float(minz)]]
        rows.append({
            "id": f"way/{k}",
            "name": "",
            "use": "yes",
            "height": h["top"] - h["foot"],
            "foot": h["foot"],
            "top": h["top"],
            "middle": [float(h["shape"].centroid.x), float(h["shape"].centroid.y)],
            "fronts": edges,
        })
    (folder / "walls.bin").write_bytes(np.array(walls, "<f4").reshape(-1, 5).tobytes())
    (folder / "town.json").write_text(json.dumps({"version": 1, "sections": sections}))
    (folder / "buildings.json").write_text(json.dumps(rows))


def write_maps(folder: Path, town_rect: tuple[float, float, float, float], road_z: tuple[float, float], water_box: tuple[float, float, float, float], houses: list[dict]) -> None:
    """Write land.bin, near.bin, lies.bin covering town_rect = (x0, z0, w, h) at 1 m/px."""
    x0, z0, w, h = town_rect
    W, H = int(w), int(h)
    xs = x0 + np.arange(W) + 0.5
    zs = z0 + np.arange(H) + 0.5
    X, Z = np.meshgrid(xs, zs)

    # Row indices in paving rows table: 0=road, 1=pavement, 2=grass
    land = np.zeros((H, W, 3), dtype=np.uint8)
    land[:, :, 0] = 1  # pavement default
    in_road = (Z >= road_z[0]) & (Z <= road_z[1])
    land[in_road, 0] = 0  # road
    in_grass = (Z > road_z[1] + 4.0) & (Z < water_box[1])
    land[in_grass, 0] = 2  # grass
    # Bearing: east-west street = 0 rad -> 0
    land[:, :, 1] = 0

    # near_: R = dist from lane centre / 2.55, G = dist from road edge / 6.4, B = dist from wall / 8.0
    near = np.full((H, W, 3), 255, dtype=np.uint8)
    lane_mid = 0.5 * (road_z[0] + road_z[1])
    lane_dist = np.abs(Z - lane_mid)
    road_edge = np.minimum(np.abs(Z - road_z[0]), np.abs(Z - road_z[1]))
    road_edge = np.where(in_road, 0.0, road_edge)
    wall_dist = np.abs(Z - 0.0)
    near[:, :, 0] = np.clip(lane_dist / 2.55 * 255.0, 0, 255).astype(np.uint8)
    near[:, :, 1] = np.clip(road_edge / 6.4 * 255.0, 0, 255).astype(np.uint8)
    near[:, :, 2] = np.clip(wall_dist / 8.0 * 255.0, 0, 255).astype(np.uint8)

    # lies.bin: 1=road, 2=pavement, 6=grass, 9=water, 10=house
    lies = np.full((H, W), 2, dtype=np.uint8)
    lies[in_road] = 1
    lies[in_grass] = 6
    in_water = (X >= water_box[0]) & (X <= water_box[2]) & (Z >= water_box[1]) & (Z <= water_box[3])
    lies[in_water] = 9
    for b in houses:
        minx, minz, maxx, maxz = b["shape"].bounds
        in_house = (X >= minx) & (X <= maxx) & (Z >= minz) & (Z <= maxz)
        lies[in_house] = 10

    Image.fromarray(land, "RGB").save(folder / "land.bin", format="WEBP", lossless=True)
    Image.fromarray(near, "RGB").save(folder / "near.bin", format="WEBP", lossless=True)
    Image.fromarray(lies, "L").save(folder / "lies.bin", format="WEBP", lossless=True)


def build_place(out: Path, styles: dict, sandy: bool, water_cfg: dict) -> None:
    out.mkdir(parents=True, exist_ok=True)
    # Street runs along z in [2, 12], north buildings at z in [-16, 0], lake at z in [18, 62], far buildings at z in [68, 84].
    houses = [
        {"shape": box(-38, -14, -22, 0), "foot": 0.0, "top": 14.0},
        {"shape": box(-20, -16, -2, 0), "foot": 0.0, "top": 22.0},
        {"shape": box(0, -15, 18, 0), "foot": 0.0, "top": 17.0},
        {"shape": box(20, -14, 38, 0), "foot": 0.0, "top": 25.0},
        # Far side of the lake (reflected in the lake mirror and visible in the skyline ring)
        {"shape": box(-34, 68, -10, 84), "foot": 0.0, "top": 19.0},
        {"shape": box(-6, 68, 16, 84), "foot": 0.0, "top": 27.0},
        {"shape": box(20, 68, 42, 84), "foot": 0.0, "top": 16.0},
    ]
    town_dir = out / "town"
    fronts_dir = out / "fronts"
    write_town(town_dir, houses)
    (out / "styles.json").write_text(json.dumps(styles, indent=2))
    bake(town_dir, styles, {}, fronts_dir)

    # Compute beside.bin via tools.fronts.beside
    subprocess.run(
        [sys.executable, "-m", "tools.fronts.beside", str(out / "styles.json"), str(fronts_dir), str(out / "beside.bin")],
        cwd=str(HERE),
        check=True,
    )

    # Build lagoon shores.glb.bin
    lake_poly = box(-46, 18, 46, 62)
    shores(out / "shores.glb.bin", [(lake_poly, "lake", lambda _x, _z: 0.0)], {"lake": water_cfg})

    # Write paving maps covering [-64, -32, 128, 128]
    town_rect = (-64.0, -32.0, 128.0, 128.0)
    write_maps(out, town_rect, (2.0, 12.0), (-46.0, 18.0, 46.0, 62.0), houses)

    # Street lamps along the boulevard and lakeshore
    lamps = []
    for x in range(-42, 48, 14):
        lamps.append([float(x), 6.5, 1.4])
        lamps.append([float(x) + 7.0, 6.5, 12.6])
        lamps.append([float(x) + 3.5, 5.5, 65.0])
    meta = {
        "town_rect": list(town_rect),
        "sandy": sandy,
        "water": {"lake": water_cfg},
        "lamps": lamps,
    }
    (out / "meta.json").write_text(json.dumps(meta, indent=2))


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit("Usage: walls_and_water_data.py OUT_DIR")
    root = Path(sys.argv[1])
    water_a = {
        "level": -0.15,
        "shelf": [[0.0, 0.0], [3.5, -0.35], [8.0, -1.5]],
        "depth": 2.4,
        "bed": {"scan": "paver", "metres": 2.2, "tone": [0.58, 0.54, 0.44], "tiles": 0.0},
        "shore": {"scan": "paver", "metres": 2.0, "low": [0.46, 0.42, 0.34], "high": [0.74, 0.70, 0.60], "relief": 1.0},
        "loss": [0.35, 0.07, 0.04],
        "body": [0.02, 0.08, 0.09],
        "wind": 1.8,
        "lap": 0.008,
    }
    water_b = {
        "level": -0.25,
        "shelf": [[0.0, 0.0], [2.2, -0.5], [6.0, -2.0]],
        "depth": 3.0,
        "bed": {"scan": "granite", "metres": 1.8, "tone": [0.34, 0.33, 0.30], "tiles": 0.0},
        "shore": {"scan": "granite", "metres": 1.6, "low": [0.28, 0.27, 0.26], "high": [0.52, 0.50, 0.48], "relief": 1.1},
        "loss": [0.58, 0.26, 0.18],
        "body": [0.01, 0.03, 0.035],
        "wind": 3.2,
        "lap": 0.01,
    }
    build_place(root / "place_a", STYLES_A, True, water_a)
    build_place(root / "place_b", STYLES_B, False, water_b)
    print(f"WALLS AND WATER DATA OK: {root}")


if __name__ == "__main__":
    main()
