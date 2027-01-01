"""Check the loaded tyre shape and reflections on the exported VinFast bodies."""
import json
import os
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory
from unittest.mock import patch

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from vehicles import far, pack, panels, shapes, variant, visibility, wheels
from vehicles.common_cars import plate_fit
from vehicles.sheet import Sheet
from vehicles.vf_series import Highlights, fair_recess, fair_windscreen, pressing, review_recipe, side_samples
from vehicles.vf_series_mirror import backing, driver_view, glass_support, seat
from vehicles.visibility import depth, reflected


def recipe():
    with TemporaryDirectory() as tmp:
        source, work = Path(tmp) / "source", Path(tmp) / "work"
        source.mkdir()
        work.mkdir()
        expected = {"paints": {"Cloud": {}, "Ocean": {}}}
        current = source / "recipe.json"
        original = json.dumps(expected)
        current.write_text(original)
        review_recipe(source, work, expected)
        candidate = work / "recipe.json.new"
        assert not candidate.exists()
        for new in ({"paints": {"Ocean": {}, "Cloud": {}}}, {"paints": {"Fern": {}}}):
            with patch("builtins.print") as report:
                review_recipe(source, work, new)
                report.assert_called_once()
            assert list(json.loads(candidate.read_text())["paints"]) == list(new["paints"])
        assert current.read_text() == original


def targets():
    # One door needs both sides of the gap. A painted wheel is outside the
    # seam pass, and lamp lenses receive no bake.
    groups = {("body", "paint"), ("door", "paint"), ("front", "lens"),
              ("roof", "sign"), ("wheel-fr", "paint"), ("body", "trim")}
    assert variant.targets(groups, ["door_*", "front_lens"], ["lens"]) == ["paint.body", "paint.door"]
    assert variant.targets(groups, ["roof_sign", "wheel-*_paint"]) == ["paint.wheel-fr", "sign.roof"]
    assert variant.targets(groups, ["front_lens"], ["lens"]) == []
    for nodes in ([], ["roof_sign", "missing_*"]):
        with np.testing.assert_raises(ValueError):
            variant.targets(groups, nodes)


def transfer():
    """A taxi door still needs the seam against the inherited wing."""
    with TemporaryDirectory() as root:
        base, whole, out = (Path(root) / name for name in ("car", "whole", "taxi"))
        uv = np.array([[0., 0.], [1., 0.], [1., 1.], [0., 1.]])
        v = np.c_[uv[:, 0], np.zeros(4), uv[:, 1]] * .2
        n = np.tile([0., 1., 0.], (4, 1))
        f = np.array([[0, 2, 1], [0, 3, 2]])
        shade = np.array([.2, .5, .7, 1.])
        pattern = np.c_[uv, 1. - shade, .2 + uv, 2. - uv]
        wing = ("body", "paint", v, n, f, None, shade, None)
        extras = [
            ("door", "paint", v + [.203, 0., 0.], n, f, None, shade, None),
            ("door", "decal", v, n, f, pattern, shade, None),
            ("door", "trim", v, n, f, None, shade, uv * .5),
            ("door", "lens", v, n, f, uv, None, None),
        ]
        for folder, rows in ((base, [wing]), (whole, [wing, *extras])):
            folder.mkdir()
            pack.glb(rows, folder / "body.glb.bin")
            sheet = {"finishes": {m: {} for _, m, *_ in rows}}
            (folder / "sheet.json").write_text(json.dumps(sheet))
        source = whole / "body.glb.bin"
        assert pack.along_gaps(source)
        with patch("builtins.print"):
            variant.main(whole, base, out, ["door_*"])
        selected = [row for row in far.rows(source, packed=True) if row[0] == "door"]
        result = list(far.rows(out / "extra.glb.bin", packed=True))
        assert len(selected) == len(result) == len(extras)
        assert selected[0][6][:, 3].min() < 64
        assert selected[1][5].shape == (4, 7)
        assert selected[3][6] is None
        for before, after in zip(selected, result):
            assert before[:2] == after[:2]
            for a, b in zip(before[2:], after[2:]):
                np.testing.assert_array_equal(a, b)
        # A traffic reader still sees only the openness, white by default.
        simple = list(far.rows(out / "extra.glb.bin"))
        assert all(len(row) == 6 and row[5].ndim == 1 for row in simple)
        np.testing.assert_array_equal(simple[3][5], np.ones(4))

        # The usual unpatterned trim transfers exactly as before.
        trim, old, new = (Path(root) / name for name in ("trim.glb", "old.glb", "new.glb"))
        pack.glb([("sill", "trim", v, n, f, None, shade, None)], trim)
        g, m, v, n, f, seen = next(far.rows(trim))
        pack.glb([(g, m, v, n, f, None, seen, None)], old)
        pack.glb(list(far.rows(trim, packed=True)), new)
        assert trim.read_bytes() == old.read_bytes() == new.read_bytes()


def occlusion():
    with TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        mesh, plan, result = tmp / "mesh.npz", tmp / "plan.json", tmp / "visibility.npz"
        v = np.array([[0, .05, 0], [.04, .05, 0], [0, .05, .04]])
        n = np.tile([0., 1., 0.], (3, 1))
        faces = np.array([[0, 1, 2]])
        data = {("body", "paint"): (v, n, faces),
                ("body", "trim"): (v, -n, faces),
                ("body", "lens"): (v + [0., .01, 0.], n, faces),
                ("wheel-fl", "rubber"): (v, -n, faces)}
        # Two opaque linings 0.3 mm apart, like the thin returns inside
        # a cabin. A long normal offset would jump straight through.
        inner = v + [.30, 0., 0.]
        outer = (inner - inner.mean(0)) * 3 + inner.mean(0) + [0., .0003, 0.]
        data["body", "inner"] = (inner, n, faces[:, ::-1])
        data["body", "outer"] = (outer, -n, faces)
        pack._save(data, mesh)
        full = dict(samples=16, clear=["lens"], alone=["wheel-fl"], ground=[-2., -2., 2., 2.])
        keys = variant.targets(data, ["body_inner", "wheel-*_rubber"], full["clear"])
        selected = dict(full, targets=keys)
        plan.write_text(json.dumps(full))

        def bake(name="occlude.py"):
            pack._blender(name, str(mesh), str(plan), str(result), log=str(tmp / "log"))

        # Use a stand-in compiler and renderer for dispatch and cache checks.
        cc = tmp / "compiler"
        cc.write_bytes(b"compiler")
        with patch.dict(os.environ, BLENDER=sys.executable, ATUM_BAKE_CACHE="1", ATUM_OCCLUSION=""), \
                patch.object(pack.shutil, "which", side_effect=lambda name: str(cc) if name == "cc" else name), \
                patch.object(pack.subprocess, "run", side_effect=lambda *a, **kw: result.write_bytes(b"lit")) as run:
            bake()
            assert "-P" in run.call_args.args[0]
            os.environ["ATUM_OCCLUSION"] = "cpu"
            bake()
            bake()
            assert run.call_count == 2
            assert Path(run.call_args.args[0][1]).name == "occlude_cpu.py"
            stamp = json.loads(result.with_suffix(".stamp.json").read_text())
            files = {Path(p).name for p in stamp["key"]["inputs"]}
            assert {"occlude_cpu.c", "occlude_cpu.py", "compiler", "mesh.npz", "plan.json"} <= files
            cc.write_bytes(b"new compiler")
            bake()
            assert run.call_count == 3
            bake("skylit.py")
            assert run.call_count == 4 and "-P" in run.call_args.args[0]
            plan.write_text(json.dumps(selected))
            bake()
            bake()
            assert run.call_count == 5
            # A moved blocker invalidates the lighting even if it is
            # absent from the variant's list of receivers.
            pack._save(data | {("body", "outer"): (outer + [0., .03, 0.], -n, faces)}, mesh)
            bake()
            bake()
            assert run.call_count == 6

        # A partial bake is valid for that variant, never for the base car.
        prefix = str(tmp / "kept")
        raw = {k: (*m, None) for k, m in data.items()}
        np.savez(prefix + "-open.npz", **{k: np.ones(3) for k in keys})
        assert len(pack.openness(raw, prefix, selected, kept=True)) == 2
        with np.testing.assert_raises(ValueError):
            pack.openness(raw, prefix, full, kept=True)
        np.savez(prefix + "-open.npz", none=np.zeros(1))
        assert pack.openness(raw, prefix, full, kept=True) == {}  # draft

        # Also exercise the real C path on a host with a matching toolchain.
        if sys.platform == "linux" and shutil.which("cc"):
            pack._save(data, mesh)
            plan.write_text(json.dumps(full))
            with patch.dict(os.environ, ATUM_OCCLUSION="cpu", ATUM_BAKE_CACHE="0"):
                bake()
            with np.load(result) as out:
                assert set(out.files) == {"paint.body", "trim.body", "rubber.wheel-fl",
                                          "inner.body", "outer.body"}
                np.testing.assert_array_equal(out["inner.body"], np.zeros(3))
                np.testing.assert_array_equal(out["paint.body"], np.ones(3))
                np.testing.assert_array_equal(out["trim.body"], np.zeros(3))
                np.testing.assert_array_equal(out["rubber.wheel-fl"], np.ones(3))
                expected = {k: out[k] for k in keys}
            # The outer lining still casts shade on the selected inner one.
            plan.write_text(json.dumps(selected))
            with patch.dict(os.environ, ATUM_OCCLUSION="cpu", ATUM_BAKE_CACHE="0"):
                bake()
            with np.load(result) as out:
                assert sorted(out.files) == keys
                for key in keys:
                    np.testing.assert_array_equal(out[key], expected[key])


