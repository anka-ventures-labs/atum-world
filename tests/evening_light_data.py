#!/usr/bin/env python3
"""Generate two unlike invented places (maps, Still sky/height maps, sward sheets, buildings,
street lamps, traffic and grading tables) for testing Atum World evening light, canyon shade,
halos, beams, spray, lawns/tufts and 60 m face lights without any game or place data.

    python3 tests/evening_light_data.py OUT_DIR

Uses only standard library, numpy and Pillow.
"""
import json
import sys
import zlib
from pathlib import Path

import numpy as np
from PIL import Image


GRADE_WARM_CITY = [
    {"sun": -90, "exposure": 1.05, "trust": 0.0, "tint": [0.95, 0.98, 1.05], "cloud": 0.45,
     "fill": [0, 0, 0], "night_fill": [0.056, 0.05, 0.047], "city": [0.044, 0.029, 0.024],
     "dusk": [0, 0, 0], "white": 12.0, "contrast": 1.35, "colour": 1.0, "curve": 0.28,
     "low": [0.0, 0.002, 0.006], "high": [1.0, 0.99, 0.97], "haze": 1.7, "veil": 0.5, "glare": 0},
    {"sun": -14, "exposure": 1.05, "trust": 0.0, "tint": [0.95, 0.98, 1.05], "cloud": 0.45,
     "fill": [0, 0, 0], "night_fill": [0.056, 0.05, 0.047], "city": [0.044, 0.029, 0.024],
     "dusk": [0.006, 0.013, 0.034], "white": 12.0, "contrast": 1.35, "colour": 1.0, "curve": 0.28,
     "low": [0.0, 0.002, 0.006], "high": [1.0, 0.99, 0.97], "haze": 1.7, "veil": 0.5, "glare": 0},
    {"sun": -8, "exposure": 1.1, "trust": 0.1, "tint": [0.96, 0.99, 1.04], "cloud": 0.5,
     "fill": [0.03, 0.03, 0.03], "night_fill": [0.034, 0.031, 0.032], "city": [0.026, 0.018, 0.015],
     "dusk": [0.016, 0.04, 0.105], "white": 13.0, "contrast": 1.35, "colour": 1.0, "curve": 0.28,
     "low": [0.0, 0.002, 0.008], "high": [1.0, 0.99, 0.97], "haze": 1.7, "veil": 0.55, "glare": 0},
    {"sun": -2, "exposure": 1.15, "trust": 0.5, "tint": [1.0, 1.0, 1.0], "cloud": 0.55,
     "fill": [0.035, 0.034, 0.032], "night_fill": [0, 0, 0], "city": [0, 0, 0],
     "dusk": [0, 0, 0], "white": 15.0, "contrast": 1.35, "colour": 1.02, "curve": 0.2,
     "low": [0.0, 0.002, 0.007], "high": [1.0, 0.99, 0.97], "haze": 1.9, "veil": 0.72, "glare": 0},
    {"sun": 8, "exposure": 1.42, "trust": 0.88, "tint": [0.935, 1.0, 1.085], "cloud": 0.5,
     "fill": [0.025, 0.0235, 0.021], "night_fill": [0, 0, 0], "city": [0, 0, 0],
     "dusk": [0, 0, 0], "white": 16.3, "contrast": 1.42, "colour": 1.04, "curve": 0.32,
     "low": [0.0, 0.002, 0.006], "high": [1.0, 0.995, 0.98], "haze": 2.2, "veil": 0.8, "glare": 0.12},
    {"sun": 45, "exposure": 0.64, "trust": 0.75, "tint": [0.98, 1.0, 1.03], "cloud": 0.6,
     "fill": [0.025, 0.024, 0.0225], "night_fill": [0, 0, 0], "city": [0, 0, 0],
     "dusk": [0, 0, 0], "white": 16.3, "contrast": 1.48, "colour": 1.05, "curve": 0.3,
     "low": [0.0, 0.002, 0.004], "high": [1.0, 1.0, 1.0], "haze": 1.6, "veil": 0.55, "glare": 0.03},
]

