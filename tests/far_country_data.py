#!/usr/bin/env python3
"""Generate synthetic two-place test data for landscape/far_country.gd:
  1. delta_plain  - low flat river delta (20.5 N) with mapped town edge, canals, dykes,
                    wet ditches, clustered & ribbon villages (4 house kinds) and shelterbelts
  2. dry_upland   - rolling dry upland plateau (43.5 N, y ~ 60 m hills) with crossroads town,
                    wide dry grain fields, scattered stone farmsteads (3 house kinds) and windbreaks

    python3 tests/far_country_data.py OUT_DIR
"""
import json
import math
import struct
import sys
import zlib
from pathlib import Path

import numpy as np
from PIL import Image


def save_webp_r8(path: Path, arr: np.ndarray) -> None:
    img = Image.fromarray(arr.astype(np.uint8), mode="L")
    img.save(path, format="WEBP", lossless=True)


def save_webp_rg(path: Path, r: np.ndarray, g: np.ndarray) -> None:
    b = np.zeros_like(r, dtype=np.uint8)
    rgb = np.stack([r.astype(np.uint8), g.astype(np.uint8), b], axis=-1)
    Image.fromarray(rgb, mode="RGB").save(path, format="WEBP", lossless=True)


def save_still_sky(path: Path, size: int, height_m: np.ndarray, sky_share: np.ndarray) -> None:
    """Write deflated RGBA16F texture in environment/still.gd format (R=sky, G=sun, B=height, A=ground)."""
    rgba = np.zeros((size, size, 4), dtype=np.float16)
    rgba[..., 0] = sky_share.astype(np.float16)
    rgba[..., 1] = np.float16(1.0)
    rgba[..., 2] = height_m.astype(np.float16)
    rgba[..., 3] = np.float16(0.0)
    raw = rgba.tobytes()
    assert len(raw) == size * size * 8
    path.write_bytes(zlib.compress(raw, level=6))


def grade_table(warm_city: list[float], dusk_blue: list[float], day_tint: list[float]) -> list[dict]:
    return [
        {
            "sun": -24.0, "exposure": 1.38, "trust": 0.0, "tint": [1.0, 1.0, 1.0],
            "cloud": 0.15, "fill": [0.0, 0.0, 0.0], "night_fill": [0.012, 0.014, 0.020],
            "city": warm_city, "dusk": [0.0, 0.0, 0.0],
            "white": 12.0, "contrast": 1.30, "colour": 1.02,
            "curve": 0.12, "low": [0.002, 0.002, 0.004], "high": [1.0, 0.99, 0.98],
            "haze": 0.65, "veil": 0.18, "glare": 0.0,
        },
        {
            "sun": -6.0, "exposure": 1.26, "trust": 0.12, "tint": [1.03, 0.99, 0.98],
            "cloud": 0.25, "fill": [0.04, 0.04, 0.05], "night_fill": [0.008, 0.010, 0.016],
            "city": [c * 0.45 for c in warm_city], "dusk": dusk_blue,
            "white": 13.5, "contrast": 1.32, "colour": 1.06,
            "curve": 0.14, "low": [0.002, 0.002, 0.005], "high": [1.02, 0.99, 0.97],
            "haze": 0.85, "veil": 0.22, "glare": 0.20,
        },
        {
            "sun": 6.0, "exposure": 1.15, "trust": 0.25, "tint": [1.04, 1.00, 0.95],
            "cloud": 0.30, "fill": [0.08, 0.07, 0.06], "night_fill": [0.0, 0.0, 0.0],
            "city": [0.0, 0.0, 0.0], "dusk": [d * 0.18 for d in dusk_blue],
            "white": 15.0, "contrast": 1.34, "colour": 1.04,
            "curve": 0.08, "low": [0.0, 0.0, 0.0], "high": [1.0, 1.0, 1.0],
            "haze": 0.95, "veil": 0.16, "glare": 0.35,
        },
        {
            "sun": 35.0, "exposure": 1.08, "trust": 0.30, "tint": day_tint,
            "cloud": 0.25, "fill": [0.10, 0.095, 0.085], "night_fill": [0.0, 0.0, 0.0],
            "city": [0.0, 0.0, 0.0], "dusk": [0.0, 0.0, 0.0],
            "white": 16.0, "contrast": 1.35, "colour": 1.02,
            "curve": 0.04, "low": [0.0, 0.0, 0.0], "high": [1.0, 1.0, 1.0],
            "haze": 0.90, "veil": 0.12, "glare": 0.15,
        },
    ]