def paint_samples():
    # A symmetrical car with bonnet, door, wing and turned edge samples.
    paint = Highlights(bonnet=(.70, .78, -1.90, -1.10), doors=(.76, .43, .90, -.9, .92))
    wing = (.71, .76, 1., -1.70, -1.06)
    v = np.array([[.52, .88, -1.52], [.80, .68, .12], [.76, .86, -1.34], [.79, .82, -1.42]])
    n = np.array([[0, 1, 0], [1, 0, 0], [.6, .8, 0], [.28, .96, 0]])
    for side in ([1, 1, 1], [-1, 1, 1]):
        points, normals = v * side, n * side
        groups = {("body", "paint"): [(points, normals), (points, -normals)],
                  ("body", "trim"): [(points, normals)]}
        np.testing.assert_array_equal(paint.select(points, normals), [1, 1, 0, 0])
        np.testing.assert_array_equal(paint.held(groups)["paint"], points[:2])
        np.testing.assert_array_equal(paint.held(groups, wing=wing)["paint"], points[:3])
        np.testing.assert_array_equal(side_samples(points, wing), [0, 0, 1, 1])
        np.testing.assert_array_equal(side_samples(points, wing, normals), [0, 0, 1, 0])
        assert not side_samples(points, wing, -normals).any()
    bumper = Highlights(paint.bonnet, paint.doors, nose=(0., .46, .58, -2.))
    lip = np.array([[0., .56, -2.02], [.15, .56, -2.01], [.18, .61, -2.01]])
    normal = np.tile([0., 0., -1.], (3, 1))
    np.testing.assert_array_equal(bumper.select(lip, normal), [1, 1, 0])
    assert not bumper.select(lip, -normal).any()


def pocket():
    # A broad stamped recess. The distance from the nearest edge has
    # a sharp ridge along its middle because the opposite edges are close.
    step = .003
    x, y = np.meshgrid(np.arange(-20, 21) * step, np.arange(-15, 16) * step)
    points = np.stack([x, y], -1).reshape(-1, 2)
    distance = np.minimum(.063 - abs(x), .048 - abs(y))
    t = distance / .06
    raw = .016 * t**2 * (3 - 2 * t)
    smooth = fair_recess(points, raw.ravel(), step, .012).reshape(raw.shape)
    assert np.isclose(smooth.max(), raw.max()) and smooth.min() >= 0
    np.testing.assert_allclose(smooth, smooth[::-1], atol=1e-9)
    np.testing.assert_allclose(smooth, smooth[:, ::-1], atol=1e-9)
    assert np.max(np.abs(np.diff(smooth, 2, axis=0))) < .35 * np.max(np.abs(np.diff(raw, 2, axis=0)))
    with np.testing.assert_raises(ValueError):
        fair_recess(points, raw.ravel(), .002, .012)
    with np.testing.assert_raises(ValueError):
        fair_recess(points, raw.ravel(), .003, 0.)


def bent_glass():
    # An invented pane bowed the wrong way between fixed upper and lower rims.
    def pane(u, v):
        return np.c_[.70 * u, 1.1 + .39 * v - .05 * u**2 - .02 * v * (1 - v), -1.1 + .70 * v]

    knots = np.linspace(0, 1, 5)
    s = Sheet(knots, knots, pane, nu=61, nv=55)
    before = s.P.reshape(*s.shape, 3).copy()
    sight = (.49, -1.08, -.42)
    with np.testing.assert_raises(ValueError):
        fair_windscreen(s, "u0", sight, .001)
    np.testing.assert_array_equal(before, s.P.reshape(*s.shape, 3))
    lift = fair_windscreen(s, "u0", sight, .010)
    assert .005 < lift < .010
    after = s.P.reshape(*s.shape, 3)
    np.testing.assert_allclose(before[..., [0, 2]], after[..., [0, 2]], atol=1e-9)
    np.testing.assert_allclose(before[:, [0, -1]], after[:, [0, -1]], atol=1e-9)
    np.testing.assert_allclose(before[-1], after[-1], atol=1e-9)
    y, z = after[:39, :, 1], after[:39, :, 2]
    slope = np.diff(y, axis=1) / np.diff(z, axis=1)
    assert (np.diff(slope, axis=1) < 0).all()


