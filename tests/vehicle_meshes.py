"""Exercise the vehicle writer with seams, daylight and float32 collapse, then audit the fleet."""
import importlib.util
import json
from pathlib import Path
import struct
import tempfile

import numpy as np
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from vehicles import far, pack, rolling


def fixture(path):
    # v[4] rounds onto v[3]. Only the latter belongs to a sound face.
    v = np.array([[1., 0, 0], [0, 0, 0], [0, 0, 1], [2, 1, 0], [2 + 1e-9, 1, 0]])
    f = np.array([[0, 3, 2], [0, 3, 4]])
    n = np.tile([0., 0., 1.], (5, 1))
    n[4] = 0.
    seam = np.arange(35).reshape(5, 7) / 35.
    seen = np.arange(5) / 5.
    day = seam[:, :2] ** 2
    counts = {}
    pack.glb([("door", "paint", v, n, f, seam, seen, None),
              ("room", "trim", v, n, f, None, seen, day)], path, {"doors": 1}, counts=counts)
    assert counts == {"door_paint": 1, "room_trim": 1}
    raw = path.read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + size])
    assert doc["asset"]["extras"] == {"doors": 1}
    kept = [0, 2, 3]
    for i, (_, _, p, _, tri, shade) in enumerate(far.rows(path)):
        np.testing.assert_array_equal(tri, [[0, 2, 1]])
        np.testing.assert_array_equal(p, v[kept])
        np.testing.assert_allclose(shade, seen[kept], atol=.002)
        attrs = doc["meshes"][i]["primitives"][0]["attributes"]

        def values(name):
            a = doc["accessors"][attrs[name]]
            offset = 28 + size + doc["bufferViews"][a["bufferView"]]["byteOffset"]
            return np.frombuffer(raw, far.TYPES[a["componentType"]], a["count"] * far.WIDE[a["type"]], offset).reshape(a["count"], -1)

        if i == 0:
            for name, k in [("TEXCOORD_0", 0), ("TEXCOORD_2", 3), ("TEXCOORD_3", 5)]:
                np.testing.assert_allclose(values(name), seam[kept, k:k+2])
            np.testing.assert_allclose(values("COLOR_0")[:, 1] / 255., seam[kept, 2], atol=.002)
        else:
            np.testing.assert_allclose(values("COLOR_0")[:, 1:3] / 255., np.sqrt(day[kept]), atol=.002)


def lamps():
    # Two small lamps sharing one finish and an opaque lens. No added geometry.
    v = np.array([[.5, 0., 0.], [.6, 0., 0.], [.5, .1, 0.]])
    v = np.vstack([v, v * [-1, 1, 1], v + [1, 0, 0]])
    f = np.arange(9).reshape(3, 3)
    n = np.tile([0., 0., 1.], (9, 1))
    body = [("body", "tail", v[:6], n[:6], f[:2], np.ones(6))]
    copy = [("far", "plastic", v, n, f, None, np.ones(9), None)]
    sheet = {"finishes": {"tail": {"kind": "lamp"}}}
    kept = far.keep_lamps(copy, body, sheet)
    assert {m: len(t) for _, m, _, _, t, *_ in kept} == {"plastic": 1, "tail": 2}
    assert far.keep_lamps(kept, body, sheet) is kept
    assert far.keep_lamps(copy, [], sheet) is copy
    # One name, a missing left lamp, the other still there.
    right = ("far", "tail", v[:3], n[:3], f[:1], None, np.ones(3), None)
    left = ("far", "plastic", v[3:6], n[3:6], f[:1], None, np.ones(3), None)
    assert far.missing_lamps(body, [left, right], sheet) == {"tail": [False]}
    pair = far.keep_lamps([left, right], body, sheet)
    assert len(pair) == 1 and len(pair[0][4]) == 2 and not far.missing_lamps(body, pair, sheet)


