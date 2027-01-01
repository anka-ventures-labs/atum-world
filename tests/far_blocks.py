#!/usr/bin/env python3
"""Tests tools/houses/far_blocks.py across two unlike contexts (a dense low town
below y=0 and a street of towers above y=+40), verifying outline/height/colour
fidelity, exact cut-in window openings with zero coplanar overlap, outward Godot
winding, GLB round-trip, embreex/numpy parity, and deterministic pack I/O.

    python3 tests/far_blocks.py [OUT_DIR]
"""

from __future__ import annotations

import json
import struct
import sys
import tempfile
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from tools.houses import far_blocks as fb


def _write_test_glb(path: Path, real: fb.RealMesh, solids: list[tuple[np.ndarray, np.ndarray]]) -> None:
    """Writes a minimal glTF 2.0 binary (.glb) matching Veil's mesh + solid node layout."""
    real = real.normalized()
    blob = bytearray()
    views, accs, meshes, nodes = [], [], [], []
    materials = [
        {"name": "surface", "doubleSided": False},
        {"name": "window", "doubleSided": False},
        {"name": "solid", "doubleSided": False},
    ]

    def put(arr: np.ndarray, kind: str, comp: int, target: int, norm: bool = False, span: bool = False) -> int:
        arr = np.ascontiguousarray(arr)
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": arr.nbytes, "target": target})
        blob.extend(arr.tobytes())
        d = {"bufferView": len(views) - 1, "componentType": comp, "count": len(arr) if kind != "SCALAR" else arr.size, "type": kind}
        if norm:
            d["normalized"] = True
        if span:
            d["min"] = [float(x) for x in arr.min(0)]
            d["max"] = [float(x) for x in arr.max(0)]
        accs.append(d)
        return len(accs) - 1

    prims = []
    for mat_idx, mask in ((0, ~real.window_mask), (1, real.window_mask)):
        if not mask.any():
            continue
        tris = real.triangles[mask]
        used = np.unique(tris)
        back = np.zeros(len(real.points), np.int32)
        back[used] = np.arange(len(used), dtype=np.int32)
        p = real.points[used].astype("<f4")
        c = np.concatenate([real.colors[used], np.ones((len(used), 1), np.float32)], axis=1)
        uv2 = np.stack([real.slices[used], real.finishes[used]], axis=1).astype("<f4")
        prims.append(
            {
                "attributes": {
                    "POSITION": put(p, "VEC3", 5126, 34962, span=True),
                    "TEXCOORD_1": put(uv2, "VEC2", 5126, 34962),
                    "COLOR_0": put((np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8), "VEC4", 5121, 34962, norm=True),
                },
                "indices": put(back[tris].reshape(-1).astype("<u4"), "SCALAR", 5125, 34963),
                "material": mat_idx,
                "mode": 4,
            }
        )
    meshes.append({"name": "mesh", "primitives": prims})
    nodes.append({"name": "mesh", "mesh": 0})

    sp_list, st_list, base = [], [], 0
    for sp, st in solids:
        sp_list.append(sp.astype("<f4"))
        st_list.append(st.astype("<u4") + base)
        base += len(sp)
    sp_all = np.concatenate(sp_list, axis=0)
    st_all = np.concatenate(st_list, axis=0)
    meshes.append(
        {
            "name": "solid",
            "primitives": [
                {
                    "attributes": {"POSITION": put(sp_all, "VEC3", 5126, 34962, span=True)},
                    "indices": put(st_all.reshape(-1), "SCALAR", 5125, 34963),
                    "material": 2,
                    "mode": 4,
                }
            ],
        }
    )
    nodes.append({"name": "solid", "mesh": 1})

    while len(blob) % 4:
        blob.append(0)
    doc = {
        "asset": {"version": "2.0", "generator": "far_blocks test"},
        "scene": 0,
        "scenes": [{"nodes": [0, 1]}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": materials,
        "accessors": accs,
        "bufferViews": views,
        "buffers": [{"byteLength": len(blob)}],
    }
    j = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    j += b" " * (-len(j) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(blob)))
        f.write(struct.pack("<II", len(j), 0x4E4F534A) + j)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + blob)