def ridge():
    # A 24 cm rib with measured heights at the start, middle and end.
    line = np.array([[.0, .093], [.12, .093], [.24, .093]])
    fold = pressing(line, [0, .008, 0], (.070, .055), .014)
    x, y = fold["line"].T
    np.testing.assert_allclose(y, .093)
    high = fold["high"]
    np.testing.assert_allclose(high[[0, len(high) // 2, -1]], [0, .008, 0], atol=1e-12)
    assert high.min() >= -1e-12 and high.max() <= .008 + 1e-12
    # Zero first derivative at the ends and at the crest.
    slope = np.gradient(high, x, edge_order=2)
    np.testing.assert_allclose(slope[[0, len(slope) // 2, -1]], 0, atol=.001)

    loop = np.array([[-.02, 0], [.26, 0], [.26, .17], [-.02, .17]])
    mesh = lambda **kw: panels.mesh2d(loop, [], .015, [line], **kw)
    p, t = mesh()
    old_p, old_t = mesh(fold_rows=(.0025, .0075))
    np.testing.assert_array_equal(p, old_p)
    np.testing.assert_array_equal(t, old_t)
    rows = (.0025, .0075, .013, .019, .028)
    q, f = mesh(fold_rows=rows)
    for pts, tris, widths in [(p, t, rows[:2]), (q, f, rows)]:
        # The same cut, including each edge, with denser rows only at the rib.
        np.testing.assert_array_equal(pts[:4], loop)
        for w in [0.] + [d for r in widths for d in (r, -r)]:
            stations = pts[np.isclose(pts[:, 1], .093 + w), 0]
            np.testing.assert_allclose(stations, np.arange(25) * .01)
        a, b, c = pts[tris].transpose(1, 0, 2)
        twice = (b - a)[:, 0] * (c - a)[:, 1] - (b - a)[:, 1] * (c - a)[:, 0]
        assert twice.min() > 0
        np.testing.assert_allclose(twice.sum(), .28 * .17 * 2)
    assert len(p) < len(q) < len(p) + 6 * 25
    for invalid in [(.003, .002), (0,), (-.002,), (np.inf,), (np.nan,), (.002, .002)]:
        with np.testing.assert_raises(ValueError):
            mesh(fold_rows=invalid)


def loaded_tyre():
    # A sloping side and a groove with a circumferential component to
    # its normal. Test both VF 5's compression and Herio's small stretch.
    for target in (.322, .335):
        p = np.array([.10, .25, .11])
        n = np.array([.52, .73, -.45])
        n /= np.linalg.norm(n)
        tangents = np.cross(n, np.eye(3))
        v = np.vstack([[.08, .22, 0], [.01, .329, 0], p, p + tangents * 1e-6, p - tangents * 1e-6])
        normals = np.broadcast_to(n, v.shape)
        faces = np.array([[0, 1, 2]])
        out, way, tri = wheels.loaded((v, normals, faces), .22, target)
        np.testing.assert_array_equal(tri, faces)
        np.testing.assert_allclose(out[:, 0], v[:, 0])
        np.testing.assert_allclose(out[0], v[0])
        np.testing.assert_allclose(out[1], [.01, target, 0])
        np.testing.assert_allclose(np.linalg.norm(way, axis=1), 1.)
        np.testing.assert_allclose(((out[3:6] - out[6:]) / 2e-6) @ way[2], 0., atol=1e-8)

    for target in (.15, .23):
        with np.testing.assert_raises(ValueError):
            wheels.loaded((v, normals, faces), .22, target)


def turning_tyre():
    # A rim with a narrow bead and broad shoulder. Brute force the turn
    # independently of the analytic support, including left/right steering.
    x, y, z = .78, .341, -1.37
    r, half, wheelbase = .344, .115, 2.74
    pivot = np.array([x, y, z])
    local = np.array([[-half, 0, r * .91], [-half * .8, r, 0],
                      [half, .04, -.33], [-.085, .04, 0]])
    q = local + pivot
    for lock in (0., .54, .60):
        t = np.tan(np.linspace(-lock, lock, 101))
        a = np.arctan2(t, 1 + x * t / wheelbase)
        spin = np.arange(360) * np.pi / 180
        along = local[:, 1:] @ np.array([np.sin(spin), np.cos(spin)])
        swept = (local[:, 0, None, None] * np.cos(a)
                 + along[:, :, None] * np.sin(a))
        limit = x + swept.min()
        for hand in ([1, 1, 1], [-1, 1, 1]):
            support = wheels.inboard(q * hand, pivot * hand, wheelbase, lock)
            np.testing.assert_allclose(support, limit, atol=5e-6)
            chassis = wheels.planted_inboard(q * hand, pivot * hand, wheelbase, lock)
            wall = wheels.well_wall(pivot * hand, 2 * half, r, wheelbase, lock=lock)
            assert 0 < wall < chassis - .006 < support
    assert wheels.well_wall(pivot, 2 * half, r, wheelbase) == wall
    with np.testing.assert_raises(ValueError):
        wheels.well_wall(pivot, 2 * half, r, wheelbase, margin=-.01)
    with np.testing.assert_raises(ValueError):
        wheels.inboard(q, pivot, wheelbase, lock=-.10)
    with np.testing.assert_raises(ValueError):
        wheels.inboard(q, pivot, 0.)


def wheel_openings(folder):
    """Probe the packed apertures, including an inherited well, at 5 mm.

    In an upright turn the entire front tyre stays inside a sphere at the
    hub. The rear sweeps a cylinder. Check that fixed trim never crosses
    the opening and compare the inner walls with the lateral bound for a
    planted wheel. This is not a suspension travel test of the outer lip.
    """
    rows, sheet, _ = far.folder(folder)
    # A place can have just one plate format. The taller one must sit
    # below a gate ledge even when the normal plate fits the opening.
    peak, gap = plate_fit(rows, sheet)
    print(f"{folder.name} plate peak {peak:.2f} mm, centre gap {gap:.2f} mm")
    assert peak <= 0 and gap < 8., f"{folder.name} plate fit"
    axles = {k: np.array(v["pivot"]) for k, v in sheet["parts"].items() if v["role"] == "wheel"}
    span = np.ptp([p[2] for p in axles.values()])
    for key, p in axles.items():
        side = int(np.sign(p[0]))
        tyre = np.vstack([v for g, m, v, *_ in rows if g == key and m == "rubber"])
        if p[2] < 0:
            limit = wheels.planted_inboard(tyre, p, span, lock=.60)
            radius = np.linalg.norm(tyre - p, axis=1).max()
        else:
            limit = np.min(tyre[:, 0] * side)
            radius = np.linalg.norm(tyre[:, 1:] - p[1:], axis=1).max()
        count = int(radius / .005)
        grid = np.arange(-count, count + 1) * .005
        disk = np.hypot(grid[:, None], grid[None, :]) < radius
        seen = np.full(disk.shape, -np.inf)
        for part, _, v, _, f, _ in rows:
            if part != "body":
                continue
            hit = depth(v, f, p[1] + grid, p[2] + grid, axis=0, sign=side)
            seen = np.maximum(seen, hit)
        wall = np.max(seen[disk])
        print(f"{folder.name} {key} limit {limit * 1000:.1f}, wall {wall * 1000:.1f} mm")
        assert .20 < wall < limit - .004, f"{folder.name} {key} wheel opening"


# Uninterrupted fields of paint or glass in mm in the game's frame.
# The bonnet includes its creases. Probe each outer band, wing and door
# separately so a lamp, shut line or handle cannot count as a kink.
# Angular limits in degrees for the lengthwise and crosswise probes.
FIELDS = {
    3: dict(bonnet=(-1380, -960, 470, 624), top=(.05, .04), band=(.08, .04),
            wing=(880, 966, -1190, -780), flank=(.16, 1.40),
            glass=(-720, -520, .025), sweep=(.8, 2.60),
            doors=[(712, 918, -478, 104)], side=(.05, .14)),
    5: dict(bonnet=(-1780, -1360, 496, 588), top=(.16, .47), band=(.05, .08),
            wing=(850, 924, -1370, -990), flank=(.42, .85),
            glass=(-1130, -550, .075), sweep=(.02, .32),
            doors=[(625, 814, -672, 20), (666, 821, 302, 608)], side=(.14, .18)),
    6: dict(bonnet=(-1920, -1330, 440, 550), top=(.09, .20), band=(.16, .14),
            wing=(870, 934, -1456, -1150), flank=(.18, .42),
            glass=(-1000, -480, .040), sweep=(.01, 1.65),
            doors=[(571, 830, -620, -80), (571, 830, 320, 830)], side=(.03, .43)),
    8: dict(bonnet=(-2030, -1450, 575, 681), top=(.26, .52), band=(.06, .13),
            wing=(914, 990, -1700, -1320), flank=(.08, .14),
            glass=(-1100, -460, .080), sweep=(.02, .76),
            doors=[(580, 850, -690, 100), (603, 850, 390, 970)], side=(.07, .28)),
    9: dict(bonnet=(-2240, -1430, 515, 600), top=(.12, .25), band=(.07, .11),
            wing=(946, 1024, -1780, -1410), flank=(.08, .12),
            glass=(-1130, -690, .010), sweep=(.35, .47),
            doors=[(770, 970, -680, 40), (770, 970, 440, 920)], side=(.02, .13)),
}


# Follow the sloping shut lines of the doors and the lower edge of the
# painted fin. Each field is a strip on just one side of the actual cut.
# Reference Y, Z in metres, dZ/dY, Y and Z offset limits in mm, bend limits.
POSTS = {
    3: [("C fin", "body", "gloss", 1.194, 1.0397, .69, 1170, 1240, -46, -6, (.02, .02))],
    6: [("C door", "body", "black", 1.346, 1.084, -1.045, 1254, 1362, -56, -18, (.12, .18)),
        ("C quarter", "body", "black", 1.346, 1.084, -1.045, 1254, 1362, 6, 124, (.15, .22))],
    8: [("B front", "door-f", "black", 1.145, .25327, .1946, 1190, 1510, -58, -10, (.11, .20)),
        ("B rear", "body", "black", 1.145, .25327, .1946, 1190, 1510, 10, 62, (.11, .20)),
        ("C", "body", "black", 1.2049, 1.32397, -.6855, 1260, 1460, -36, -10, (.11, .20))],
    9: [("B glass", "body", "tint", 0., 0., 0., 1280, 1420, 212, 300, (.05, .05)),
        ("B cover", "body", "black", 0., 0., 0., 1264, 1450, 106, 180, (.05, .08)),
        ("C cover", "body", "black", 1.486, 1.249, -1.65, 1462, 1512, -32, 32, (.05, .09))],
}


def bend(rays):
    """Angular error against the mean of the rays 2 mm to either side."""
    mean = rays[2:] + rays[:-2]
    mean /= np.linalg.norm(mean, axis=-1, keepdims=True)
    dot = (mean * rays[1:-1]).sum(axis=-1)
    return np.max(np.degrees(np.arccos(np.clip(dot, -1, 1))))


def reflections(folder, number, fields):
    posts = POSTS.get(number, [])
    finishes = {"paint", "windscreen"} | {row[2] for row in posts}
    if number == 3:
        finishes.update(("black", "within"))
    meshes = {(part, finish): (v, f, n) for part, finish, v, n, f, _ in far.rows(folder / "body.glb.bin")
              if finish in finishes}

    def check(label, rays, limits):
        assert np.isfinite(rays).all(), f"VF {number} hole in {label}"
        peaks = (bend(rays), bend(rays.transpose(1, 0, 2)))
        print(f"VF {number} {label} bends {peaks[0]:.3f}, {peaks[1]:.3f} degrees")
        assert np.all(np.less(peaks, limits)), f"VF {number} {label} reflection kink"

    def grid(lo, hi):
        return np.arange(lo, hi + 1, 2) / 1000

    front, back, inner, outer = fields["bonnet"]
    x = grid(-outer, outer)
    top = reflected(*meshes["body", "paint"], x, grid(front, back))
    check("bonnet", top[:, abs(x) <= .39], fields["top"])
    for sign, hand in ((-1, "l"), (1, "r")):
        check("outer bonnet " + hand, top[:, x * sign >= inner / 1000], fields["band"])
        lo, hi, start, stop = fields["wing"]
        rays = reflected(*meshes["body", "paint"], grid(lo, hi), grid(start, stop), axis=0, sign=sign)
        check("wing " + hand, rays, fields["flank"])
        for index, (lo, hi, start, stop) in enumerate(fields["doors"]):
            part = "door-f" + hand if index == 0 and ("door-f" + hand, "paint") in meshes else "body"
            rays = reflected(*meshes[part, "paint"], grid(lo, hi), grid(start, stop), axis=0, sign=sign)
            check("door " + "fr"[index] + hand, rays, fields["side"])
        for name, node, finish, y, z, slope, bottom, top_y, lo, hi, limit in posts:
            part = node + hand if node == "door-f" else node
            points, faces, normals = meshes[part, finish]
            # Shear just the sampling grid, keeping the real normals.
            strip = points.astype(float)
            strip[:, 2] -= z + slope * (strip[:, 1] - y)
            rays = reflected(strip, faces, normals, grid(bottom, top_y), grid(lo, hi), axis=0, sign=sign)
            check("pillar " + name + " " + hand, rays, limit)

    if number == 3:
        # Rotate the sampling grid with the 30 degree rise of the bonnet
        # so the entire corner of the shut line stays in sight.
        v, f, n = meshes["body", "paint"]
        c = np.sqrt(.75)
        for sign, hand in ((-1, "l"), (1, "r")):
            basis = np.array([[sign, 0., 0.], [0., .5, c], [0., c, -.5]])
            p = v @ basis
            near = (p[:, 0] > .55) & (p[:, 1] < -.56) & (p[:, 2] > 1.48)
            corner = p, f[near[f].any(1)], n @ basis
            # One opening at every millimetre along the join. Its
            # projected width includes the foreshortened rolled edges.
            x = np.arange(6250, 6751, 2) / 10000
            s = np.arange(-784, -644) / 1000
            gap = ~np.isfinite(depth(*corner[:2], x, s, axis=2))
            assert not gap[:, [0, -1]].any()
            assert np.all(np.count_nonzero(gap[:, 1:] & ~gap[:, :-1], axis=1) == 1)
            width = .2 * gap.sum(1)
            print(f"VF 3 shut line {hand} projected {width.min():.1f} to {width.max():.1f} mm")
            assert width.min() >= 1.4 and width.max() <= 4.7, "Uneven VF 3 bonnet shut line"
            # The walls and seal must block light with outward faces
            # directly under the slot. The left sampling frame is mirrored.
            blocked = np.zeros_like(gap)
            for finish in ("black", "within"):
                u, faces, _ = meshes["body", finish]
                q = u @ basis
                near = (q[:, 0] > .55) & (q[:, 1] < -.56) & (q[:, 2] > 1.48)
                faces = faces[near[faces].any(1)]
                a, b, d = q[faces].transpose(1, 0, 2)
                front = sign * np.cross(b - a, d - a)[:, 2] < 0
                blocked |= depth(q, faces[front], x, s, axis=2) > 1.48
            assert blocked[gap].all(), f"Daylight through VF 3 shut line {hand}"
            rays = reflected(*corner, grid(660, 702), grid(-740, -668), axis=2)
            check("wing at shut line " + hand, rays, (1.8, 1.5))

    if number == 6:
        # Follow the wing up to the beltline. The left counterpart is
        # pierced by the charge port, so it is not one continuous panel.
        v, f, n = meshes["body", "paint"]
        rays = reflected(v, f, n, grid(946, 994), grid(-1010, -930), axis=0, sign=1)
        check("wing below beltline", rays, (.12, .28))
        # Follow the highlight into the tail. The steep turn across its
        # height is intentional, but the lengthwise reflection is fair.
        for sign, hand in ((-1, "l"), (1, "r")):
            rays = reflected(v, f, n, grid(902, 938), grid(1772, 1866), axis=0, sign=sign)
            check("tail shoulder " + hand, rays, (.85, 7.5))

        # A 35 degree view into the stamped recess below each rear lamp.
        # The panel has a strong deliberate turn here. A nearest-edge
        # crease down its middle used to break the reflected line.
        a = np.radians(35)
        basis = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
        for sign, hand in ((-1, "l"), (1, "r")):
            view = np.diag([sign, 1, 1]) @ basis
            corner = (v - [sign * .735, 0, 1.90]) @ view
            rays = reflected(corner, f, n @ view, grid(-126, 114), grid(660, 765), axis=2)
            check("rear corner " + hand, rays, (2.00, .90))

    if number == 8:
        # Two bends below the headlamp. The lower one follows the ridge,
        # the upper turns out towards the wheel. Look from 42 degrees.
        a = np.radians(42)
        basis = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [np.sin(a), 0, -np.cos(a)]])
        v, f, n = meshes["body", "paint"]
        for sign, hand in ((-1, "l"), (1, "r")):
            view = np.diag([sign, 1, 1]) @ basis
            corner = (v[:, 0] * sign > .20) & (v[:, 2] < -1.75)
            end = v @ view, f[corner[f].any(axis=1)], n @ view
            rays = reflected(*end, grid(-1160, -860), grid(528, 690), axis=2)
            check("bumper ridge " + hand, rays, (.90, .45))
            rays = reflected(*end, grid(-790, -708), grid(672, 760), axis=2)
            check("bumper shoulder " + hand, rays, (1.25, .55))

    front, back, limit = fields["glass"]
    rays = reflected(*meshes["body", "windscreen"], grid(-460, 460), grid(front, back))
    check("windscreen", rays, limit)
    # The glass must keep turning up to the header. A flat pane or an
    # S bend can pass the short-pitch kink check despite bad reflections.
    s = rays[::10, ::5]
    turn = np.diff(np.degrees(np.arctan2(s[..., 2], s[..., 1])), axis=0)
    low, high = fields["sweep"]
    print(f"VF {number} windscreen turn {turn.min():.3f} to {turn.max():.3f} degrees per 20 mm")
    assert low < turn.min() and turn.max() < high, f"VF {number} uneven windscreen"


def daylight(sheet, number):
    finish = sheet["finishes"]
    front = finish["windscreen"]["passes"]
    back = finish["tint"]["passes"]
    if number == 3:
        door = finish["tint"]["ahead"][1]
        expected = [front, door, door, back, back, back]
    else:
        expected = [front, finish["pane-l"]["passes"], finish["pane-r"]["passes"], back, back]
        if number == 8:
            expected.append(finish["roof"]["passes"])
        expected.append(finish["rearscreen"]["passes"])
    assert expected == [row[0] for row in sheet["cabin"]["openings"]], f"VF {number} light mismatch"


def mirror_fit():
    """The case rolls into the aperture with its original slope at the join."""
    axis = shapes.nrm([-.23, .06, 1.])
    across = shapes.nrm(np.cross([0., 1., 0.], axis))
    basis = np.stack([across, np.cross(axis, across), axis])
    pane = np.array([[-.06, -.04, 0.], [.06, -.04, 0.], [.06, .04, 0.],
                     [-.06, .04, 0.]]) @ basis
    lens = pane, np.tile(axis, (4, 1)), np.array([[0, 1, 2], [2, 3, 0]])
    glass = pane[lens[2]]
    v, _, f = backing(lens, axis)
    case = v[f]
    assert closed_volume(case, "mirror support") > 0
    assert glass_support(glass, case, gap=.003) == (1., 1., 1.)
    assert glass_support(glass, case, gap=.002) == (1., 1., 0.)
    assert glass_support(glass[:, ::-1], case) == (0., 1., 0.)

    # A 0.3 mm retaining lip beside a 20 mm square is narrower than the
    # first sample centre. At 0.1 mm exactly three columns must see it.
    square = np.array([[-.01, -.01, 0.], [.01, -.01, 0.],
                       [.01, .01, 0.], [-.01, .01, 0.]])[lens[2]]
    lip = square.copy()
    lip[:, :, 0] = np.minimum(lip[:, :, 0], -.0097)
    rim = np.vstack([lip + [0., 0., .001], square - [0., 0., .002]])
    assert glass_support(square, rim) == (1., 1., 1.)
    assert glass_support(square, rim, pitch=.0001) == (.985, 1., 1.)
    for pitch in (0., -.01, np.inf):
        with np.testing.assert_raises(ValueError):
            glass_support(square, rim, pitch=pitch)
    assert glass_support(glass, case + .004 * axis)[0] == 0.
    assert glass_support(glass, case[:0]) == (1., 0., 0.)

    # A tilted plane behind the rim crosses the optical plane untrimmed.
    t = np.arange(-200, 401) * .0001
    points = np.c_[t, t * 0., 1.5 * t - .018] @ basis
    normals = np.tile(shapes.nrm([-1.5, 0., 1.]) @ basis, (len(t), 1))
    p, n, indices = seat((points, normals, lens[2]), lens, axis)
    assert indices is lens[2]
    np.testing.assert_allclose(p[t <= 0.], points[t <= 0.], atol=1e-12)
    np.testing.assert_allclose(n[t <= 0.], normals[t <= 0.], atol=1e-12)
    assert np.all(np.diff(p @ axis) > 0.) and max(p @ axis) < -.004
    # Central differences away from the splice agree with transported normals.
    tangent = shapes.nrm(p[2:] - p[:-2])
    cosine = (tangent * n[1:-1]).sum(axis=1)
    assert np.max(abs(cosine[t[1:-1] != 0.])) < .0001


def mirror_view():
    eye = np.array([.84, 1.1, .1])
    pane = eye + [[-.06, -.04, -1.], [.06, -.04, -1.], [.06, .04, -1.], [-.06, .04, -1.]]
    f = np.array([[0, 1, 2], [2, 3, 0]])
    base = [("door-fr", "mirror", pane, None, f)]
    cover = eye + [[0., -.04, -.5], [.04, -.04, -.5], [.04, .04, -.5], [0., .04, -.5]]
    front = [*base, ("body", "lining", cover, None, f)]
    assert driver_view(front, eye, 1, []) == (.5, {("body", "lining"): .5})
    assert driver_view(front, eye, 1, ["lining"]) == (1., {})
    reverse = [*base, ("body", "lining", cover, None, f[:, ::-1])]
    assert driver_view(reverse, eye, 1, []) == (1., {})
    # A liner closer than the mirror crosses the near plane with
    # either one or two vertices still visible. Both hide the pane.
    for points in [
        [[-.3, -.04, -.3], [.3, -.04, -.3], [0., .06, .03]],
        [[0., -.06, -.3], [.25, .03, .02], [-.25, .03, .02]],
    ]:
        rows = [*base, ("body", "lining", eye + points, None, f[:1])]
        assert driver_view(rows, eye, 1, []) == (0., {("body", "lining"): 1.})

    for sign in (-1, 1):
        glass = pane * [sign, 1., 1.]
        faces = f[:, ::-1] if sign < 0 else f
        test = [("door", "mirror", glass, None, faces)]
        assert driver_view(test, eye * [sign, 1., 1.], sign, []) == (1., {})


def mirror_sight(folder):
    rows, sheet, _ = far.folder(folder)
    base = folder.parent / sheet["base"] if "base" in sheet else folder
    rows.extend(far.rows(base / "cabin.glb.bin"))
    # The seats are in local space. Leave those out and include the
    # panels, seals and pillars between the driver and both apertures.
    rows = [r for r in rows if not r[0].startswith(("seat", "wheel", "hub"))]
    clear = [k for k, v in sheet["finishes"].items() if v["kind"] == "glass"]
    for side in (-1, 1):
        fraction, blocked = driver_view(rows, sheet["driver"], side, clear)
        assert fraction > .90, (folder.name, side, fraction, blocked)


def mirror_glass(folder):
    """Both packed apertures must be visible with a backing behind the glass."""
    rows = list(far.rows(folder / "body.glb.bin"))
    for door, side in (("door-fl", -1.), ("door-fr", 1.)):
        parts = [(m, v, f) for p, m, v, n, f, _ in rows if p in ("body", door)]
        pane = np.vstack([v[f] for m, v, f in parts if m == "mirror"])
        glass = pane[(pane[:, :, 0] * side > .54).all(axis=1)]
        centre = (glass.min((0, 1)) + glass.max((0, 1))) * .5
        panels = []
        for m, v, f in parts:
            if m == "mirror":
                continue
            # Keep the mirror assembly. A metre-long triangle running
            # along a door can cross the projected area far behind the case.
            local = (abs(v - centre) < .16).all(axis=1)
            panels.append(v[f[local[f].all(axis=1)]])
        info = glass_support(glass, np.vstack(panels), gap=.006, pitch=.0005)
        visible, supported, close = info
        assert visible > .995 and supported > .995 and close > .995, (folder.name, door, info)


def rear_chrome(folder):
    """The VF 3 rear strip reflects the horizon, interrupted by two rolled edges."""
    from scipy.ndimage import binary_erosion

    v, n, f = next((v, n, f) for p, m, v, n, f, _ in far.rows(folder / "body.glb.bin")
                   if p == "body" and m == "chrome")
    faces = f[(v[f, 2] > 1.05).all(axis=1)]
    for side in (-1, 1):
        x = np.sort(side * np.arange(135, 645) * .001)
        y = np.arange(732, 1035) * .001
        rays = reflected(v, faces, n, x, y, axis=2)
        # Discard a 6 mm border, then compare each reflection to the mean
        # one millimetre either side. Leave room for the curved ends.
        core = binary_erosion(np.isfinite(rays).all(2), iterations=6)[:, 1:-1]
        average = shapes.nrm(rays[:, :-2] + rays[:, 2:])
        dots = (average * rays[:, 1:-1]).sum(2)[core]
        angles = np.degrees(np.arccos(dots.clip(-1., 1.)))
        assert len(dots) > 8000 and np.percentile(angles, 99) < .1


def mirror_signals(folder):
    """Visible area of the VF 6 mirror repeaters from in front, diagonally and alongside."""
    rows = list(far.rows(folder / "body.glb.bin"))
    x = np.arange(-185, 186) * .001
    y = np.arange(-35, 50) * .001
    for side, lamp in ((1, "turn-fr"), (-1, "turn-fl")):
        signal, cover = [], []
        for part, m, v, _, f, _ in rows:
            if part != "body":
                continue
            q = v * [side, 1., 1.] - [.925, 1.15, -.60]
            near = (abs(q) < [.14, .09, .17]).all(1)
            local = f[near[f].all(1)]
            (signal if m == lamp else cover).append(q[local[:, ::side]])
        for yaw, minimum in ((0, 1250), (35, 1550), (90, 875)):
            a, h = np.radians([yaw, 6 if yaw else 0])
            across = [-np.cos(a), 0., -np.sin(a)]
            eye = [np.sin(a) * np.cos(h), np.sin(h), -np.cos(a) * np.cos(h)]
            frame = np.column_stack((across, np.cross(eye, across), eye))

            def project(meshes):
                t = np.vstack(meshes) @ frame
                front = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])[:, 2] > 0.
                pts = t[front].reshape(-1, 3)
                return depth(pts, np.arange(len(pts)).reshape(-1, 3), x, y, axis=2)

            light = project(signal)
            back = project(cover)
            visible = light > back
            # One sample per square millimetre. A detached lens can
            # be bright even though its foot stands clear of the cap.
            assert visible.sum() >= minimum, (lamp, yaw, visible.sum())
            gap = light[visible] - back[visible]
            assert np.median(gap) < .012 and np.mean(gap < .025) > .80


def mirror_caps(folder):
    """The 142 mm VF 3 mirror. Cull the back faces as the game does."""
    turn = np.radians(16)
    s, c = np.sin(turn), np.cos(turn)
    frame = np.array([[s, 0., c], [0., 1., 0.], [-c, 0., s]])
    found = set()
    for part, finish, v, _, f, _ in far.rows(folder / "body.glb.bin"):
        if not part.startswith("door-f") or finish != "trim":
            continue
        sign = 1 if part == "door-fr" else -1
        q = (v * [sign, 1, 1] - [.816, 1.159, -.412]) @ frame
        direction = np.cross(q[f[:, 1]] - q[f[:, 0]], q[f[:, 2]] - q[f[:, 0]])[:, 2]
        front = f[sign * direction > 0]
        x, y = np.arange(-10, 11) * .001, np.arange(-42, 43) * .001
        # If the outer cap faces in, the first hit is 142 mm too far away.
        np.testing.assert_allclose(depth(q, front, x, y, axis=2), .071, atol=.001)
        found.add(part)
    assert found == {"door-fl", "door-fr"}


def front_liners(folder):
    """The VF 6 front moulding narrows into the bumper.

    Look from the side on a 2 mm grid around the lip. A lining through
    the trim at this turn leaves a dark triangle in the baked shade.
    """
    rows = list(far.rows(folder / "body.glb.bin"))
    y = np.arange(.296, .727, .002)
    z = np.arange(-1.840, -1.639, .002)
    radius = np.hypot(y - .345, z[:, None] + 1.375)
    for hand in (-1, 1):
        outer = {}
        for part, finish, v, _, f, _ in rows:
            if part != "body" or finish not in ("trim", "within"):
                continue
            value = depth(v, f, y, z, axis=0, sign=hand)
            outer[finish] = np.maximum(value, outer.get(finish, -np.inf))
        trim, liner = outer["trim"], outer["within"]
        sample = (.446 < radius) & (radius < .453) & (trim > .78) & (liner > .71)
        assert sample.sum() > 550, f"VF 6 front lining missing on side {hand}"
        clearance = np.min(trim[sample] - liner[sample])
        print(f"VF 6 lip over lining {hand} {clearance * 1000:.1f} mm")
        assert clearance > .003, "VF 6 lining through front moulding"


def quarter_seam(folder):
    """Check the projected VF 6 rear door gap and the shadows from its rolled edges."""
    panels, light = [], []
    for part, finish, v, _, f, seen in far.rows(folder / "body.glb.bin"):
        if part != "body" or finish not in ("black", "within"):
            continue
        x, y, z = v.T
        near = (abs(x) > .57) & (y > 1.15) & (y < 1.49) & (z > .85) & (z < 1.4)
        local = f[near[f].any(1)]
        panels.append(v[local])
        light.append(seen[local])
    tri = np.concatenate(panels).astype(float)
    shade = np.concatenate(light)
    y = np.arange(1262, 1379, 2) * .001
    z = np.arange(-18, 18, .25) * .001
    for side in (-1, 1):
        # Follow the slope of the shut line. Sample the front-facing skin only.
        local = (side * tri[:, :, 0] > .57).any(1)
        view = tri[local].copy()
        view[:, :, 2] -= 1.084 - 1.045 * (view[:, :, 1] - 1.346)
        for angle in (0, -35, 35):
            q = view.copy()
            q[:, :, 2] -= np.tan(np.radians(angle)) * (side * q[:, :, 0] - .663 + .40 * (q[:, :, 1] - 1.346))
            a, b, c = q.transpose(1, 0, 2)
            front = side * np.cross(b - a, c - a)[:, 0] > 0
            v = q[front].reshape(-1, 3)
            f = np.arange(len(v)).reshape(-1, 3)
            colour = np.repeat(shade[local][front].reshape(-1, 1), 3, axis=1)
            seen = visibility._raster(v, f, y, z, 0, side, colour)[:, :, 0]
            assert np.isfinite(seen).all(), "VF 6 daylight through rear door edge"
            if angle == 0:
                # A pair of nearly coincident edges used to cast two 13 mm dark wedges.
                dark = seen < .44
                width = dark.sum(0) * .25
                assert ((width > 1.25) & (width < 4.75)).all(), "VF 6 shadow at rear door edge"
                assert ((~dark[:-1] & dark[1:]).sum(0) == 1).all(), "VF 6 doubled rear door edge"


def rails(folder):
    """Check the upper face of the VF 9 rails and their 23 mm section."""
    for part, finish, v, _, f, _ in far.rows(folder / "body.glb.bin"):
        if part != "body" or finish != "black":
            continue
        direction = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])[:, 1]
        z = np.linspace(.15, .58, 9)
        for side in (-1, 1):
            x = side * .634 + np.linspace(-.004, .004, 5)
            upper = depth(v, f[direction > 0], x, z, axis=1)
            lower = depth(v, f[direction < 0], x, z, axis=1)
            np.testing.assert_allclose(upper - lower, .023, atol=.004)
        return
    raise AssertionError("VF 9 rails missing")