GRADE_NORTH_MARKET = [
    {"sun": -90, "exposure": 1.12, "trust": 0.0, "tint": [0.93, 0.98, 1.08], "cloud": 0.6,
     "fill": [0, 0, 0], "night_fill": [0.038, 0.044, 0.058], "city": [0.028, 0.026, 0.032],
     "dusk": [0, 0, 0], "white": 11.5, "contrast": 1.38, "colour": 0.96, "curve": 0.30,
     "low": [0.0, 0.003, 0.009], "high": [0.98, 0.99, 1.0], "haze": 1.4, "veil": 0.45, "glare": 0},
    {"sun": -10, "exposure": 1.15, "trust": 0.08, "tint": [0.94, 0.98, 1.07], "cloud": 0.6,
     "fill": [0.02, 0.024, 0.03], "night_fill": [0.024, 0.028, 0.038], "city": [0.018, 0.017, 0.021],
     "dusk": [0.012, 0.036, 0.115], "white": 12.5, "contrast": 1.38, "colour": 0.98, "curve": 0.28,
     "low": [0.0, 0.003, 0.010], "high": [0.98, 0.99, 1.0], "haze": 1.5, "veil": 0.52, "glare": 0},
    {"sun": 0, "exposure": 1.22, "trust": 0.55, "tint": [0.98, 1.0, 1.03], "cloud": 0.65,
     "fill": [0.028, 0.029, 0.031], "night_fill": [0, 0, 0], "city": [0, 0, 0],
     "dusk": [0, 0, 0], "white": 14.5, "contrast": 1.40, "colour": 1.0, "curve": 0.24,
     "low": [0.0, 0.002, 0.007], "high": [0.99, 0.995, 1.0], "haze": 1.6, "veil": 0.65, "glare": 0.06},
    {"sun": 35, "exposure": 0.72, "trust": 0.72, "tint": [0.96, 1.0, 1.05], "cloud": 0.7,
     "fill": [0.022, 0.023, 0.025], "night_fill": [0, 0, 0], "city": [0, 0, 0],
     "dusk": [0, 0, 0], "white": 16.0, "contrast": 1.45, "colour": 1.0, "curve": 0.28,
     "low": [0.0, 0.002, 0.005], "high": [1.0, 1.0, 1.0], "haze": 1.3, "veil": 0.48, "glare": 0.04},
]


def make_sward_sheet(path: Path, seed: int) -> None:
    """Create a 256x128 (2:1) synthetic blade+clover sward sheet (left = blades, right = clover)."""
    rng = np.random.default_rng(seed)
    s = 128
    yy, xx = np.mgrid[0:s, 0:s]
    # Fine crisscrossing blade strokes on left half
    blades = np.full((s, s), 92.0, dtype=np.float32)
    for _ in range(900):
        x0 = rng.integers(0, s)
        y0 = rng.integers(0, s)
        ang = rng.uniform(0.0, np.pi)
        length = rng.uniform(4.0, 13.0)
        val = rng.uniform(135.0, 245.0)
        for t in np.linspace(0.0, length, 10):
            px = int(round(x0 + np.cos(ang) * t)) % s
            py = int(round(y0 + np.sin(ang) * t)) % s
            blades[py, px] = max(blades[py, px], val * (0.65 + 0.35 * (t / length)))
    # Soft clover rosettes on right half
    clover = np.zeros((s, s), dtype=np.float32)
    for _ in range(180):
        cx = rng.uniform(0, s)
        cy = rng.uniform(0, s)
        rad = rng.uniform(2.5, 5.2)
        for lobe in range(3):
            la = lobe * 2.094 + rng.uniform(-0.2, 0.2)
            lx = (cx + np.cos(la) * rad * 0.65) % s
            ly = (cy + np.sin(la) * rad * 0.65) % s
            dx = np.minimum(np.abs(xx - lx), s - np.abs(xx - lx))
            dy = np.minimum(np.abs(yy - ly), s - np.abs(yy - ly))
            d2 = dx * dx + dy * dy
            clover = np.maximum(clover, np.clip(1.0 - d2 / (rad * rad * 0.55), 0.0, 1.0) * 230.0)
    sheet = np.zeros((s, s * 2), dtype=np.uint8)
    sheet[:, :s] = np.clip(blades, 0, 255).astype(np.uint8)
    sheet[:, s:] = np.clip(clover, 0, 255).astype(np.uint8)
    Image.fromarray(sheet, "L").save(path, format="WEBP", lossless=True)


