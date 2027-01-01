"""Check the post-adoption alignment on synthetic wheels and on traffic cars."""
import argparse
from copy import deepcopy
import json
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory
from unittest.mock import patch

import numpy as np
from scipy.spatial.transform import Rotation

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from made import ball
from vehicles import adopt, common_cars, far, pack, rolling, special_rolling, special_signals, special_wells, wheels
from vehicles.visibility import depth
from special_surfaces import exterior, sight_lines


def must_reject(operation):
    try:
        operation()
    except ValueError:
        return
    raise AssertionError("Fault passed the wheel alignment check")


def fixture():
    # A small delivery van, posed with the steering turned. Its hub centres
    # are offset in opposite directions on each side, like a parked model.
    radius = .35
    sheet, rows = {"parts": {}}, []
    angle = np.arange(32) * np.pi / 16
    circle = np.c_[np.cos(angle), np.sin(angle)]
    v = np.c_[np.repeat([-.1, .1], 32), np.tile(circle * radius, (2, 1))]
    n = np.c_[np.zeros(64), np.tile(circle, (2, 1))]
    i = np.arange(32)
    j = (i + 1) % 32
    f = np.vstack((np.c_[i, i + 32, j], np.c_[j, i + 32, j + 32]))
    colour = np.linspace(.25, .75, 64)
    marker = np.array([[0., 0., 0.], [.02, 0., 0.], [0., .02, 0.]])
    for end, z in (("f", -1.25), ("r", 1.25)):
        for side, sign in (("l", -1), ("r", 1)):
            wheel, hub = f"wheel-{end}{side}", f"hub-{end}{side}"
            pivot = [sign * .81, radius + .005, z + sign * .007]
            sheet["parts"][wheel] = dict(role="wheel", pivot=pivot, radius=pivot[1])
            sheet["parts"][hub] = dict(role="hub", pivot=pivot)
            turn = Rotation.from_euler("y", 18 if end == "f" else 0, degrees=True)
            rows.append((wheel, "rubber", turn.apply(v) + pivot, turn.apply(n), f, colour))
            rows.append((hub, "metal", turn.apply(marker) + pivot, turn.apply(n[:3]), np.array([[0, 1, 2]]), colour[:3]))
    check = lambda: special_rolling.check(sheet, rows, 2.5, radius)
    must_reject(check)
    rows = special_rolling.aligned(sheet, rows, radius)
    check()
    for g, m, p, normals, faces, shade in rows:
        local = p - sheet["parts"][g]["pivot"]
        if m == "metal":
            np.testing.assert_allclose(local, marker, atol=1e-5)
        else:
            np.testing.assert_allclose(local[:64], v, atol=1e-5)
            np.testing.assert_allclose(normals[:64], n, atol=1e-5)
            np.testing.assert_array_equal(shade[:64], colour)
            assert len(faces) > len(f)
    # Prove both guards independently of the initial skew.
    must_reject(lambda: special_rolling.check(sheet, rows, 2.6, radius))
    turned = deepcopy(rows)
    turned[0][2][:] = Rotation.from_euler("y", 4, degrees=True).apply(
        rows[0][2] - sheet["parts"]["wheel-fl"]["pivot"]) + sheet["parts"]["wheel-fl"]["pivot"]
    must_reject(lambda: special_rolling.check(sheet, turned, 2.5, radius))
    housings(sheet, rows)
    glazing()
    print("Synthetic wheel alignment, hub fit, shade and fault checks passed")