def closed_volume(tri, name):
    """Each shared edge occurs once each way, including across material changes."""
    _, ids = np.unique(np.round(tri.reshape(-1, 3), 6), axis=0, return_inverse=True)
    f = ids.reshape(-1, 3)
    edges = np.column_stack([f.ravel(), np.roll(f, -1, axis=1).ravel()])
    forward, count = np.unique(edges, axis=0, return_counts=True)
    backward = np.unique(edges[:, ::-1], axis=0)
    assert np.array_equal(forward, backward) and (count == 1).all(), f"{name} seam"
    a, b, c = tri.transpose(1, 0, 2)
    return np.sum(np.cross(b - a, c - a) * a) / 6


def tailgate(folder):
    """The rear plate step turns into its floor, the antenna through the roof."""
    for part, finish, v, n, f, _ in far.rows(folder / "body.glb.bin"):
        if part != "body" or finish != "paint":
            continue
        x, y, z = v.T
        ledge = (abs(x) < .112) & (y > .905) & (y < .930) & (z > 2.50) & (n[:, 1] < -.60)
        assert ledge.any() and 2.566 < z[ledge].min() < 2.573 and z[ledge].max() > 2.603, "VF 9 plate return"

        # Isolate the fin from nearby roof panels using the connected piece at its crest.
        band = (abs(x) < .035) & (y > 1.61) & (z > 1.89) & (z < 2.10)
        tri = v[f[band[f].all(1)]]
        pts, ids = np.unique(tri.reshape(-1, 3), axis=0, return_inverse=True)
        faces = ids.reshape(-1, 3)
        live = pts[:, 1] > 1.690
        assert live.any(), "VF 9 antenna missing"
        while True:
            hit = live[faces].any(1)
            if live[faces[hit]].all():
                break
            live[faces[hit]] = True
        fin = tri[hit]
        volume = closed_volume(fin, "VF 9 antenna")
        assert .000195 < volume < .000208 and fin[:, :, 1].min() < 1.624, "VF 9 antenna base"
        return
    raise AssertionError("VF 9 rear paint missing")