def build_delta_plain(out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    frame = [-1200.0, -1000.0, 2400.0, 2000.0]
    n = 1024
    xs = np.linspace(frame[0], frame[0] + frame[2], n, endpoint=False) + frame[2] / (2 * n)
    zs = np.linspace(frame[1], frame[1] + frame[3], n, endpoint=False) + frame[3] / (2 * n)
    gx, gz = np.meshgrid(xs, zs)

    # lies.bin: 0=nothing, 1=road, 2=pavement, 3=path, 4=kerb, 5=ground, 6=grass, 7=wood, 8=sand, 9=water, 10=house
    lies = np.zeros((n, n), dtype=np.uint8)
    land_r = np.zeros((n, n), dtype=np.uint8)  # 0=grass
    land_g = np.zeros((n, n), dtype=np.uint8)

    # Urban town core inside [-920..920, -760..760], surrounded by soft edge margin (0=nothing)
    in_core = (np.abs(gx) < 920.0) & (np.abs(gz) < 760.0)
    lies[in_core] = 5  # plain ground
    land_r[in_core] = 5  # yard

    # Green parks inside town
    park = (gx > -750.0) & (gx < -220.0) & (gz > -620.0) & (gz < -160.0)
    lies[park] = 6  # grass
    land_r[park] = 0

    # Town blocks / houses
    for bx in (-640.0, -320.0, 140.0, 440.0, 700.0):
        for bz in (-480.0, -140.0, 200.0, 500.0):
            if bx < -200.0 and bz < -120.0:
                continue
            blk = (np.abs(gx - bx) < 88.0) & (np.abs(gz - bz) < 68.0)
            lies[blk] = 10  # house

    # Lake + sandy shore inside east-south town quadrant
    lake_d = np.hypot((gx - 420.0) * 0.85, gz + 340.0)
    sand_ring = (lake_d >= 165.0) & (lake_d < 215.0)
    water_body = lake_d < 165.0
    lies[sand_ring] = 8  # sand
    lies[water_body] = 9  # water

    # Main avenues extending cleanly to the mapped town edges and continuing to the dyke
    ave_ns = np.abs(gx) < 16.0
    ave_ew = np.abs(gz) < 15.0
    ring_ns = (np.abs(np.abs(gx) - 520.0) < 10.0) & (np.abs(gz) < 1000.0)
    ring_ew = (np.abs(np.abs(gz) - 340.0) < 10.0) & (np.abs(gx) < 1200.0)
    pav = ((np.abs(gx) < 24.0) | (np.abs(gz) < 23.0)) & in_core
    lies[pav] = 2
    roads = ave_ns | ave_ew | ring_ns | ring_ew
    lies[roads] = 1
    # Keep water clear of ring road where they meet
    lies[water_body] = 9

    drifts = np.clip((180.0 + 60.0 * np.sin(gx * 0.004) * np.cos(gz * 0.005)), 40, 255).astype(np.uint8)

    # Precomputed sky visibility & building height map (environment/still.gd)
    sky_n = 128
    s_side = max(frame[2], frame[3])
    s_cx = frame[0] + frame[2] * 0.5
    s_cz = frame[1] + frame[3] * 0.5
    sxs = np.linspace(s_cx - s_side * 0.5, s_cx + s_side * 0.5, sky_n, endpoint=False) + s_side / (2 * sky_n)
    szs = np.linspace(s_cz - s_side * 0.5, s_cz + s_side * 0.5, sky_n, endpoint=False) + s_side / (2 * sky_n)
    sgx, sgz = np.meshgrid(sxs, szs)
    b_height = np.zeros((sky_n, sky_n), dtype=np.float32)
    sky_vis = np.ones((sky_n, sky_n), dtype=np.float32)
    for bx in (-640.0, -320.0, 140.0, 440.0, 700.0):
        for bz in (-480.0, -140.0, 200.0, 500.0):
            if bx < -200.0 and bz < -120.0:
                continue
            dx = np.maximum(np.abs(sgx - bx) - 88.0, 0.0)
            dz = np.maximum(np.abs(sgz - bz) - 68.0, 0.0)
            dist = np.hypot(dx, dz)
            inside = (np.abs(sgx - bx) < 88.0) & (np.abs(sgz - bz) < 68.0)
            b_height[inside] = 28.0
            # Canyon darkening near building footprints
            sky_vis = np.minimum(sky_vis, np.clip(0.42 + 0.58 * (dist / 55.0), 0.42, 1.0))

    save_webp_r8(out / "lies.bin", lies)
    save_webp_rg(out / "land.bin", land_r, land_g)
    save_webp_r8(out / "drifts.bin", drifts)
    save_still_sky(out / "sky.bin", sky_n, b_height, sky_vis)

    rows = {
        "grass": {"scan": "grass_lawn", "metres": 1.6, "low": [0.18, 0.25, 0.09], "high": [0.38, 0.46, 0.18], "drift": {"tint": [1.8, 1.12, 0.96], "metres": 14.0}},
        "road": {"scan": "asphalt", "metres": 2.1, "low": [0.24, 0.24, 0.235], "high": [0.39, 0.385, 0.375], "street": True},
        "pavement": {"scan": "concrete", "metres": 2.5, "low": [0.46, 0.45, 0.43], "high": [0.64, 0.625, 0.60]},
        "path": {"scan": "concrete", "metres": 2.5, "low": [0.48, 0.44, 0.38], "high": [0.66, 0.61, 0.54]},
        "kerb": {"scan": "concrete", "metres": 2.5, "low": [0.45, 0.43, 0.40], "high": [0.63, 0.61, 0.57]},
        "yard": {"scan": "concrete", "metres": 2.5, "low": [0.48, 0.47, 0.45], "high": [0.66, 0.64, 0.62]},
        "leaves": {"scan": "soil", "metres": 4.0, "low": [0.16, 0.15, 0.08], "high": [0.32, 0.30, 0.17]},
        "sand": {"scan": "sand", "metres": 2.2, "low": [0.68, 0.65, 0.60], "high": [0.87, 0.84, 0.79]},
        "concrete": {"scan": "concrete", "metres": 2.5, "low": [0.40, 0.39, 0.37], "high": [0.58, 0.56, 0.53]},
    }
    row_of = ["grass", "road", "pavement", "path", "kerb", "yard", "grass", "leaves", "sand", "grass", "concrete"]

    kinds = [
        {
            "name": "rowhouse",
            "share": 0.42,
            "width": [4.2, 6.2],
            "depth": [10.0, 15.5],
            "storeys": [2, 4],
            "storey_height": 3.2,
            "roof": ["parapet", "flat", "gable"],
            "roof_rise": [1.3, 2.4],
            "wall_tones": ["#d8cca8", "#ccc4ae", "#e0c892", "#b8c2b4", "#cfb59e", "#e4ded0"],
            "roof_tones": ["#7b3c2d", "#3d556e", "#76726d", "#8d4632"],
            "side_color": "#7d776f",
            "side_mix": 0.65,
            "windows": "front",
            "window_grid": [2.2, 3.2],
            "lit_share": 0.52,
        },
        {
            "name": "cottage",
            "share": 0.36,
            "width": [5.8, 8.6],
            "depth": [7.5, 11.5],
            "storeys": [1, 2],
            "storey_height": 3.0,
            "roof": ["gable", "hip"],
            "roof_rise": [1.8, 2.8],
            "hip_inset": 0.28,
            "wall_tones": ["#d9cfa8", "#cbbca2", "#dfd8c6", "#c6c8b6"],
            "roof_tones": ["#8a3d28", "#9c4d34", "#6e3829"],
            "side_mix": 0.12,
            "windows": "all",
            "window_grid": [2.4, 3.0],
            "lit_share": 0.46,
        },
        {
            "name": "workshop",
            "share": 0.14,
            "width": [9.0, 15.0],
            "depth": [12.0, 20.0],
            "storeys": [1, 2],
            "storey_height": 3.8,
            "roof": ["shed", "gable"],
            "roof_rise": [1.4, 2.4],
            "wall_tones": ["#b4b2a8", "#9e9c94", "#c8c2b4"],
            "roof_tones": ["#35587a", "#7f3632", "#6c7378"],
            "side_mix": 0.15,
            "windows": "long",
            "window_grid": [3.4, 3.6],
            "lit_share": 0.16,
        },
        {
            "name": "hall",
            "share": 0.08,
            "width": [11.0, 16.0],
            "depth": [14.0, 20.0],
            "storeys": [2, 3],
            "storey_height": 3.5,
            "roof": ["hip"],
            "roof_rise": [2.4, 3.6],
            "hip_inset": 0.32,
            "wall_tones": ["#dfd3b2", "#d8ccb8"],
            "roof_tones": ["#8c3f2c", "#6f3728"],
            "side_mix": 0.0,
            "windows": "all",
            "window_grid": [2.8, 3.4],
            "lit_share": 0.34,
        },
    ]

    meta = {
        "name": "delta_plain",
        "latitude": 20.5,
        "declination": 10.0,
        "ground_y": 0.0,
        "extent": 40000.0,
        "subdivisions": 40,
        "town_frame": frame,
        "still": {"size": sky_n, "frame": [s_cx, s_cz, 1.0 / s_side, 0.0]},
        "exclude": [[-1320.0, -1120.0, 2640.0, 2240.0]],
        "loaded_rect": [-420.0, -340.0, 840.0, 680.0],
        "rows": rows,
        "row_of": row_of,
        "water_mode": "draw",
        "town_blend": 140.0,
        "fields": {
            "block": [320.0, 240.0],
            "warp": [700.0, 250.0],
            "parcel": [12.0, 15.0, 60.0, 32.0],
            "crops": [[0.115, 0.100, 0.052], [0.058, 0.104, 0.028], [0.068, 0.074, 0.064], [0.125, 0.100, 0.068]],
            "shares": [0.16, 0.78, 0.89],
            "widths": [0.5, 5.5, 3.0],
            "detail": True,
            "furrows": 0.58,
            "arterial_canal": [1900.0, 280.0, 11.0, 6.0],
        },
        "dykes": {
            "width": 24.0,
            "crest": 7.0,
            "height": 3.8,
            "bank_color": [0.052, 0.086, 0.030],
            "crest_color": [0.155, 0.142, 0.120],
            "lines": [
                [[-3800.0, -1380.0], [-1400.0, -1420.0], [1600.0, -1520.0], [4600.0, -1820.0]],
                [[1580.0, -2400.0], [1640.0, -800.0], [1740.0, 1200.0], [2100.0, 3600.0]],
                [[0.0, -980.0], [-15.0, -1460.0], [-240.0, -2100.0], [-420.0, -3200.0]],
            ],
        },
        "canals": {
            "width": 28.0,
            "bank_width": 8.0,
            "bank_height": 0.55,
            "water_color": [0.026, 0.054, 0.066],
            "bank_color": [0.048, 0.074, 0.028],
            "lines": [
                [[-3600.0, -1540.0], [-1200.0, -1580.0], [1400.0, -1680.0], [4400.0, -1980.0]],
                [[-1580.0, -2600.0], [-1520.0, -400.0], [-1620.0, 1400.0], [-2000.0, 3400.0]],
            ],
        },
        "villages": {
            "seed": 17,
            "count": 32,
            "density": 0.52,
            "inner_radius": 1750.0,
            "outer_radius": 7400.0,
            "cluster_radius": [120.0, 240.0],
            "core_boost": 1.0,
            "min_spacing": 2.2,
            "avoid_water": True,
            "kinds": kinds,
            "centres": [
                {"at": [-460.0, -1920.0], "radius": 180.0, "density": 0.62, "yaw": 0.18, "layout": "cluster", "core_boost": 1.0},
                {"at": [520.0, -2180.0], "radius": 135.0, "length": 440.0, "density": 0.55, "yaw": 0.08, "layout": "ribbon"},
                {"at": [2240.0, -960.0], "radius": 190.0, "density": 0.58, "yaw": 0.92, "layout": "cluster", "core_boost": 1.0},
            ],
        },
        "trees": {
            "seed": 31,
            "varied": True,
            "forms": ["dome", "dome", "shrub", "conifer"],
            "along_fields": 28,
            "spacing": 16.0,
            "inner_radius": 1500.0,
            "outer_radius": 6200.0,
            "height": [7.5, 14.5],
            "radius": [3.8, 6.8],
            "tones": [[0.038, 0.082, 0.024], [0.052, 0.096, 0.028], [0.030, 0.068, 0.020], [0.068, 0.092, 0.030]],
            "lines": [
                [[-1350.0, -1450.0], [1350.0, -1550.0]],
                [[1680.0, -1200.0], [1760.0, 900.0]],
            ],
        },
        "grade": grade_table([0.16, 0.095, 0.048], [0.055, 0.090, 0.22], [1.0, 1.0, 1.0]),
        "air_fog": {"begin": 90.0, "end": 1800.0, "curve": 0.62, "closed": 1.15},
        "moon_energy": 0.14,
        "city_way": [-0.88, -0.47],
    }
    (out / "meta.json").write_text(json.dumps(meta, indent=1))


def build_dry_upland(out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    frame = [-680.0, -680.0, 1360.0, 1360.0]
    n = 768
    xs = np.linspace(frame[0], frame[0] + frame[2], n, endpoint=False) + frame[2] / (2 * n)
    zs = np.linspace(frame[1], frame[1] + frame[3], n, endpoint=False) + frame[3] / (2 * n)
    gx, gz = np.meshgrid(xs, zs)

    lies = np.zeros((n, n), dtype=np.uint8)
    land_r = np.zeros((n, n), dtype=np.uint8)
    land_g = np.zeros((n, n), dtype=np.uint8)

    in_core = np.hypot(gx, gz) < 460.0
    lies[in_core] = 5
    land_r[in_core] = 4  # yard

    # Small hilltop village houses around a crossroads
    for bx, bz in ((-180, -120), (160, -140), (-150, 150), (170, 130), (0, -240), (240, 10)):
        blk = (np.abs(gx - bx) < 55.0) & (np.abs(gz - bz) < 42.0)
        lies[blk] = 10

    # Small dry-stone reservoir pond
    pond = np.hypot(gx + 260.0, gz + 250.0) < 70.0
    lies[pond] = 9

    # Crossroads tracks/roads extending out to map boundary
    road_ns = np.abs(gx) < 10.0
    road_ew = np.abs(gz) < 10.0
    lies[road_ns | road_ew] = 1
    lies[pond] = 9

    drifts = np.full((n, n), 200, dtype=np.uint8)

    sky_n = 96
    s_side = max(frame[2], frame[3])
    sxs = np.linspace(-s_side * 0.5, s_side * 0.5, sky_n, endpoint=False) + s_side / (2 * sky_n)
    szs = np.linspace(-s_side * 0.5, s_side * 0.5, sky_n, endpoint=False) + s_side / (2 * sky_n)
    sgx, sgz = np.meshgrid(sxs, szs)
    b_height = np.zeros((sky_n, sky_n), dtype=np.float32)
    sky_vis = np.ones((sky_n, sky_n), dtype=np.float32)
    for bx, bz in ((-180, -120), (160, -140), (-150, 150), (170, 130), (0, -240), (240, 10)):
        dist = np.hypot(np.maximum(np.abs(sgx - bx) - 55.0, 0.0), np.maximum(np.abs(sgz - bz) - 42.0, 0.0))
        b_height[(np.abs(sgx - bx) < 55.0) & (np.abs(sgz - bz) < 42.0)] = 10.0
        sky_vis = np.minimum(sky_vis, np.clip(0.55 + 0.45 * (dist / 35.0), 0.55, 1.0))

    save_webp_r8(out / "lies.bin", lies)
    save_webp_rg(out / "land.bin", land_r, land_g)
    save_webp_r8(out / "drifts.bin", drifts)
    save_still_sky(out / "sky.bin", sky_n, b_height, sky_vis)

    rows = {
        "grass": {"scan": "grass_rough", "metres": 2.4, "low": [0.34, 0.30, 0.16], "high": [0.54, 0.46, 0.26], "drift": {"tint": [1.35, 1.08, 0.92], "metres": 18.0}},
        "road": {"scan": "asphalt", "metres": 2.2, "low": [0.34, 0.32, 0.29], "high": [0.50, 0.47, 0.42], "street": True},
        "pavement": {"scan": "concrete", "metres": 2.4, "low": [0.52, 0.49, 0.43], "high": [0.70, 0.66, 0.59]},
        "path": {"scan": "soil", "metres": 3.5, "low": [0.46, 0.39, 0.28], "high": [0.64, 0.55, 0.41]},
        "yard": {"scan": "soil", "metres": 3.5, "low": [0.48, 0.43, 0.34], "high": [0.66, 0.60, 0.49]},
        "concrete": {"scan": "concrete", "metres": 2.5, "low": [0.48, 0.45, 0.40], "high": [0.66, 0.62, 0.56]},
    }
    row_of = ["grass", "road", "pavement", "path", "pavement", "yard", "grass", "grass", "yard", "grass", "concrete"]

    kinds = [
        {
            "name": "farmhouse",
            "share": 0.48,
            "width": [7.5, 11.0],
            "depth": [10.0, 14.0],
            "storeys": [1, 2],
            "storey_height": 3.1,
            "roof": ["hip", "gable"],
            "roof_rise": [2.0, 3.0],
            "hip_inset": 0.28,
            "wall_tones": ["#c8ba9e", "#baa98d", "#d4c8b0", "#b8aa96"],
            "roof_tones": ["#7e422c", "#6c3927", "#5c544e"],
            "side_mix": 0.0,
            "windows": "all",
            "window_grid": [2.6, 3.1],
            "lit_share": 0.42,
        },
        {
            "name": "barn",
            "share": 0.36,
            "width": [8.0, 13.5],
            "depth": [14.0, 22.0],
            "storeys": [1, 2],
            "storey_height": 3.6,
            "roof": ["gable", "shed"],
            "roof_rise": [2.2, 3.4],
            "wall_tones": ["#a89c88", "#968a78", "#b4a690"],
            "roof_tones": ["#544d48", "#6d3b2b", "#48484a"],
            "side_mix": 0.0,
            "windows": "none",
            "window_grid": [3.5, 3.5],
            "lit_share": 0.06,
        },
        {
            "name": "granary",
            "share": 0.16,
            "width": [5.0, 6.8],
            "depth": [5.5, 7.5],
            "storeys": [3, 4],
            "storey_height": 3.0,
            "roof": ["hip", "parapet"],
            "roof_rise": [1.4, 2.2],
            "hip_inset": 0.34,
            "wall_tones": ["#c2b59c", "#b0a38d"],
            "roof_tones": ["#753e2a", "#59544e"],
            "side_mix": 0.0,
            "windows": "front",
            "window_grid": [2.5, 3.2],
            "lit_share": 0.14,
        },
    ]

    meta = {
        "name": "dry_upland",
        "latitude": 43.5,
        "declination": 16.0,
        "ground_y": 60.0,
        "hill_amp": [22.0, 15.0],
        "hill_freq": [0.00075, 0.00060],
        "extent": 28000.0,
        "subdivisions": 64,
        "town_frame": frame,
        "still": {"size": sky_n, "frame": [0.0, 0.0, 1.0 / s_side, 60.0]},
        "exclude": [[-720.0, -720.0, 1440.0, 1440.0]],
        "loaded_rect": [-260.0, -260.0, 520.0, 520.0],
        "rows": rows,
        "row_of": row_of,
        "water_mode": "draw",
        "water_color": [0.036, 0.056, 0.068],
        "town_blend": 120.0,
        "fields": {
            "block": [520.0, 420.0],
            "warp": [950.0, 220.0],
            "parcel": [48.0, 72.0, 115.0, 80.0],
            "crops": [[0.27, 0.21, 0.088], [0.125, 0.155, 0.055], [0.21, 0.165, 0.082], [0.16, 0.115, 0.068]],
            "shares": [0.42, 0.70, 0.88],
            "border_color": [0.075, 0.082, 0.038],
            "track_color": [0.22, 0.18, 0.125],
            "widths": [0.8, 4.8, 0.0],
            "detail": True,
            "furrows": 0.65,
        },
        "villages": {
            "seed": 43,
            "count": 16,
            "density": 0.34,
            "inner_radius": 950.0,
            "outer_radius": 5600.0,
            "cluster_radius": [150.0, 280.0],
            "layout": "scattered",
            "min_spacing": 4.0,
            "avoid_water": True,
            "kinds": kinds,
            "centres": [
                {"at": [260.0, -1180.0], "radius": 140.0, "density": 0.42, "yaw": 0.55, "layout": "cluster"},
                {"at": [-580.0, -1680.0], "radius": 320.0, "density": 0.38, "yaw": 1.15, "layout": "scattered"},
                {"at": [920.0, -1950.0], "radius": 280.0, "density": 0.34, "yaw": 0.30, "layout": "scattered"},
            ],
        },
        "trees": {
            "seed": 57,
            "varied": True,
            "forms": ["conifer", "dome", "shrub"],
            "along_fields": 20,
            "spacing": 20.0,
            "inner_radius": 800.0,
            "outer_radius": 5000.0,
            "height": [6.5, 13.5],
            "radius": [3.2, 5.8],
            "tones": [[0.045, 0.072, 0.024], [0.062, 0.084, 0.030], [0.035, 0.056, 0.022], [0.078, 0.088, 0.034]],
            "lines": [
                [[-520.0, -880.0], [420.0, -960.0]],
                [[140.0, -1480.0], [820.0, -1580.0]],
            ],
        },
        "grade": grade_table([0.045, 0.032, 0.020], [0.050, 0.082, 0.21], [1.02, 1.0, 0.96]),
        "air_fog": {"begin": 120.0, "end": 2600.0, "curve": 0.65, "closed": 1.10},
        "moon_energy": 0.16,
        "city_way": [0.35, -0.94],
    }
    (out / "meta.json").write_text(json.dumps(meta, indent=1))


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit("Usage: python3 tests/far_country_data.py OUT_DIR")
    root = Path(sys.argv[1])
    build_delta_plain(root / "delta_plain")
    build_dry_upland(root / "dry_upland")
    print(f"FAR COUNTRY DATA OK ({root})")


if __name__ == "__main__":
    main()