def _check_winding_and_area(arr: np.ndarray, label: str) -> None:
    assert len(arr) > 0 and len(arr) % 3 == 0, f"{label}: invalid vertex count {len(arr)}"
    tris = arr.reshape(-1, 3, fb.FLOATS)
    p = tris[:, :, :3].astype(np.float64)
    n = tris[:, :, 3:6].astype(np.float64)
    # Godot clockwise front face: (v2 - v0) x (v1 - v0) points along outward normal +N.
    g = np.cross(p[:, 2] - p[:, 0], p[:, 1] - p[:, 0])
    area = 0.5 * np.linalg.norm(g, axis=1)
    assert np.all(area > 1e-5), f"{label}: degenerate triangle area {area.min()}"
    gn = g / (2.0 * area[:, None])
    dots = np.einsum("ij,ij->i", gn, n[:, 0])
    assert float(dots.min()) > 0.99, f"{label}: inward or mismatched winding dot={dots.min():.4f}"
    # Sky occlusion must lie in [0.25, 0.98].
    sky = arr[:, 13]
    assert float(sky.min()) >= 0.249 and float(sky.max()) <= 0.981, f"{label}: sky out of range [{sky.min()}, {sky.max()}]"


def _facade_area_check(arr: np.ndarray, side_n: np.ndarray, expected_total: float, expected_win: float, label: str) -> None:
    tris = arr.reshape(-1, 3, fb.FLOATS)
    p = tris[:, :, :3].astype(np.float64)
    n = tris[:, 0, 3:6].astype(np.float64)
    sl = tris[:, 0, 8]
    match = (n @ side_n) > 0.98
    assert match.any(), f"{label}: no faces found for normal {side_n}"
    g = np.cross(p[match, 2] - p[match, 0], p[match, 1] - p[match, 0])
    areas = 0.5 * np.linalg.norm(g, axis=1)
    win_mask = sl[match] < -0.5
    win_area = float(areas[win_mask].sum())
    wall_area = float(areas[~win_mask].sum())
    total_area = win_area + wall_area
    assert abs(total_area - expected_total) < 0.05, f"{label}: wall+win area {total_area:.3f} != {expected_total:.3f} (overlap or hole!)"
    assert abs(win_area - expected_win) < 0.05, f"{label}: window area {win_area:.3f} != {expected_win:.3f}"