def running_boards(folder):
    """Check both caps, the inner wall and all three visible faces of each step."""
    steps = []
    for part, finish, v, _, f, _ in far.rows(folder / "body.glb.bin"):
        if part != "body" or finish not in ("trim", "paint", "within"):
            continue
        x, y, z = v.T
        on_step = (abs(x) > .855) & (y > .244) & (y < .297) & (z > -1.0001) & (z < 1.0801)
        tri = v[f[on_step[f].all(1)]]
        # The bracket behind the step has a separate, level foot at 245.5 mm.
        steps.append(tri[(abs(tri[:, :, 1] - .2455) > 1e-5).any(1)].astype(float))
    both = np.concatenate(steps)
    for side in (-1, 1):
        tri = both[(side * both[:, :, 0] > .855).all(1)]
        volume = closed_volume(tri, "VF 9 running board")
        assert .011 < volume < .0112, f"VF 9 running board volume {volume}"


def reversing_lights(folder):
    """Check the small bright strip on each side against its original 1,704 mm²."""
    for part, finish, v, _, f, _ in far.rows(folder / "body.glb.bin"):
        if part != "body" or finish != "reverse":
            continue
        y = np.arange(1080, 1130, .25) * .001
        for side in (-1, 1):
            x = side * .530 + np.arange(-90, 90, .25) * .001
            grid = facing_depth(v[f], x, y)
            area = np.count_nonzero(grid > 2.50) * .25 ** 2
            assert abs(area - 1704) < 10, f"VF 9 reversing light {side} measures {area} mm²"
        return
    raise AssertionError("VF 9 reversing lights missing")