def write_still_sky(folder: Path, town_rect: tuple[float, float, float, float], buildings: list[dict]) -> dict:
    """Write DEFLATE-compressed RGBA16F Still sky-visibility & building-height map (128x128)."""
    x0, z0, w, h = town_rect
    n = 128
    xs = x0 + (np.arange(n) + 0.5) / n * w
    zs = z0 + (np.arange(n) + 0.5) / n * h
    X, Z = np.meshgrid(xs, zs)

    heights = np.zeros((n, n), dtype=np.float32)
    for b in buildings:
        bx0, bz0, bx1, bz1 = b["box"]
        inside = (X >= bx0) & (X <= bx1) & (Z >= bz0) & (Z <= bz1)
        heights = np.where(inside, np.maximum(heights, float(b["top"])), heights)

    # Approximate street sky visibility: lower between tall nearby walls (matching Still's 0.4 wall bounce).
    sky = np.ones((n, n), dtype=np.float32)
    for b in buildings:
        bx0, bz0, bx1, bz1 = b["box"]
        dx = np.maximum(np.maximum(bx0 - X, 0.0), X - bx1)
        dz = np.maximum(np.maximum(bz0 - Z, 0.0), Z - bz1)
        dist = np.sqrt(dx * dx + dz * dz) + 0.5
        block = np.clip(float(b["top"]) / (dist * 2.2 + float(b["top"])), 0.0, 0.45)
        sky = np.maximum(0.4, sky - block * 0.55)
    sky = np.where(heights > 0.5, 0.5, sky)

    rgba = np.zeros((n, n, 4), dtype=np.float16)
    rgba[:, :, 0] = sky.astype(np.float16)      # R: sky visibility (0.4..1.0)
    rgba[:, :, 1] = np.ones((n, n), dtype=np.float16)  # G: direct sun share
    rgba[:, :, 2] = heights.astype(np.float16)  # B: building height above ground (m)
    rgba[:, :, 3] = np.zeros((n, n), dtype=np.float16)  # A: ground elevation (0 m)
    raw = rgba.tobytes()
    (folder / "sky.bin").write_bytes(zlib.compress(raw, level=6))
    return {"size": n, "frame": [x0 + w * 0.5, z0 + h * 0.5, 1.0 / w, 0.0]}


def write_maps(
    folder: Path,
    town_rect: tuple[float, float, float, float],
    road_z: tuple[float, float],
    lawn_z: tuple[float, float],
    buildings: list[dict],
) -> None:
    x0, z0, w, h = town_rect
    W, H = int(w), int(h)
    xs = x0 + np.arange(W) + 0.5
    zs = z0 + np.arange(H) + 0.5
    X, Z = np.meshgrid(xs, zs)

    in_road = (Z >= road_z[0]) & (Z <= road_z[1])
    in_lawn = (Z >= lawn_z[0]) & (Z <= lawn_z[1]) & (X >= -48.0) & (X <= 48.0)

    # land.bin: 0=road, 1=pavement, 2=grass, 255=split
    land = np.zeros((H, W, 3), dtype=np.uint8)
    land[:, :, 0] = 1
    land[in_road, 0] = 0
    land[in_lawn, 0] = 255
    land[:, :, 1] = 0  # east-west bearing

    # near.bin: R=lane centre / 2.55, G=road edge / 6.4, B=wall / 8.0
    near = np.full((H, W, 3), 255, dtype=np.uint8)
    lane_mid = 0.5 * (road_z[0] + road_z[1])
    lane_dist = np.abs(Z - lane_mid)
    road_edge = np.minimum(np.abs(Z - road_z[0]), np.abs(Z - road_z[1]))
    road_edge = np.where(in_road, 0.0, road_edge)
    wall_dist = np.minimum(np.abs(Z - road_z[0] + 3.0), np.abs(Z - lawn_z[1] - 2.0))
    near[:, :, 0] = np.clip(lane_dist / 2.55 * 255.0, 0, 255).astype(np.uint8)
    near[:, :, 1] = np.clip(road_edge / 6.4 * 255.0, 0, 255).astype(np.uint8)
    near[:, :, 2] = np.clip(wall_dist / 8.0 * 255.0, 0, 255).astype(np.uint8)

    # lies.bin: 1=road, 2=pavement, 6=grass, 10=house
    lies = np.full((H, W), 2, dtype=np.uint8)
    lies[in_road] = 1
    lies[in_lawn] = 6
    for b in buildings:
        bx0, bz0, bx1, bz1 = b["box"]
        lies[(X >= bx0) & (X <= bx1) & (Z >= bz0) & (Z <= bz1)] = 10

    # lawns.bin: R = 128 at lawn edge, >128 inside (0.4/m slope -> 102 px/m), A = 255 where paved
    dist_z_in = np.minimum(Z - lawn_z[0], lawn_z[1] - Z)
    dist_x_in = np.minimum(X - (-48.0), 48.0 - X)
    signed_lawn = np.minimum(dist_z_in, dist_x_in)
    lawns_r = np.clip(128.0 + signed_lawn * 102.0, 0, 255).astype(np.uint8)
    lawns_a = np.where(signed_lawn < 0.0, 255, 0).astype(np.uint8)
    lawns_rgba = np.zeros((H, W, 4), dtype=np.uint8)
    lawns_rgba[:, :, 0] = lawns_r
    lawns_rgba[:, :, 3] = lawns_a

    # lawn_blades.bin: R = metres inside lawn / 2.55, G = raised kerb flag (255), B = weeds (0)
    blades = np.zeros((H, W, 3), dtype=np.uint8)
    blades[:, :, 0] = np.clip(np.maximum(signed_lawn, 0.0) / 2.55 * 255.0, 0, 255).astype(np.uint8)
    blades[:, :, 1] = np.where(signed_lawn > 0.0, 255, 0).astype(np.uint8)

    Image.fromarray(land, "RGB").save(folder / "land.bin", format="WEBP", lossless=True)
    Image.fromarray(near, "RGB").save(folder / "near.bin", format="WEBP", lossless=True)
    Image.fromarray(lies, "L").save(folder / "lies.bin", format="WEBP", lossless=True)
    Image.fromarray(lawns_rgba, "RGBA").save(folder / "lawns.bin", format="WEBP", lossless=True)
    Image.fromarray(blades, "RGB").save(folder / "lawn_blades.bin", format="WEBP", lossless=True)