def make_specs() -> dict[str, dict]:
    """Two unlike contexts: dense low gable/hip town (including negative base_y) and tall towers (elevated base_y)."""
    return {
        # Context 1: dense low town house with pitched gable roof, sitting at base_y = -18.5 (tests no hardcoded y=-0.1).
        "low_gable": {
            "width": 8.0,
            "depth": 6.4,
            "wall_height": 4.2,
            "base_y": -18.5,
            "roof": {"kind": "gable", "rise": 2.4, "overhang": 0.4, "axis": 0},
            "wall_color": [0.72, 0.64, 0.50],
            "roof_color": [0.28, 0.12, 0.09],
            "trim_color": [0.80, 0.78, 0.72],
            "window_color": [0.06, 0.09, 0.14],
            "wall_slice": 1.0,
            "roof_slice": 3.0,
            "window_grid": {"cols": 3, "rows": 1, "w": 1.2, "h": 1.5, "sill": 1.1, "sides": [0, 2]},
        },
        # Context 1b: low hipped shop at y = 0.0 (for standard ground level & runtime scene).
        "low_shop": {
            "width": 7.2,
            "depth": 6.0,
            "wall_height": 4.0,
            "base_y": 0.0,
            "roof": {"kind": "hip", "rise": 2.1, "overhang": 0.35},
            "wall_color": [0.66, 0.56, 0.44],
            "roof_color": [0.20, 0.21, 0.23],
            "trim_color": [0.75, 0.73, 0.70],
            "window_color": [0.08, 0.11, 0.15],
            "wall_slice": 0.0,
            "roof_slice": 2.0,
            "window_grid": {"cols": 2, "rows": 1, "w": 1.6, "h": 1.8, "sill": 0.8, "sides": [0, 1, 2, 3]},
        },
        # Context 2: tall urban tower on an elevated terrace (base_y = +42.0), flat parapet roof, 4x6 windows on 4 sides.
        "high_tower": {
            "width": 16.0,
            "depth": 14.0,
            "wall_height": 24.0,
            "base_y": 42.0,
            "roof": {"kind": "flat", "rise": 0.0, "parapet": 0.6},
            "wall_color": [0.54, 0.56, 0.58],
            "roof_color": [0.24, 0.24, 0.25],
            "trim_color": [0.62, 0.62, 0.60],
            "window_color": [0.05, 0.11, 0.18],
            "wall_slice": 4.0,
            "roof_slice": 5.0,
            "window_grid": {"cols": 4, "rows": 6, "w": 1.8, "h": 1.9, "sill": 0.9, "storey": 3.8, "sides": [0, 1, 2, 3]},
        },
        # Context 2b: tower at base_y = 0 for mixed-height town test (landmark > 13.5 m).
        "tower_zero": {
            "width": 14.0,
            "depth": 12.0,
            "wall_height": 22.0,
            "base_y": 0.0,
            "roof": {"kind": "flat", "rise": 0.0, "parapet": 0.5},
            "wall_color": [0.48, 0.52, 0.58],
            "roof_color": [0.22, 0.23, 0.24],
            "trim_color": [0.56, 0.58, 0.60],
            "window_color": [0.05, 0.10, 0.16],
            "wall_slice": 4.0,
            "roof_slice": 5.0,
            "window_grid": {"cols": 3, "rows": 5, "w": 2.0, "h": 2.0, "sill": 1.0, "storey": 4.0, "sides": [0, 1, 2, 3]},
        },
        # Context 1c: gable house at y = 0 for visual near/far comparison and stretched-normal check.
        "cottage": {
            "width": 8.0,
            "depth": 6.4,
            "wall_height": 4.4,
            "base_y": 0.0,
            "roof": {"kind": "gable", "rise": 2.4, "overhang": 0.4, "axis": 0},
            "wall_color": [0.76, 0.68, 0.54],
            "roof_color": [0.34, 0.13, 0.08],
            "trim_color": [0.84, 0.82, 0.78],
            "window_color": [0.05, 0.08, 0.13],
            "wall_slice": 1.0,
            "roof_slice": 3.0,
            "window_grid": {"cols": 3, "rows": 1, "w": 1.2, "h": 1.6, "sill": 1.0, "sides": [0, 2]},
        },
    }