def parked_wipers(folder):
    """The VF 9's parked blades should follow the glass all the way across."""
    surfaces = {}
    for part, finish, v, _, f, _ in far.rows(folder / "body.glb.bin"):
        if part != "body" or finish not in ("trim", "windscreen"):
            continue
        tri = v[f]
        low = (tri[:, :, 1].max(1) > 1.135) & (tri[:, :, 2].min(1) < -.97)
        surfaces[finish] = tri[low]
    z = np.arange(-1325, -970) * .001
    for left, right in ((-640, -24), (64, 600)):
        x = np.arange(left, right + 1, 4) * .001
        glass = facing_depth(surfaces["windscreen"], x, z, axis=1)
        arm = facing_depth(surfaces["trim"], x, z, axis=1)
        visible = (glass > 1.17) & (arm > glass)
        width = visible.sum(0)
        assert ((width >= 7) & (width <= 32)).all(), "VF 9 wiper interrupted or too wide"
        height = np.zeros_like(arm)
        height[visible] = arm[visible] - glass[visible]
        top = height.max(0)
        assert ((top > .012) & (top < .030)).all(), "VF 9 wiper lift"


def windows(folder):
    """Check the frame of the VF 9 and the junction under the rear spoiler."""
    body = []
    canopy = []
    edges = {"paint": set(), "black": set()}
    for part, finish, v, _, f, _ in far.rows(folder / "body.glb.bin"):
        if part != "body":
            continue
        tri = v[f]
        high = (v[:, 1] > 1.12) & (v[:, 2] > -.84) & (v[:, 2] < 2.12)
        canopy.append(tri[high[f].any(1)])
        live = (tri[:, :, 1].max(1) > 1.10) & (tri[:, :, 2].max(1) > 1.70)
        body.append(tri[live])
        if finish in edges:
            # The lower lip of the spoiler joins a black underside. Look
            # for the same directed edges in opposite orders after packing.
            strip = tri[live & (tri[:, :, 2].max(1) > 2.31)]
            for a, b in ((0, 1), (1, 2), (2, 0)):
                pair = strip[:, [a, b]]
                _, y, z = pair.mean(1).T
                band = (y > 1.51) & (y < 1.532) & (z > 2.31)
                for start, end in pair[band]:
                    edges[finish].add((tuple(start), tuple(end)))
    shared = edges["paint"] & {(end, start) for start, end in edges["black"]}
    loose = {start for start, _ in shared} ^ {end for _, end in shared}
    # Only the ends of this 1.1 m section should be free.
    assert len(loose) == 2 and np.ptp([p[0] for p in loose]) > 1.08, "VF 9 spoiler lip"
    top = np.concatenate(canopy)
    for side in (top, top[:, ::-1] * [-1, 1, 1]):
        check_canopy(side[side[:, :, 0].max(1) > -.015])
    rear = np.concatenate(body)
    for side in (rear, rear[:, ::-1] * [-1, 1, 1]):
        rim = side[side[:, :, 0].max(1) > .4] - [.700, 1.390, 2.150]
        check_corner(rim)