def turn():
    # An invented single wheel with 64 facets. The side plane and the four
    # cardinal radii survive a cut across the tread at 45 degrees.
    angle = np.arange(64) * (np.pi / 32)
    flat = np.array([1, 1]) / np.sqrt(2)
    ring = np.stack([np.cos(angle), np.sin(angle)], axis=1) * .32
    pivot = [.7, .316, -1.25]
    sheet = {"parts": {"front": {"role": "wheel", "pivot": pivot, "radius": .32}}}

    def tyre(points):
        v = np.column_stack((np.zeros(len(points)), points)) + pivot
        # A spare vertex outside the skin is never drawn.
        v = np.vstack([v, [0, 8, 8]])
        f = np.column_stack([np.zeros(62, int), np.arange(1, 63), np.arange(2, 64)])
        return [("front", "rubber", v, None, f, None)]

    good = rolling.measure(sheet, tyre(ring))
    assert not rolling.failures(good)
    assert np.isclose(good["front"]["swing_mm"], 320 * (1 - np.cos(np.pi / 64)))
    assert np.isclose(good["front"]["preload_mm"], 4)
    dent = ring - np.maximum(0, ring @ flat - .314)[:, None] * flat
    assert np.allclose(np.abs(dent).max(axis=0), .32)
    assert rolling.failures(rolling.measure(sheet, tyre(dent))) == ["front"]
    for fault in ([], tyre(ring * 0), tyre(ring + [.5, 0]), tyre(ring * np.nan)):
        try:
            rolling.measure(sheet, fault)
        except ValueError:
            continue
        raise AssertionError("Accepted missing, flat, displaced or non-finite tyre")


def profiles():
    from vehicles import outlines
    # A triangular panel at ten metres. Removing its top and shifting the whole
    # panel affect different sides of the coverage score. A one-pixel offset
    # on a sloping edge can include an extra quarter-pixel of sampling error.
    panel = np.array([[[-1., 0., 0.], [1., 0., 0.], [0., 1., 0.]]], dtype=np.float32)
    def shift(t):
        return outlines.compare(panel, t, 10., 0., 100.)
    assert shift(panel) == dict(missing_pct=0., excess_pct=0., max_px=0.)
    moved = shift(panel + [0., 0.1, 0.])
    assert 0.75 <= moved["max_px"] <= 1.25 and min(moved["missing_pct"], moved["excess_pct"]) > 0
    smaller = shift(panel * .5)
    assert 70 < smaller["missing_pct"] < 80 and smaller["excess_pct"] == 0
    try:
        outlines.compare(panel, panel, 0., 0., 100.)
        raise AssertionError("Accepted a panel through the eye")
    except ValueError as exc:
        assert "Camera" in str(exc)


def audit():
    paths = sorted(p for kind in ("cars", "bikes") for p in (Path("assets") / kind).glob("*/*.glb.bin"))
    assert paths
    for path in paths:
        for group, finish, v, n, f, _ in far.rows(path):
            a, b, c = v[f].transpose(1, 0, 2)
            key = (path, group, finish)
            assert len(f) and (np.linalg.norm(np.cross(b-a, c-a), axis=1) > 2e-11).all(), key
            assert len(np.unique(f)) == len(v), key
            assert np.allclose(np.linalg.norm(n, axis=1), 1., atol=1e-4), key
    wheels = 0
    for path in paths:
        if path.name != "far.glb.bin":
            continue
        whole, sheet, _ = far.folder(path.parent)
        contact = rolling.measure(sheet, whole)
        failed = rolling.failures(contact)
        assert not failed, (path.parent, {key: contact[key] for key in failed})
        wheels += len(contact)
        for level in (path, path.with_name("mid.glb.bin")):
            assert level.exists(), level
            missing = far.missing_lamps(whole, far.rows(level), sheet)
            assert not missing, (level, missing)
    print(f"{len(paths)} vehicle meshes, all faces and corners checked, {wheels} rolling tyres")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        fixture(Path(tmp) / "fixture.glb")
    lamps()
    turn()
    if importlib.util.find_spec("cv2"):
        profiles()
    else:
        print("SKIP vehicle outline checks. OpenCV is missing")
    audit()