def glazing():
    """Repair a missing centre and an open hem without doubling the glass."""
    v = np.array([[.8, y, z] for a, b in ((.01, .99), (.4, .6))
                  for y, z in ((a, a), (b, a), (b, b), (a, b))])
    f = np.array([face for i in range(4) for j in [(i+1) % 4]
                  for face in ((i, j, j+4), (i, j+4, i+4))])
    n = np.tile([1., 0., 0.], (len(v), 1))
    spec = dict(height=[0., 1.], sides=[dict(x=.8, bays=[[0., 0., 1.]])])
    raw = (v, n, f, np.ones(len(v)), "tint")
    points, normals, grid, shade = special_wells._windows(*raw, spec)
    a, b, c = points[grid].transpose(1, 0, 2)
    area = np.cross(b-a, c-a)[:, 0] * .5
    assert np.all(area > 0)
    np.testing.assert_allclose(area.sum(), 1., atol=1e-10)
    np.testing.assert_array_equal(points[:len(v)], v)
    np.testing.assert_array_equal(grid[:len(f)], f)
    np.testing.assert_array_equal(normals[:, 0], np.ones(len(points)))
    np.testing.assert_array_equal(shade, np.ones(len(points)))
    spec["sides"][0]["x"] = .9
    must_reject(lambda: special_wells._windows(*raw, spec))


def defender(body, sheet):
    """The far side and the cabin must not hide a split window or an open flare."""
    glass = exterior(body, {"paint", "trim", "tint"})
    panels = exterior(body, {"black", "trim", "paint"})
    for sign in (-1, 1):
        sight_lines(f"Defender glass {sign}", *glass, 0, sign, np.arange(1.296, 1.741, .0014),
                    np.arange(-.42, 2.070, .0014), .735)
        for axle in ("wheel-fr", "wheel-rr"):
            centre = sheet["parts"][axle]["pivot"][2]
            sight_lines(f"Defender {axle} housing {sign}", *panels, 0, sign, np.arange(.786, .909, .0014),
                        np.arange(centre-.24, centre+.24, .0014), .380)


def housings(sheet, rows):
    """A narrow front well, a duplicated seam and a separate exterior panel."""
    v = np.array([[.61, .30, -1.32], [.61, .45, -1.32], [.61, .30, -1.17],
                  [.61, .30, -1.17], [.61, .45, -1.32], [.61, .45, -1.17],
                  [.85, .71, -1.32], [.88, .74, -1.32], [.88, .71, -1.17]], dtype=np.float32)
    n = np.tile(np.array([1., 0., 0.], dtype=np.float32), (len(v), 1))
    f = np.arange(len(v)).reshape(-1, 3)
    shade = np.linspace(.3, .7, len(v))
    raw = rows + [("body", "trim", v, n, f, shade)]
    station = dict(finish="trim", wall=.61, edge=.76)
    wells = {"front": station}
    changed = special_wells.fit(sheet, raw, wells)
    q, normal, faces, light = changed[-1][2:]
    limit = min(wheels.planted_inboard(p, sheet["parts"][g]["pivot"], 2.5, .60)
                for g, m, p, *_ in rows if m == "rubber" and g in ("wheel-fl", "wheel-fr"))
    np.testing.assert_allclose(q[:6, 0], limit - .006, atol=1e-6)
    np.testing.assert_array_equal(q[2], q[3])
    np.testing.assert_array_equal(q[6:], v[6:])
    np.testing.assert_array_equal(normal, n)
    np.testing.assert_array_equal(faces, f)
    np.testing.assert_array_equal(light, shade)
    assert special_wells.fit(sheet, changed, wells) is changed
    assert special_wells.fit(sheet, raw, {}) is raw
    must_reject(lambda: special_wells.fit(sheet, rows, wells))
    must_reject(lambda: special_wells.fit(sheet, raw, {"front": dict(station, wall=.70)}))
    must_reject(lambda: special_wells.fit(sheet, raw, {"unknown": station}))
    # A rigid request to drive the first corner across the opposite edge
    # must fail if the lower bound leaves no room to preserve winding.
    jump = np.zeros_like(v)
    jump[0, 1] = .25
    must_reject(lambda: special_wells._move(v, n, f, jump, np.linalg.norm(jump, axis=1)))
    # The third corner is almost on the edge. The field asks to move
    # it independently, which would leave a visible triangular fin.
    seam = np.array([[.55, .345, -1.4], [.54, .345, -1.1],
                     [.545, .34500005, -1.25]], dtype=np.float32)
    shift = np.zeros_like(seam, dtype=float)
    shift[:, 0] = [-.02, -.07, -.01]
    result, _ = special_wells._move(seam, n[:3], f[:1], shift, np.zeros(3))
    old = special_wells._area(seam.astype(float), f[:1])[0]
    new = special_wells._area(result.astype(float), f[:1])[0]
    assert new @ old >= .1 * (old @ old) and np.linalg.norm(new) < 5e-7
    assert np.linalg.norm(result - seam) > .02
    shift[1:] = 0.
    must_reject(lambda: special_wells._move(seam, n[:3], f[:1], shift, -shift[:, 0]))