def front_lip(folder):
    """No view through the lower intake to a front wheel, including from above."""
    shell = []
    for part, _, v, _, f, _ in far.rows(folder / "body.glb.bin"):
        if part == "body":
            near = (v[:, 2] < -1.90) & (v[:, 1] < .68)
            shell.append(v[f[near[f].any(axis=1)]])
    x, y, z = np.concatenate(shell).transpose(2, 0, 1)
    across = np.arange(250, 831, 3) * .001
    across = np.r_[-across[::-1], across]
    height = np.arange(196, 431) * .001
    for degrees in (8, 0, -20, -35):
        c, s = np.cos(np.radians(degrees)), np.sin(np.radians(degrees))
        h = .30 + c * (y - .30) - s * (z + 2.35)
        distance = -s * (y - .30) - c * (z + 2.35)
        # We flipped Z to look into the nose. Restore the face winding.
        view = np.stack([x, h, distance], axis=-1)[:, ::-1]
        cover = np.isfinite(facing_depth(view, across, height))
        above = np.maximum.accumulate(cover[::-1], axis=0)[::-1]
        below = np.maximum.accumulate(cover, axis=0)
        assert not (above & ~cover & below).any(), f"VF 9 intake at {degrees} degrees"


def upper_posts(folder):
    """The pillar continues to the outside of the roof gutter, viewed from either side."""
    pieces = []
    for part, _, v, _, f, _ in far.rows(folder / "body.glb.bin"):
        if part not in ("body", "door-fl", "door-fr"):
            continue
        near = (abs(abs(v[:, 0]) - .55) < .12) & (v[:, 1] > 1.27) & (abs(v[:, 2] + .39) < .14)
        pieces.append(v[f[near[f].any(axis=1)]])
    trim = np.concatenate(pieces)
    for side in (trim, trim[:, ::-1] * [-1, 1, 1]):
        corner = side[side[:, :, 0].min(1) > .35] - [.550, 1.415, -.388]
        for degrees in (0, 35):
            c, s = np.cos(np.radians(degrees)), np.sin(np.radians(degrees))
            view = corner @ np.array([[c, s, 0.], [-s, c, 0.], [0., 0., 1.]])
            hit = facing_depth(view, np.arange(-16, 8, .5) * .001, np.arange(-23, 35) * .001, axis=1)
            assert (hit > -.06).all(), f"VF 5 roof corner at {degrees} degrees"


def roof_header(folder):
    """The junction is at the outer ceramic edge, beyond the transparent opening."""
    pieces = []
    for part, _, v, _, f, _ in far.rows(folder / "body.glb.bin"):
        if part == "body":
            near = (v[:, 1] > 1.40) & (v[:, 2] > -.83) & (v[:, 2] < -.20)
            pieces.append(v[f[near[f].any(axis=1)]])
    tri = np.concatenate(pieces)
    # Fourth-order fit to the 81 surveyed stations, within 0.45 mm in Z.
    x = np.linspace(-.625, .625, 161)
    z = -.63133 + .50337 * x**2 + .21453 * x**4
    y = np.interp(abs(x), [0., .18, .35, .52, .625], [1.590, 1.591, 1.592, 1.593, 1.594])
    for degrees in (0, 30, 55, 70):
        c, s = np.cos(np.radians(degrees)), np.sin(np.radians(degrees))
        at = y * s + z * c
        along = np.arange(at.min() - .014, at.max() + .014, .0005)
        view = tri @ np.array([[1., 0., 0.], [0., c, s], [0., -s, c]])
        surface = facing_depth(view, x, along, axis=1)
        deep = (y * c - z * s - surface) > .10
        assert not (deep & (abs(along[:, None] - at) < .014)).any(), f"VF 9 header at {degrees} degrees"


def facing_depth(tri, across, along, axis=2):
    # The opposite door cannot stop a strip of sky shining through a gap.
    front = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])[:, axis] > 0
    pos = tri[front].reshape(-1, 3)
    return depth(pos, np.arange(len(pos)).reshape(-1, 3), across, along, axis=axis)


# Lateral centre in metres, height range and longitudinal bounds in mm.
SILLS = {
    3: (.735, 234, 260, 260, 596),
    5: (.780, 232, 302, -870, 840),
    8: (.862, 241, 288, 972, 1028),
    9: (.900, 285, 325, -980, 1060),
}