def run(out_dir: Path | None = None) -> None:
    specs = make_specs()
    forms = {}
    checks = 0

    for name, spec in specs.items():
        real, solids = fb.build_kit_house(spec)
        arr, meta = fb.bake_form(name, real, solids, backend="auto")
        forms[name] = (arr, meta)
        _check_winding_and_area(arr, name)
        checks += 1

        # 1. Height and outline match near solid bounds to 1 cm.
        s_pts = np.concatenate([p for p, _ in solids], axis=0)
        s_lo, s_hi = s_pts.min(axis=0), s_pts.max(axis=0)
        f_lo, f_hi = np.array(meta["min"]), np.array(meta["max"])
        assert np.allclose(f_lo, s_lo, atol=0.02), f"{name}: min mismatch far={f_lo} vs solid={s_lo}"
        assert np.allclose(f_hi, s_hi, atol=0.02), f"{name}: max mismatch far={f_hi} vs solid={s_hi}"
        checks += 2

        # 2. Facade & roof colours match near house definition within 0.02 linear RGB.
        tris = arr.reshape(-1, 3, fb.FLOATS)
        nrm = tris[:, 0, 3:6]
        sl = tris[:, 0, 8]
        col = tris[:, 0, 10:13]
        wall_mask = (np.abs(nrm[:, 1]) < 0.2) & (sl >= -0.5)
        roof_mask = (nrm[:, 1] > 0.35) & (sl >= -0.5)
        assert wall_mask.any() and roof_mask.any(), f"{name}: missing wall or roof faces"
        wall_mean = col[wall_mask].mean(axis=0)
        roof_mean = col[roof_mask].mean(axis=0)
        assert np.allclose(wall_mean, spec["wall_color"], atol=0.03), f"{name}: wall colour {wall_mean} != {spec['wall_color']}"
        assert np.allclose(roof_mean, spec["roof_color"], atol=0.03), f"{name}: roof colour {roof_mean} != {spec['roof_color']}"
        checks += 2

        # 3. Exact window area & zero coplanar overlap on front (+Z) facade.
        g = spec["window_grid"]
        expected_win = g["cols"] * g["rows"] * g["w"] * g["h"]
        expected_total = spec["width"] * spec["wall_height"]
        if spec["roof"]["kind"] == "flat":
            expected_total = spec["width"] * (spec["wall_height"] + spec["roof"].get("parapet", 0.0))
        _facade_area_check(arr, np.array([0.0, 0.0, 1.0]), expected_total, expected_win, name)
        # Also verify middle windows exist (not only ends!).
        win_tris = tris[(nrm[:, 2] > 0.98) & (sl < -0.5)]
        win_centers_x = win_tris[:, :, 0].mean(axis=1)
        mid_x = 0.0
        if g["cols"] % 2 == 1:
            assert np.any(np.abs(win_centers_x - mid_x) < 0.4), f"{name}: middle column window missing"
        else:
            assert np.any((win_centers_x > -spec["width"] * 0.25) & (win_centers_x < 0.0)), f"{name}: inner-left window missing"
            assert np.any((win_centers_x > 0.0) & (win_centers_x < spec["width"] * 0.25)), f"{name}: inner-right window missing"
        checks += 2

        # 4. Far triangle count is genuinely cheap (much smaller than near detailed mesh).
        assert meta["triangles"] < len(real.triangles), f"{name}: far ({meta['triangles']}) not cheaper than near ({len(real.triangles)})"
        checks += 1

    # 5. Pure-NumPy backend matches Embree backend (if Embree is installed).
    real_c, solids_c = fb.build_kit_house(specs["low_gable"])
    arr_np, meta_np = fb.bake_form("low_gable", real_c, solids_c, backend="numpy")
    _check_winding_and_area(arr_np, "low_gable_numpy")
    arr_auto = forms["low_gable"][0]
    assert abs(len(arr_np) - len(arr_auto)) == 0, f"numpy ({len(arr_np)}) vs auto ({len(arr_auto)}) vertex count mismatch"
    assert np.allclose(arr_np[:, :3], arr_auto[:, :3], atol=1e-4), "numpy vs auto geometry mismatch"
    assert np.allclose(arr_np[:, 10:13], arr_auto[:, 10:13], atol=0.01), "numpy vs auto colour mismatch"
    checks += 3

    # 6. GLB round-trip test.
    work = Path(out_dir) if out_dir else Path(tempfile.mkdtemp(prefix="far_blocks_test_"))
    work.mkdir(parents=True, exist_ok=True)
    glb_path = work / "cottage.glb"
    real_cot, solids_cot = fb.build_kit_house(specs["cottage"])
    _write_test_glb(glb_path, real_cot, solids_cot)
    real_r, solids_r = fb.read_glb(glb_path)
    arr_glb, meta_glb = fb.bake_form("cottage", real_r, solids_r, backend="auto")
    _check_winding_and_area(arr_glb, "cottage_glb")
    assert meta_glb["window_triangles"] == forms["cottage"][1]["window_triangles"], "GLB window count mismatch"
    assert np.allclose(meta_glb["max"], forms["cottage"][1]["max"], atol=0.02), "GLB height/outline mismatch"
    checks += 3

    # 7. Multi-solid L-shaped courtyard house: interior seam culled, courtyard sky darker than roof,
    # and closely spaced multi-pane windows (0.08 m mullion gap) merge into one clean opening.
    wing_a = fb._box_hull(0.0, 10.0, 0.0, 4.0, 0.0, 4.0)
    wing_b = fb._box_hull(0.0, 4.0, 0.0, 4.0, 4.0, 10.0)
    # Detailed mesh = both wings plus a 2-pane divided window on wing_a's +Z face (x=5..6 and 6.08..7, y=1..2.6).
    real_a, _ = fb.build_kit_house({
        "width": 10.0, "depth": 4.0, "wall_height": 4.0, "roof": {"kind": "flat", "rise": 0.0, "parapet": 0.0},
        "wall_color": [0.7, 0.65, 0.58], "roof_color": [0.3, 0.28, 0.26], "window_color": [0.06, 0.09, 0.12],
        "windows": [
            {"side": 0, "u": [0.0, 1.0], "v": [1.0, 2.6]},
            {"side": 0, "u": [1.08, 2.08], "v": [1.0, 2.6]},
        ],
    })
    real_a.points = real_a.points + np.array([5.0, 0.0, 2.0], np.float32)
    real_b, _ = fb.build_kit_house({
        "width": 4.0, "depth": 6.0, "wall_height": 4.0, "roof": {"kind": "flat", "rise": 0.0, "parapet": 0.0},
        "wall_color": [0.7, 0.65, 0.58], "roof_color": [0.3, 0.28, 0.26], "window_color": [0.06, 0.09, 0.12],
        "windows": [],
    })
    real_b.points = real_b.points + np.array([2.0, 0.0, 7.0], np.float32)
    merged_real = fb.RealMesh(
        points=np.concatenate([real_a.points, real_b.points], axis=0),
        triangles=np.concatenate([real_a.triangles, real_b.triangles + len(real_a.points)], axis=0),
        colors=np.concatenate([real_a.colors, real_b.colors], axis=0),
        slices=np.concatenate([real_a.slices, real_b.slices], axis=0),
        finishes=np.concatenate([real_a.finishes, real_b.finishes], axis=0),
        window_mask=np.concatenate([real_a.window_mask, real_b.window_mask], axis=0),
    )
    arr_l, meta_l = fb.bake_form("l_courtyard", merged_real, [wing_a, wing_b], backend="auto")
    _check_winding_and_area(arr_l, "l_courtyard")
    l_tris = arr_l.reshape(-1, 3, fb.FLOATS)
    l_nrm = l_tris[:, 0, 3:6]
    l_sky = l_tris[:, 0, 13]
    l_sl = l_tris[:, 0, 8]
    # Roof sky visibility must exceed shaded courtyard wall sky visibility.
    roof_sky = float(l_sky[l_nrm[:, 1] > 0.9].mean())
    wall_sky = float(l_sky[np.abs(l_nrm[:, 1]) < 0.1].mean())
    assert roof_sky > wall_sky + 0.1, f"l_courtyard: roof sky {roof_sky:.3f} not > wall sky {wall_sky:.3f}"
    # The two panes 0.08 m apart (< window_gap=0.14 m) merge into ONE rectangle -> 2 window triangles (or 4 if split across quad diagonal) with total area ~2.08*1.6 = 3.328 m^2.
    w_mask = l_sl < -0.5
    assert w_mask.any(), "l_courtyard: merged window missing"
    w_pts = l_tris[w_mask, :, :3].astype(np.float64)
    w_area = float((0.5 * np.linalg.norm(np.cross(w_pts[:, 2] - w_pts[:, 0], w_pts[:, 1] - w_pts[:, 0]), axis=1)).sum())
    assert abs(w_area - 2.08 * 1.6) < 0.08, f"l_courtyard: merged window area {w_area:.3f} != {2.08 * 1.6:.3f}"
    checks += 3

    # 8. Pack write/read round-trip and byte determinism.
    bin_a, json_a = work / "plain.bin", work / "plain.json"
    bin_b, json_b = work / "plain_b.bin", work / "plain_b.json"
    doc_a = fb.write_pack(bin_a, json_a, forms)
    fb.write_pack(bin_b, json_b, forms)
    assert bin_a.read_bytes() == bin_b.read_bytes(), "plain.bin is not deterministic"
    assert json_a.read_bytes() == json_b.read_bytes(), "plain.json is not deterministic"
    meta_r, forms_r = fb.read_pack(bin_a, json_a)
    assert meta_r["version"] == 1 and meta_r["floats"] == fb.FLOATS
    for name in forms:
        assert np.array_equal(forms_r[name], forms[name][0]), f"pack round-trip mismatch for {name}"
    checks += 3

    # 8. Shared code hygiene: zero place/game/story names in shared module or tool.
    forbidden = ("veil", "yunjing", "pingyao", "pacific", "malibu", "big_sur", "bixby", "california", "novino", "hanoi", "ocean_park")
    for rel in ("tools/houses/far_blocks.py", "addons/anka_world/architecture/blocks.gd", "addons/anka_world/architecture/blocks.gdshader"):
        txt = (ROOT / rel).read_text().lower()
        for word in forbidden:
            assert word not in txt, f"{rel} mentions game/place name '{word}'"
    checks += 1

    print(
        f"PASS far_blocks ({checks} checks, {doc_a['stats']['forms']} forms, "
        f"{doc_a['stats']['triangles']} tris, {doc_a['stats']['window_triangles']} window tris, "
        f"{bin_a.stat().st_size} bytes, embreex={fb._embree_scene is not None})"
    )