def fittings():
    """Move a shallow seat and fill a deep one, retaining the adopted trim."""
    v = np.array([[-.35, 0., .97], [.35, 0., .97], [.35, .24, .97], [-.35, .24, .97]])
    n = np.tile([0., 0., 1.], (4, 1))
    f = np.array([[0, 1, 2], [0, 2, 3]])
    shade = np.array([.15, .25, .35, .45])
    raw = [("body", "trim", v, n, f, shade)]
    spot = dict(center=[0., .12, 1.], size=[.305, .152], front=False)
    sheet = dict(plates=[dict(spot, center=[0., .12, 1.03])])
    recipe = dict(plates=[spot])
    assert special_rolling.seats(sheet, recipe)
    assert not special_rolling.seats(sheet, recipe)
    assert sheet["plates"] == [spot]
    must_reject(lambda: special_rolling.seats({"plates": []}, recipe))
    assert common_cars.plate_fit(raw, sheet)[1] > 29.
    fitted = special_rolling.carriers(raw, sheet["plates"])
    assert len(fitted) == len(raw)
    for source, result in zip(raw[0][2:], fitted[0][2:]):
        np.testing.assert_array_equal(result[:len(source)], source)
    assert len(fitted[0][2]) > len(v)
    np.testing.assert_allclose(fitted[0][5][len(v):], .30)
    np.testing.assert_allclose(common_cars.plate_fit(fitted, sheet), [-1., 1.])
    assert special_rolling.carriers(fitted, sheet["plates"]) is fitted
    must_reject(lambda: special_rolling.carriers([("body", "paint", *raw[0][2:])], sheet["plates"]))


def covers():
    """Turn a back-facing cover as a whole, including a split along the diagonal."""
    panel = np.array([[-.085, .6, 2.], [.085, .6, 2.], [.085, .69, 2.], [-.085, .69, 2.]])
    left = panel[[0, 2, 1, 0, 3, 2]] - [.4, 0., 0.]
    right = panel[[0, 1, 2, 0, 2, 3]] + [.4, 0., 0.]
    v = np.vstack([left, right, left * [1., 1., -1.], right * [1., 1., -1.]])
    n = np.tile([0., 0., -1.], (len(v), 1))
    n[6:12] *= -1.
    n[18:] *= -1.
    f = np.arange(len(v)).reshape(-1, 3)
    shade = np.linspace(.5, 1., len(v))
    stock = [("body", "lens", v, n, f, shade)]
    result = special_rolling.lamp_covers(stock, "rear", 2)
    _, _, points, normals, faces, light = result[0]
    assert points is v and light is shade
    assert np.array_equal(normals[:6], -n[:6])
    assert np.array_equal(faces[:2], f[:2, ::-1])
    assert np.array_equal(normals[6:], n[6:]) and np.array_equal(faces[2:], f[2:])
    assert special_rolling.lamp_covers(result, "rear", 2) is result
    fitted = special_rolling.lamp_covers(result, "front", 2)
    _, _, points, axes, triangles, light = fitted[0]
    assert points is v and light is shade
    assert np.array_equal(axes[:18], normals[:18]) and np.array_equal(triangles[:6], faces[:6])
    assert np.array_equal(axes[18:], -n[18:]) and np.array_equal(triangles[6:], f[6:, ::-1])
    assert special_rolling.lamp_covers(fitted, "front", 2) is fitted
    must_reject(lambda: special_rolling.lamp_covers(stock, "side", 2))
    must_reject(lambda: special_rolling.lamp_covers(stock, "rear", 3))
    # Don't decide a whole cover from a single triangle.
    mixed = f.copy()
    mixed[0] = mixed[0, ::-1]
    must_reject(lambda: special_rolling.lamp_covers([("body", "lens", v, n, mixed, shade)], "rear", 2))