def sill(folder, number):
    """Look for daylight between the visible sill and the floor from either side."""
    low = []
    for part, finish, v, _, f, _ in far.rows(folder / "body.glb.bin"):
        if part != "body" or finish not in ("paint", "liner", "trim", "gap", "seam", "within"):
            continue
        tri = v[f]
        zone = (tri[:, :, 1].min(1) < .36) & (tri[:, :, 1].max(1) > .20)
        low.append(tri[zone])
    lower = np.concatenate(low)
    centre, lo, hi, front, back = SILLS[number]
    y = np.arange(lo, hi, 2) * .001
    z = np.arange(front, back + 1, 4) * .001
    for side in (lower, lower[:, ::-1] * [-1, 1, 1]):
        panel = side[side[:, :, 0].max(1) > .65] - [centre, 0., 0.]
        for angle in (0, 6, 12):
            c, s = np.cos(np.radians(angle)), np.sin(np.radians(angle))
            tilted = panel @ [[c, -s, 0.], [s, c, 0.], [0., 0., 1.]]
            level = facing_depth(tilted, y, z, axis=0)
            assert (level > -.03).all(), f"VF {number} open sill at {angle} degrees"


def check_canopy(tri):
    """Inspect the side, the roof and a pair of seams at more oblique angles."""
    side = facing_depth(tri, np.arange(1224, 1573, 2) * .001, np.arange(-220, 1779, 2) * .001, axis=0)
    assert (side > .50).all(), "VF 9 side window seam"
    roof = facing_depth(tri, np.arange(12, 556, 2) * .001, np.arange(-413, 1856, 2) * .001, axis=1)
    assert (roof > 1.50).all(), "VF 9 roof panel seam"
    # The painted tower behind the rear door and the top of its window.
    for centre, angle, tilt in [([.811, 1.31, 1.366], 28, -5), ([.669, 1.543, 1.224], 54, -15)]:
        for azimuth in (-angle, angle):
            a, b = np.radians([azimuth, tilt])
            eye = np.array([np.cos(a) * np.cos(b), np.sin(b), np.sin(a) * np.cos(b)])
            right = np.array([np.sin(a), 0., -np.cos(a)])
            view = (tri - centre) @ np.stack([right, np.cross(eye, right), eye], 1)
            hit = facing_depth(view, np.arange(-40, 41) * .001, np.arange(-50, 51) * .001)
            assert (hit > -.14).all(), f"VF 9 rear frame gap at {azimuth} degrees"


def check_corner(rim):
    """Probe fifteen 20 mm patches per side, at half-millimetre intervals.

    Distances in mm across and up from the corner in each view.
    """
    for angle, tilt, h, v in [(0, 0, -12, -156), (16, 0, -79, -152), (35, 0, -149, -155),
                              (50, 10, -177, -168), (85, 5, 34, -150), (-24, 8, 80, -172),
                              (65, -10, 28, 148), (70, -10, 28, 148), (72, -10, 28, 148),
                              (5, 12, -93, 188), (-5, 12, -116, 185), (-10, 0, 41, -186),
                              (-5, -12, 18, -127), (0, -12, -6, -123), (70, -12, 215, 133),
                              (-25, -12, 122, -147)]:
        x, y = np.radians([angle, tilt])
        eye = np.array([np.sin(x) * np.cos(y), np.sin(y), np.cos(x) * np.cos(y)])
        across = np.array([np.cos(x), 0, -np.sin(x)])
        tri = rim @ np.stack([across, np.cross(eye, across), eye], 1)
        # Also sample the narrow slit above the lamp at an eighth of a mm.
        uv = np.arange(-4, 4.01, .125) if angle == -25 else np.arange(-10, 10.1, .5)
        hit = facing_depth(tri, (h + uv) * .001, (v + uv) * .001)
        seen = hit > -.25
        if angle == -24:
            # The silhouette crosses this patch. Air outside it is expected.
            from scipy.ndimage import binary_fill_holes
            assert seen[20, 20] and np.array_equal(seen, binary_fill_holes(seen)), "VF 9 corner leak"
        else:
            assert seen.all(), f"VF 9 rear window leak at {angle} degrees"


def track(folder, width):
    # Both sizes use the axle positions in the VF 5 sheet.
    wheel, sheet, _ = far.folder(folder)
    tyres = set()
    for part, material, v, _, _, _ in wheel:
        if material != "rubber" or not part.startswith("wheel-"):
            continue
        pivot = sheet["parts"][part]["pivot"]
        edge = (v[:, 0] - pivot[0]) * 1000
        np.testing.assert_allclose([edge.min(), edge.max()], [-width / 2, width / 2], atol=.5)
        tyres.add(part)
    assert tyres == {"wheel-fl", "wheel-fr", "wheel-rl", "wheel-rr"}


def covers(folder):
    """Herio's four slots stay open when seen from outside each wheel."""
    wheel, sheet, _ = far.folder(folder)
    angles = np.radians(np.arange(360))
    radial = np.array([np.cos(angles), np.sin(angles)])
    yz = np.arange(-220, 221) * .001
    checked = set()
    for part, material, v, _, f, _ in wheel:
        if material != "cover":
            continue
        pivot = np.asarray(sheet["parts"][part]["pivot"])
        sign = int(np.sign(pivot[0]))
        front = depth(v - pivot, f, yz, yz, axis=0, sign=sign)
        for radius in (90, 135, 150, 165, 193):
            x, y = 220 + np.rint(radius * radial).astype(int)
            slot = ~np.isfinite(front[y, x])
            if radius in (90, 193):
                assert not slot.any(), f"Herio {part} split blade"
                assert .007 < np.ptp(front[y, x]) < .014, f"Herio {part} blade relief"
            else:
                assert np.count_nonzero(slot & ~np.roll(slot, 1)) == 4, f"Herio {part} slots"
                assert 112 < slot.sum() < 143, f"Herio {part} vent width"
        checked.add(part)
    assert checked == {"wheel-fl", "wheel-fr", "wheel-rl", "wheel-rr"}


def assets(cars):
    # The paint shader fades the cut over a 15 mm band.
    gap_mm = {3: 3.8, 5: 3.6, 6: 4., 8: 3.8, 9: 4.5}
    for number, fields in FIELDS.items():
        folder = cars / f"vinfast_vf{number}"
        sheet = json.loads((folder / "sheet.json").read_text())
        reflections(folder, number, fields)
        wheel_openings(folder)
        mirror_glass(folder)
        finish = sheet["finishes"]
        assert 0 < finish["paint"]["coat_roughness"] < finish["paint"]["rough"]
        assert abs(finish["paint"]["gap"] * 15 - gap_mm[number]) < .01
        assert 0 < finish["windscreen"]["outside_specular"] < 1
        if number in (3, 5, 8):
            daylight(sheet, number)
            mirror_sight(folder)
        if number in SILLS:
            sill(folder, number)
    assert json.loads((cars / "vinfast_herio/sheet.json").read_text())["base"] == "vinfast_vf5"
    upper_posts(cars / "vinfast_vf5")
    track(cars / "vinfast_vf5", 205)
    track(cars / "vinfast_herio", 195)
    covers(cars / "vinfast_herio")
    mirror_sight(cars / "vinfast_herio")
    wheel_openings(cars / "vinfast_herio")
    mirror_caps(cars / "vinfast_vf3")
    rear_chrome(cars / "vinfast_vf3")
    mirror_signals(cars / "vinfast_vf6")
    front_liners(cars / "vinfast_vf6")
    quarter_seam(cars / "vinfast_vf6")
    front_lip(cars / "vinfast_vf9")
    roof_header(cars / "vinfast_vf9")
    rails(cars / "vinfast_vf9")
    running_boards(cars / "vinfast_vf9")
    tailgate(cars / "vinfast_vf9")
    reversing_lights(cars / "vinfast_vf9")
    parked_wipers(cars / "vinfast_vf9")
    windows(cars / "vinfast_vf9")


if __name__ == "__main__":
    recipe()
    targets()
    transfer()
    occlusion()
    paint_samples()
    pocket()
    bent_glass()
    ridge()
    mirror_fit()
    mirror_view()
    loaded_tyre()
    turning_tyre()
    assets(Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "assets/cars")