def dump_near_meshes(out_dir: Path, specs: dict[str, dict]) -> None:
    """Writes raw near-house triangle arrays (pos3, norm3, col3, win1 = 10 floats/vert) for visual side-by-side tests."""
    chunks, rows, at = [], {}, 0
    for name in sorted(specs):
        real, _ = fb.build_kit_house(specs[name])
        real = real.normalized()
        pts = real.points[real.triangles]  # (T, 3, 3)
        g = np.cross(pts[:, 1] - pts[:, 0], pts[:, 2] - pts[:, 0])
        n = g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        cols = real.colors[real.triangles]  # (T, 3, 3)
        win = np.where(real.window_mask, -1.0, 0.0).astype(np.float32)
        # Convert CCW to Godot clockwise [0, 2, 1].
        out = np.empty((len(pts) * 3, 10), np.float32)
        for k, idx in enumerate((0, 2, 1)):
            out[k::3, 0:3] = pts[:, idx]
            out[k::3, 3:6] = n
            out[k::3, 6:9] = cols[:, idx]
            out[k::3, 9] = win
        rows[name] = [at, len(out)]
        at += len(out)
        chunks.append(out)
    raw = np.concatenate(chunks, axis=0).astype("<f4").tobytes()
    (out_dir / "near.bin").write_bytes(raw)
    (out_dir / "near.json").write_text(json.dumps({"floats": 10, "count": at, "rows": rows}) + "\n")


if __name__ == "__main__":
    args = sys.argv[1:]
    want_near = "--near" in args
    pos_args = [a for a in args if not a.startswith("--")]
    arg = Path(pos_args[0]) if pos_args else None
    run(arg)
    if want_near and arg is not None:
        dump_near_meshes(arg, make_specs())