def rear_frames(folder, body, spec):
    """Test both combined turn/tail lights through the actual traffic skin."""
    must_reject(lambda: special_signals.rectangular([r for r in body if r[1] != "turn-rl"], **spec))
    must_reject(lambda: special_signals.rectangular(body, **dict(spec, depth=.01)))
    for name in ("turn-rl", "turn-rr"):
        _, _, p, _, t, _ = next(row for row in body if row[1] == name)
        a, b, c = p[t].astype(float).transpose(1, 0, 2)
        area = np.cross(b-a, c-a)[:, 2].sum() / 2
        for level, distance, limit in (("mid", 18., .10), ("far", 40., .25)):
            rows = list(far.rows(folder / f"{level}.glb.bin"))
            _, _, v, _, f, _ = next(row for row in rows if row[1] == name)
            np.testing.assert_allclose([v.min(0)[:2], v.max(0)[:2]], [p.min(0)[:2], p.max(0)[:2]], atol=.0001)
            a, b, c = v[f].astype(float).transpose(1, 0, 2)
            signed = np.cross(b-a, c-a)[:, 2]
            assert np.all(signed > 0) and abs(signed.sum() / (2*area) - 1.) < .001

            # One centre sample per pixel at 1080p and a vertical field of
            # 62 degrees. Sweep the image by one pixel in both directions.
            pitch = 2 * distance * np.tan(np.radians(31)) / 1080
            steps = 32

            def line(lo, hi):
                n = int(np.ceil((hi-lo) / (2*pitch))) * steps
                return (lo+hi)*.5 + (np.arange(-n, n)+.5) * pitch / steps

            x, y = [line(lo, hi) for lo, hi in zip(v.min(0)[:2], v.max(0)[:2])]
            lamp = depth(v, f, x, y, axis=2)
            cover = np.full_like(lamp, -np.inf)
            for _, m, points, _, tris, _ in rows:
                if m in (name, "tint", "lens") or points[:, 2].max() < v[:, 2].min():
                    continue
                np.maximum(cover, depth(points, tris, x, y, axis=2), out=cover)
            visible = lamp > cover
            assert visible.sum() >= .98 * np.isfinite(lamp).sum(), f"Covered {name} in {level}"
            samples = visible.reshape(len(y)//steps, steps, len(x)//steps, steps)
            missed = 1. - samples.any(axis=(0, 2)).mean()
            print(f"{level} {name}, {missed:.2%} of subpixel positions miss the lamp")
            assert missed <= limit


def staging(folder):
    """Stale distance copies are replaced even when the body already fits."""
    with TemporaryDirectory() as temp:
        source = Path(temp) / "original"
        shutil.copytree(folder, source)
        out = Path(temp) / "review"
        original = {p.name: p.read_bytes() for p in folder.iterdir() if p.is_file()}
        recipe = json.loads((special_rolling.RECIPES / folder.name / "recipe.json").read_text())
        levels = ("mid.glb.bin", "far.glb.bin")
        for level in levels:
            (source / level).write_bytes(b"stale")

        def reduce(work, *, far_limit, far_cell, match_contact, details=()):
            assert match_contact is True
            assert far_limit == recipe["rolling"]["far_limit"] > 0
            assert far_cell == recipe["rolling"].get("far_cell")
            assert (work / "sheet.json").read_bytes() == original["sheet.json"]
            if "rear_frames" in recipe["rolling"]:
                assert sum(len(q[3]) for q in details) == 88
                shell = list(far.rows(work / "body.glb.bin"))
                assert not any(row[1] in ("turn-rl", "turn-rr") for row in shell)
                assert sum(len(q[4]) for q in shell) == sum(len(q[4]) for q in far.rows(folder / "body.glb.bin"))
            else:
                assert not details and (work / "body.glb.bin").read_bytes() == original["body.glb.bin"]
            for name in levels:
                (work / name).write_bytes(original[name])

        with patch.object(special_rolling.far, "main", side_effect=reduce) as reducer:
            special_rolling.build(source, out)
            reducer.assert_called_once()
        for name, content in original.items():
            expected = b"stale" if name in levels else content
            assert expected == (source / name).read_bytes()
            assert content == (out / name).read_bytes()
        try:
            special_rolling.build(folder, out)
        except FileExistsError:
            pass
        else:
            raise AssertionError("Overwrote an existing destination")
        must_reject(lambda: special_rolling.build(out, out / "nested"))
        denied = Path(temp) / "denied"
        with patch.object(special_rolling.common_cars, "plate_fit", return_value=(np.nan, np.nan)):
            must_reject(lambda: special_rolling.build(out, denied))
        assert not denied.exists()
        # A valid GLB whose extra metadata cannot survive the writer must
        # not be silently converted.
        body = out / "body.glb.bin"
        altered = bytearray(body.read_bytes())
        tag = b'"generator":"'
        altered[altered.index(tag) + len(tag)] = ord("X")
        body.write_bytes(altered)
        must_reject(lambda: special_rolling.build(out, denied))
        assert body.read_bytes() == altered and not denied.exists()
        (out / "sheet.json").write_text(json.dumps(dict(id=folder.name, credit="missing")))
        must_reject(lambda: special_rolling.build(out, denied))
        assert not denied.exists()


def grids():
    """A coarser envelope must change the far copy alone, even with a warm cache."""
    with TemporaryDirectory() as temp:
        path = Path(temp)
        v, n, f = ball(.16, (0, .17, 0), 20)
        pack.glb([("body", "paint", v, n, f, None, np.ones(len(v)), None)], path / "body.glb.bin")
        (path / "sheet.json").write_text(json.dumps({"finishes": {"paint": {"kind": "paint"}}}))
        for bad in (0., -.01, np.nan, np.inf):
            must_reject(lambda: far.main(path, far_cell=bad))

        def render(pitch):
            far.main(path, {"mid": 400, "far": 160}, kept=path, fine=.003, far_cell=pitch)
            return tuple((path / f"{level}.glb.bin").read_bytes() for level in ("mid", "far"))

        original = render(None)
        changed = render(.017)
        assert changed[0] == original[0] and changed[1] != original[1]
        with patch.object(far, "wrapped", side_effect=AssertionError("Did not reuse the fitted surface")):
            assert render(.017) == changed
            assert render(None) == original


def traffic(cars):
    for file in sorted(special_rolling.RECIPES.glob("*/recipe.json")):
        recipe = json.loads(file.read_text())
        if "rolling" not in recipe:
            continue
        name = recipe["id"]
        folder = cars / name
        body, sheet, _ = far.folder(folder)
        assert sheet["credit"] == adopt.credit(recipe["source"])
        assert sheet.get("bump_travel") == recipe["rolling"].get("bump_travel")
        special_rolling.check(sheet, body, recipe["wheelbase"], recipe["rolling"]["radius"])
        settings = recipe["rolling"]
        assert special_wells.fit(sheet, body, settings["wells"], settings.get("side_windows")) is body, name
        for end, count in settings.get("lamp_covers", {}).items():
            assert special_rolling.lamp_covers(body, end, count) is body, name
        assert not special_rolling.seats(sheet, recipe), name
        for plate in sheet["plates"]:
            peak, gap = common_cars.plate_fit(body, {"plates": [plate]})
            assert -1.5 <= peak < 1.8 and gap < 8., (name, peak, gap)
        if name == "defender_110":
            defender(body, sheet)
        if "rear_frames" in settings:
            rear_frames(folder, body, settings["rear_frames"])
        if name in ("porsche_930", "volvo_s90", "defender_110", "wrangler_jk"):
            staging(folder)
        measured = rolling.measure(sheet, body)
        print(name, "maximum swing in mm", round(max(r["swing_mm"] for r in measured.values()), 3))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cars", nargs="?", type=Path, default=ROOT / "assets/cars")
    args = parser.parse_args()
    fixture()
    grids()
    fittings()
    covers()
    traffic(args.cars)