def write_buildings_json(folder: Path, buildings: list[dict]) -> None:
    rows = []
    for k, b in enumerate(buildings):
        x0, z0, x1, z1 = b["box"]
        edges = [[x1, z1, x0, z1], [x0, z0, x1, z0], [x0, z1, x0, z0], [x1, z0, x1, z1]]
        rows.append({
            "id": f"way/{k}",
            "use": "yes",
            "foot": 0.0,
            "top": float(b["top"]),
            "height": float(b["top"]),
            "middle": [0.5 * (x0 + x1), 0.5 * (z0 + z1)],
            "fronts": edges,
        })
    (folder / "buildings.json").write_text(json.dumps(rows, indent=2))


def build_place(out: Path, cfg: dict, seed: int) -> None:
    out.mkdir(parents=True, exist_ok=True)
    town_rect = tuple(cfg["town_rect"])
    sky_meta = write_still_sky(out, town_rect, cfg["buildings"])
    write_maps(out, town_rect, tuple(cfg["road_z"]), tuple(cfg["lawn_z"]), cfg["buildings"])
    write_buildings_json(out, cfg["buildings"])
    make_sward_sheet(out / "sward.bin", seed)
    meta = dict(cfg)
    meta["still"] = sky_meta
    (out / "meta.json").write_text(json.dumps(meta, indent=2))


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit("Usage: evening_light_data.py OUT_DIR")
    root = Path(sys.argv[1])

    # Place A: warm humid coastal boulevard + shaded alley + park lawn + busy traffic + crowd.
    place_a = {
        "name": "warm_avenue",
        "latitude": 22.0,
        "declination": -18.0,
        "town_rect": [-64.0, -64.0, 128.0, 128.0],
        "road_z": [-5.0, 5.0],
        "lawn_z": [8.0, 26.0],
        "lamp_tone": "#ffd9a8",
        "wall_tone": [0.76, 0.72, 0.65],
        "accent_tone": [0.58, 0.50, 0.42],
        "grass_low": [0.16, 0.24, 0.08],
        "grass_high": [0.34, 0.42, 0.16],
        "grade": GRADE_WARM_CITY,
        "air_fog": {"begin": 55.0, "end": 1400.0, "curve": 0.6, "closed": 1.15},
        "moon_energy": 0.13,
        "city_way": [-0.85, -0.52],
        "buildings": [
            # North canyon row
            {"box": [-44.0, -24.0, -22.0, -8.0], "top": 22.0},
            {"box": [-18.0, -24.0, 4.0, -8.0], "top": 26.0},
            {"box": [8.0, -24.0, 32.0, -8.0], "top": 20.0},
            # South buildings behind the lawn park
            {"box": [-42.0, 28.0, -14.0, 44.0], "top": 18.0},
            {"box": [-8.0, 28.0, 20.0, 44.0], "top": 24.0},
            {"box": [24.0, 28.0, 46.0, 44.0], "top": 16.0},
        ],
        "lamps": [
            [-36.0, 7.0, -5.6], [-20.0, 7.0, -5.6], [-4.0, 7.0, -5.6], [12.0, 7.0, -5.6], [28.0, 7.0, -5.6],
            [-28.0, 7.0, 5.6], [-12.0, 7.0, 5.6], [4.0, 7.0, 5.6], [20.0, 7.0, 5.6], [36.0, 7.0, 5.6],
        ],
        "vehicles": [
            {"id": 1, "at": [-6.0, 0.0, -2.2], "yaw": -1.5708, "v": 11.5, "brake": False, "kind": {"length": 4.5, "width": 1.85, "as": "car"}},
            {"id": 2, "at": [14.0, 0.0, 2.2], "yaw": 1.5708, "v": 9.2, "brake": True, "kind": {"length": 4.3, "width": 1.8, "as": "car"}},
            {"id": 3, "at": [2.0, 0.0, 2.6], "yaw": 1.5708, "v": 8.0, "brake": False, "kind": {"length": 1.9, "width": 0.72, "as": "motorcycle"}},
            {"id": 4, "at": [-24.0, 0.0, -2.0], "yaw": -1.5708, "v": 12.0, "brake": False, "kind": {"length": 4.6, "width": 1.9, "as": "car"}},
        ],
        "people": [
            {"at": [-4.5, 0.0, 6.4], "yaw": 0.3},
            {"at": [5.5, 0.0, 6.8], "yaw": -0.4},
            {"at": [18.0, 0.0, 6.2], "yaw": -1.2},
            {"at": [34.0, 0.0, 6.5], "yaw": -1.6},
        ],
    }

    # Place B: cool northern stone & brick narrow canyon, white-cool lamps, steeper walls, darker verge.
    place_b = {
        "name": "north_canyon",
        "latitude": 55.8,
        "declination": -12.0,
        "town_rect": [-64.0, -64.0, 128.0, 128.0],
        "road_z": [-4.0, 4.0],
        "lawn_z": [6.5, 19.0],
        "lamp_tone": "#e6eef9",
        "wall_tone": [0.46, 0.28, 0.24],
        "accent_tone": [0.34, 0.36, 0.39],
        "grass_low": [0.12, 0.20, 0.09],
        "grass_high": [0.24, 0.33, 0.15],
        "grade": GRADE_NORTH_MARKET,
        "air_fog": {"begin": 45.0, "end": 1100.0, "curve": 0.65, "closed": 1.2},
        "moon_energy": 0.16,
        "city_way": [0.71, -0.71],
        "buildings": [
            # Tighter canyon along the north side
            {"box": [-42.0, -20.0, -18.0, -6.5], "top": 18.0},
            {"box": [-15.0, -20.0, 9.0, -6.5], "top": 22.0},
            {"box": [12.0, -20.0, 38.0, -6.5], "top": 19.0},
            # South block closer to verge
            {"box": [-38.0, 21.0, -10.0, 36.0], "top": 15.0},
            {"box": [-6.0, 21.0, 24.0, 36.0], "top": 17.0},
        ],
        "lamps": [
            [-30.0, 6.2, -4.6], [-10.0, 6.2, -4.6], [10.0, 6.2, -4.6], [30.0, 6.2, -4.6],
            [-20.0, 6.2, 4.6], [0.0, 6.2, 4.6], [20.0, 6.2, 4.6],
        ],
        "vehicles": [
            {"id": 11, "at": [-10.0, 0.0, -1.8], "yaw": -1.5708, "v": 10.0, "brake": True, "kind": {"length": 4.4, "width": 1.8, "as": "car"}},
            {"id": 12, "at": [12.0, 0.0, 1.8], "yaw": 1.5708, "v": 11.0, "brake": False, "kind": {"length": 4.5, "width": 1.85, "as": "car"}},
        ],
        "people": [
            {"at": [-2.0, 0.0, 5.2], "yaw": 0.2},
            {"at": [11.0, 0.0, 5.4], "yaw": -0.8},
            {"at": [28.0, 0.0, 5.3], "yaw": -1.5},
        ],
    }

    build_place(root / "place_a", place_a, 17)
    build_place(root / "place_b", place_b, 43)
    print(f"EVENING LIGHT DATA OK: {root}")


if __name__ == "__main__":
    main()
