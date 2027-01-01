"""Exercise the surface and reduction helpers without pictures or Blender."""

from pathlib import Path
import sys

import numpy as np
from scipy.interpolate import CubicSpline

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(ROOT / "recipes/cars/vinfast_minio"))
sys.path.insert(0, str(ROOT / "recipes/cars/hyundai_grand_i10"))
import overhang
import traffic as i10
from vehicles import common_cars as cars, far, shapes, wheels, wrap
from vehicles.outside import Heap, arch, mirror, mirror_head, mirror_panels
from vehicles.relief import Relief


def volume(mesh):
    v, _, f = mesh
    a, b, c = (v[f] - v.mean(axis=0)).transpose(1, 0, 2)
    return np.sum(a * np.cross(b, c)) / 6.


def tubes():
    # A side and its normals can agree while both face into the solid.
    # Test the direction from the path as well as the end of each cap.
    path = np.array([[.6, .1, .7], [.7, .15, .65], [.8, .2, .6]])
    section = shapes.oval(.015, .009, 20)
    tangent = path[-1] - path[0]
    for ring in (section, section[::-1]):
        stations = np.array([1., .9, .7])[:, None, None] * ring
        previous, _, caps = shapes.tube(path, stations)
        v, n, f = shapes.tube(path, stations, outward=True)
        assert np.array_equal(v, previous), "Section indices changed"
        outside = len(path) * len(ring)
        radial = v[:outside] - np.repeat(path, len(ring), axis=0)
        assert (np.sum(n[:outside] * radial, axis=1) > 0.).all(), "Inward tube normals"
        a, b, c = v[f].transpose(1, 0, 2)
        g = np.cross(b - a, c - a)
        assert (np.sum(g * n[f].mean(axis=1), axis=1) > 0.).all(), "Reversed triangle"
        count = len(ring)
        assert np.array_equal(f[-2 * count:], caps[-2 * count:]), "Cap order changed"
        assert (g[-2 * count:-count] @ tangent < 0.).all(), "Inward start cap"
        assert (g[-count:] @ tangent > 0.).all(), "Inward end cap"

        angle = np.arange(32) * np.pi / 16
        loop = np.c_[np.cos(angle), np.zeros(32), np.sin(angle)]
        assert volume(shapes.tube(loop, ring, closed=True, outward=True)) > 0.
    with np.testing.assert_raises(ValueError):
        shapes.tube(path, [section, section, section[::-1]], outward=True)

    heap = Heap()
    mirror(heap, "door-fr", (1., 1., .2), foot=(.78, .91, .16))
    for part in ("door-fr", "door-fl"):
        assert volume(heap[part, "trim"][-1]) > 0., "Inward mirror arm"


def housings():
    # Test clockwise and counterclockwise sections. Every edge must meet
    # another face going in the opposite direction, including both caps.
    t = np.arange(24) * np.pi / 12.
    sections = np.stack([np.c_[np.full(len(t), x), .07 * np.cos(t), .04 * np.sin(t)]
                         for x in (-.08, 0., .08)])
    for rings in (sections, sections[:, ::-1]):
        v, n, f = mirror_head(rings)
        edges = np.vstack([f[:, [i, (i + 1) % 3]] for i in range(3)])
        assert len(np.unique(edges, axis=0)) == len(edges)
        assert set(map(tuple, edges)) == set(map(tuple, edges[:, ::-1]))
        assert np.array_equal(v[24:96], rings.reshape(-1, 3))
        assert np.allclose(n[-2:], [[-1., 0., 0.], [1., 0., 0.]])
        a, b, c = v[f].transpose(1, 0, 2)
        assert (np.sum(np.cross(b - a, c - a) * n[f].mean(1), axis=1) > 0.).all()
        assert volume((v, n, f)) > 0.

        # An oblique material join adds vertices along the original edges.
        # Preserve volume, keep the cut level and share every seam position.
        upper, lower = mirror_panels(rings, -.014, slope=-.10)
        points, directions, top = upper
        assert lower[0] is points and lower[1] is directions
        assert np.array_equal(points[:len(v)], v)
        assert np.array_equal(directions[:len(n)], n)
        assert np.isclose(volume(upper) + volume(lower), volume((v, n, f)), rtol=1.e-10, atol=1.e-14)
        distance = points[:, 1] + .014 + .10 * points[:, 0]
        assert distance[top].min() >= -.00012 and distance[lower[2]].max() <= .00012
        shared = np.intersect1d(top, lower[2])
        assert len(shared) >= 8 and abs(distance[shared]).max() <= .00012
        with np.testing.assert_raises(ValueError):
            mirror_panels(rings, 1.)

    # An already pinched end must not gain zero-area triangles.
    sections[0] = [-.08, 0., 0.]
    v, _, f = mirror_head(sections)
    a, b, c = v[f].transpose(1, 0, 2)
    assert np.min(np.linalg.norm(np.cross(b - a, c - a), axis=1)) > 1.e-12


def repeaters():
    from common_cars import lens_fit

    # Two surfaces on the same ray. The nearer one is the housing.
    v = np.array([[-.15, -.03, -.10], [.15, -.03, -.10],
                  [.15, .03, -.10], [-.15, .03, -.10]])
    f = np.array([[0, 1, 2], [2, 3, 0]])
    rear = (v * 2., None, f)
    centre = np.zeros(3)
    line = [[-.04, 0., -.08], [0., 0., -.15], [.04, 0., -.08]]
    ring = shapes.oval(.004, .007, 12)
    for cover, section in ((f, ring), (f[:, ::-1], ring[::-1])):
        walls = [rear, (v, None, cover)]
        lens = cars.repeater(walls, centre, line, section)
        assert volume(lens) > 0.
        p, n, faces = lens
        stations = p[:3 * len(section)].reshape(3, -1, 3).mean(axis=1)
        assert np.allclose(stations, [[-.05, 0., -.1], [0., 0., -.1], [.05, 0., -.1]])
        outer = cars.repeater(walls, centre, line, section, outermost=True)[0]
        assert np.allclose(outer[:3 * len(section)].reshape(3, -1, 3).mean(axis=1), 2. * stations)
        axes = np.array(line) * [1., 0., 0.]
        local = cars.repeater(walls, axes, line, section)[0]
        positions = local[:3 * len(section)].reshape(3, -1, 3).mean(axis=1)
        assert np.allclose(positions, axes - [0., 0., .1])
        with np.testing.assert_raises(ValueError):
            cars.repeater(walls, axes[:2], line, section)
        for shift, failed in ((0., None), (.01, 0), (-.01, 1)):
            fit = lens_fit(np.vstack([v, p + [0., 0., shift]]), cover, faces + len(v), centre)
            if failed is None:
                assert fit.min() > 3.
            else:
                assert fit[:, failed].max() < 0., "Missed broken lens fit"
        lens_fit(np.vstack([v, p]), cover, faces + len(v), centre, n[faces])
        broken = n[faces].copy()
        broken[p[faces, 0].mean(axis=1) > 0.] = [1., 0., -1.]
        with np.testing.assert_raises_regex(AssertionError, "Broken mirror lens highlight"):
            lens_fit(np.vstack([v, p]), cover, faces + len(v), centre, broken)
    for bad in ([[0., 0., 0.], line[1]], [[0., 0., .08], line[1]], line[:1]):
        with np.testing.assert_raises(ValueError):
            cars.repeater(walls, centre, bad, ring)


def mirrors():
    from common_cars import glass_support

    v = np.array([[-.06, -.04, 0.], [.06, -.04, 0.], [.06, .04, 0.], [-.06, .04, 0.]])
    support = v[[[0, 1, 2], [2, 3, 0]]]
    pane = support + [0., 0., .0025]
    assert glass_support(pane, support) == (1., 1., 1.)
    assert glass_support(pane[:, ::-1], support)[0] == 0., "Accepted reversed glass"
    assert glass_support(pane, support + [0., 0., .01])[0] == 0., "Glass inside the cover"
    assert glass_support(pane, support + [.20, 0., 0.])[1] == 0., "No surface behind glass"
    assert glass_support(pane, support - [0., 0., .04])[2] == 0., "Floating glass"


def lamp_priority():
    # A headlight and indicator occupy equally small patches beside a large panel.
    v = np.array([[0., 0., 0.], [.01, 0., 0.], [0., .01, 0.]])
    f = np.tile([[0, 1, 2]], (3, 1))
    names = ["head", "signal", "panel"]
    sheet = {"finishes": {m: {"kind": "trim" if m == "panel" else "lamp"} for m in names}}
    skin = v, None, f, np.arange(3), [None] * 5 + [names], None
    normal, shine = far.worth(skin, sheet, 6, .5)
    kept, gloss = far.worth(skin, sheet, 6, .5, priority_lamps=["head", "head"])
    np.testing.assert_array_equal(normal * [2., 1., 1.], kept)
    np.testing.assert_array_equal(shine, gloss)
    for bad in ("panel", "unknown"):
        with np.testing.assert_raises(ValueError):
            far.worth(skin, sheet, 6, .5, priority_lamps=[bad])


def lamp_apertures():
    """A single close lens, an attached rim and the same lens partly hidden."""
    from vehicles import common_cars_lenses as lenses

    sheet = {"finishes": {"turn-fl": {"kind": "lamp"}, "trim": {"kind": "trim"}}}
    sheet["finishes"]["brake"] = {"kind": "lamp"}
    name = "turn-fl"
    q = np.array([[.33, .31, -1.], [.35, .35, -1.], [.37, .31, -1.]])
    bright = q.mean(0) + 1.2 * (q - q.mean(0))
    rim = np.array([q[1], q[0], [.28, .35, -1.]])

    def make(v, group="far", look=name):
        return group, look, np.asarray(v).copy(), None, np.array([[0, 1, 2]])

    for sign in (1, -1):
        side = np.array([sign, 1., sign])
        source = [make(bright * side, "body")]
        rows = [make(q * side), make(rim * side, look="trim")]
        out = lenses.fit(rows, source, sheet, (name,))
        for a, b in zip(rows, out):
            assert a[:2] == b[:2] and a[4] is b[4]
        assert not np.array_equal(out[0][2], rows[0][2]), "Lost the light"
        assert np.array_equal(rows[0][2], q * side)
        assert np.allclose(out[0][2].mean(0), rows[0][2].mean(0)), "Moved a lamp"
        assert np.array_equal(out[0][2][[1, 0]], out[1][2][:2]), "Opened a seam"
        assert np.max(np.linalg.norm(out[0][2] - rows[0][2], axis=1)) <= .005701
        area = lenses.aperture(out, sheet, name, sign, -sign)
        wanted = lenses.aperture(source, sheet, name, sign, -sign)
        assert abs(1. - area / wanted) < .05
        for yaw in (-35., 35.):
            tilted = lenses.aperture(source, sheet, name, sign, -sign, yaw)
            assert abs(tilted / wanted - np.cos(np.radians(yaw))) < .03
        blocked = make((bright - [0., 0., .01]) * side, "body", "trim")
        hidden = make((bright - [0., 0., .01]) * side, "far", "trim")
        small = [make(.9 * q * side, "body")]
        sharp = make(np.array([q[1], q[0], q[0] - [.00001, 0., 0.]]) * side, look="trim")
        wheel = make(rim * side, "wheel", "trim")
        brake = make(rim * side, look="brake")
        other = make((bright + [.04, 0., 0.]) * side)
        with np.testing.assert_raises(ValueError):
            lenses.fit(rows, source, sheet, "trim")
        with np.testing.assert_raises(ValueError):
            lenses.aperture(rows, sheet, name, 0, -sign)
        for test, close in ((rows, small), (rows, source + [blocked]), (rows + [wheel], source),
                            (rows + [other], source), (rows + [brake], source),
                            (rows + [sharp], source), (rows + [hidden], source), (rows, [])):
            same = lenses.fit(test, close, sheet, (name,))
            assert all(np.array_equal(a[2], b[2]) for a, b in zip(test, same))


def rear_apertures():
    from common_cars import rear_lights

    sheet = {"finishes": {"lens": {"kind": "glass", "lamp": True}}}

    def patch(name, x, y, z):
        vertices = np.array([[x + u, y + v, z] for u, v in
                             ((0., 0.), (.040, 0.), (.040, .020), (0., .020))])
        return "body", name, vertices, None, np.array([[0, 1, 2], [2, 3, 0]])

    rows = [patch(name, x, y, 1.8) for x in (-.52, .48)
            for name, y in (("brake", .86), ("tail", .80))]
    rows += [patch("lens", .48, .80, 1.81), patch("brake", -.02, 1.12, 1.82)]
    assert rear_lights(rows, sheet) == {"tail": [800, 800], "brake": [800, 800]}
    rows += [patch("surround", .48, .80, 1.81), patch("surround", -.54, .86, 1.81)]
    assert rear_lights(rows, sheet) == {"tail": [800, 0], "brake": [400, 800]}
    # Back faces do not cover a lit lens. A screen behind cannot block it.
    rows[-2] = (*rows[-2][:-1], rows[-2][-1][:, ::-1])
    rows[-1] = patch("surround", -.52, .86, 1.79)
    assert rear_lights(rows, sheet) == {"tail": [800, 800], "brake": [800, 800]}


def housing_joins():
    # The recipes divide one grid between a painted upper shell and a
    # lower trim. With the full source grid in each node, only triangles
    # decide which positions are actually in use.
    from scipy.spatial import cKDTree
    from vehicles import pack

    heap = Heap()
    mirror(heap, "door-fr", (1., 1., .2), cap="paint")
    shared = cars.mirror_seams(heap)
    assert set(shared) == {"paint", "trim"}
    assert np.array_equal(shared["paint"], shared["trim"])
    assert len(shared["paint"]) > 4
    fixed = {("caps" if finish == "paint" else "body", finish): []
             for _, finish in heap}
    for (_, finish), pieces in heap.items():
        fixed["caps" if finish == "paint" else "body", finish].extend(pieces)
    fixed_join = cars.mirror_seams(fixed)
    for finish in shared:
        assert sorted(map(tuple, fixed_join[finish])) == sorted(map(tuple, shared[finish]))
    assert abs(shared["paint"][:, 1] - (1. - .15 * .105)).max() <= .00012
    assert not cars.mirror_seams({k: v for k, v in heap.items() if k[1] != "mirror"})

    for part in ("door-fr", "door-fl"):
        panels = []
        for finish, error in (("paint", .0003), ("trim", .0008)):
            v, n, f = heap[part, finish][0]
            v = v.astype("f4")
            lock = cKDTree(shared[finish]).query(v)[0] < 1.e-5
            indices = pack.thin(v, n.astype("f4"), f.astype("u4"), np.ones(len(v)), error, lock=lock)
            panels.append(v[indices.reshape(-1, 3)])
        _, f = np.unique(np.vstack(panels).reshape(-1, 3), axis=0, return_inverse=True)
        f = f.reshape(-1, 3)
        e = np.vstack([f[:, [i, (i + 1) % 3]] for i in range(3)])
        _, counts = np.unique(np.sort(e, axis=1), axis=0, return_counts=True)
        assert np.all(counts == 2), "The finishes parted in the reducer"

    single = Heap()
    mirror(single, "door-fr", (1., 1., .2), cap="gloss", low="gloss")
    assert not cars.mirror_seams(single)
    for part in ("door-fr", "door-fl"):
        [(v, n, f)] = single[part, "gloss"]
        edges = np.vstack([f[:, [i, (i + 1) % 3]] for i in range(3)])
        assert len(np.unique(edges, axis=0)) == len(edges)
        assert set(map(tuple, edges)) == set(map(tuple, edges[:, ::-1]))


def pane(across_first):
    u, x = np.linspace(0., .9, 46), np.linspace(0., .68, 35)

    def axes(a, b):
        return (b, a) if across_first else (a, b)

    def base(a, b):
        length, width = axes(a, b)
        return np.c_[width, length * 0 + 1, length], np.tile([0., 1., 0.], (len(a), 1))

    field = Relief(base, *axes(u, x), away=(0., 0., 0.))
    length, width = axes(field.U, field.V)
    # Simulate a noisy estimate that caves in at the centre of the glass.
    field.h = -.04 * length * (.9 - length) - .15 * width**2
    field.grid()
    foot = field.eval(*axes(x * 0., x))
    header = field.eval(*axes(x * 0. + u[-1], x))
    pillar = field.eval(*axes(u, u * 0. + x[-1]))
    cars.screen(field, foot, header, pillar, curvature=.09, across_first=across_first)
    result = field.h.reshape(field.shape)
    if across_first:
        result = result.T
    assert result[len(u) // 2, 0] > .004, "Did not restore the outward crown"
    assert np.max(abs(CubicSpline(x, result, axis=1)(0., nu=1))) < 1e-8
    for line in foot, header, pillar:
        assert field.foot(line)[2].max() < .001, "Glass no longer meets the measured frame"

    # Test an asymmetric blade crossing the centre and following the new
    # glass. Its two rubber contact edges meet the pane even around the bow.
    heap = Heap()
    cars.wipers(heap, field, foot, ((-.46, .13),), inset=0., across_first=across_first)
    blade, spindle, saddle, arm = heap["body", "trim"]
    assert all(volume(m) > 0. for m in (blade, spindle, saddle, arm)), "Inward wiper"
    lip = blade[0][:250].reshape(25, 10, 3)[:, :2].mean(axis=1)
    lip[:, 0] = abs(lip[:, 0])
    assert field.foot(lip)[2].max() < .0001, "Wiper does not touch the pane"
    for mesh in (saddle, arm):
        points = mesh[0].copy()
        points[:, 0] = abs(points[:, 0])
        assert field.foot(points)[2].min() > .004, "Arm hits the glass"
    points = spindle[0].copy()
    points[:, 0] = abs(points[:, 0])
    u, v, _ = field.foot(points)
    height = ((points - field.eval(u, v)) * field.frame(u, v)[2]).sum(axis=1)
    assert height.min() < 0. and height.max() > .01, "Detached spindle"
    return result


def side_windows():
    from vehicles import common_cars_glass as glass, panels

    class Sheet:
        sym = []

        def back(self, points):
            return points.T

        def eval(self, y, z):
            return np.c_[.81 - .24*y**2 - .04*z**2, y, z]

        def frame(self, y, z):
            normal = np.c_[np.ones(len(y)), .48*y, .08*z]
            return None, None, normal / np.linalg.norm(normal, axis=1, keepdims=True)

    shape = Sheet()
    loop = np.array([[.0, .00], [.22, .04], [.23, .29], [.12, .30],
                     [.10, .36], [.02, .36]])
    v, n, f = panels.panel(shape, shape, loop, gap=0., cell=.032, step=.012, walls=[])
    keep, stop, rim = glass._rim(v, n, f)
    for hand in (-1, 1):
        scale = np.array([hand, 1., 1.])
        pieces = [(v * scale, n * scale, f[:, ::hand])]
        # The same material may serve the front or rear glass, too.
        screen = (v - [.8, 0., 0.], n, f)
        groups = {("door", "tint"): pieces, ("body", "tint"): [screen]}
        hold = {"tint": np.array([[.0, .9, -1.]])}
        if hand == 1:
            glass.side_panes(groups, hold, pitch=(.007, .018))
        else:
            glass.side_panes(groups, hold)
        a, b, c = pieces[0]
        size, end, wall = glass._rim(a, b, c)
        assert size == keep and end > stop and np.array_equal(wall - end, rim[:, ::hand] - stop)
        assert np.array_equal(a[end:], v[stop:] * scale), "Window shifted off its seal"
        assert np.array_equal(a[:keep], v[:keep] * scale)
        i, j, k = a[c].transpose(1, 0, 2)
        assert (np.sum(np.cross(j - i, k - i) * b[c].mean(axis=1), axis=1) > 0.).all()
        at = a[:end, 1:].T
        assert np.allclose(a[:end], shape.eval(*at) * scale, atol=1e-9)
        assert np.allclose(b[:end], shape.frame(*at)[2] * scale, atol=1e-9)
        assert np.array_equal(hold["tint"][:end], a[:end])
        assert np.array_equal(hold["tint"][end:], [[.0, .9, -1.]])
        assert groups["body", "tint"][0] is screen

    with np.testing.assert_raises(ValueError):
        glass.window(v, n, f, pitch=(.01, -.01))
    with np.testing.assert_raises(ValueError):
        glass.window(v, -n, f)
    with np.testing.assert_raises(ValueError):
        glass.window(v, n, f[:-1])
    damaged = v.copy()
    damaged[keep, 0] -= .040
    with np.testing.assert_raises(ValueError):
        glass.window(damaged, n, f)
    original = (v, n, f)
    group = [original, (damaged, n, f)]
    with np.testing.assert_raises(ValueError):
        glass.side_panes({("door", "tint"): group}, {})
    assert group[0] is original, "Replaced the first pane before checking the second"


def panel_join():
    def base(u, v):
        return np.c_[u, u * 0 + 1, v], np.tile([0., 1., 0.], (len(u), 1))

    z = np.linspace(.12, .88, 32)
    guide = np.c_[z * 0 + .5, z * 0 + 1., z]
    for height in (.012, -.008):
        grid = np.linspace(0., 1., 41)
        sheet = Relief(base, grid, grid, away=(0., 0., 0.))
        sheet.h[:] = height
        sheet.grid()
        cars.seat(sheet, guide, np.ones_like(z), np.ones_like(sheet.U), reach=(.08, .10))
        assert sheet.foot(guide)[2].max() < .002, "Unseated panel"
        assert np.max(abs(sheet.h[sheet.U == 0.] - height)) < 1e-7, "Moved a distant edge"


def bumper():
    z = np.linspace(-1.57, 1.57, 201)
    y, scale = overhang.profile(z)
    quiet = abs(z) <= 1.35
    assert np.array_equal(y[quiet], z[quiet]) and (scale[quiet] == 1.).all()
    assert np.all(np.diff(y) > 0.)
    numerical = (overhang.profile(z + 1e-6)[0] - overhang.profile(z - 1e-6)[0]) / 2e-6
    assert np.allclose(numerical, scale), "Normal transform disagrees with bumper position"
    assert np.isclose(y[0] - z[0], .026) and np.isclose(y[-1] - z[-1], -.0075)


def crease():
    stations = np.linspace(0., 1., 31)
    path = np.c_[stations, .13 * stations**2]
    height = .010 * (1. - abs(2. * stations - 1.))
    crease = cars.ridge(line=path, high=height, wide=(.10, .09), sharp=.006)
    assert np.allclose(crease["line"][[0, -1]], path[[0, -1]])
    assert np.allclose(crease["high"][[0, -1]], 0.)
    assert .008 < max(crease["high"]) < .010
    slope = np.diff(crease["high"]) / np.linalg.norm(np.diff(crease["line"], axis=0), axis=1)
    assert abs(slope[[0, -1]]).max() < .002, "Abrupt end of pressed line"
    # A recess can flare on one side and stay at a constant width on the other.
    flare = cars.ridge(line=path, high=-height, wide=(.06 + .08 * stations, .09), sharp=.006)
    wide, fixed = flare["wide"]
    assert fixed == .09 and len(wide) == len(flare["line"])
    assert np.all(np.diff(wide) > 0.) and np.allclose(wide[[0, -1]], [.06, .14])
    assert np.allclose(flare["high"], -crease["high"])
    with np.testing.assert_raises(ValueError):
        cars.ridge(line=path * 0., high=height, wide=(.10, .09), sharp=.006)


def pull():
    import shapely

    class Door:
        @staticmethod
        def at(q):
            return np.c_[q[:, 0] * 0, q[:, 1], q[:, 0]]

        @staticmethod
        def normal(q):
            return np.tile([1., 0., 0.], (len(q), 1))

    def recess(points):
        return np.full(len(points), .012)

    outline = shapely.LineString([(-.09, .01), (.09, -.01)]).buffer(.02)
    v, n, f = cars.pull(Door(), outline, recess, rise=.017)
    assert volume((v, n, f)) > 0., "Inward door pull"
    assert np.allclose(np.linalg.norm(n, axis=1), 1.)
    a, b, c = v[f].transpose(1, 0, 2)
    assert ((np.cross(b - a, c - a) * n[f].mean(axis=1)).sum(axis=1) > 0.).all()
    assert v[abs(v[:, 2]) < .05, 0].min() > .003, "Finger space blocked"
    for side in (-1., 1.):
        assert v[side * v[:, 2] > .09, 0].min() < -.014, "Pull detached from its cup"
    try:
        cars.pull(Door(), shapely.box(-.03, -.01, .03, .01), recess, rise=.017)
    except ValueError:
        return
    raise AssertionError("Accepted a pull shorter than the span of its feet")


def highlights():
    # A handle below the belt sits outside the broad reflection track.
    # Retain nearby paint behind it on both sides, including the ends.
    right = np.array([[.81, .72, -.47], [.81, .90, .08],
                      [.81, .86, .20], [.81, .90, .36], [.81, .65, .72]])
    paint = np.vstack([right, right * [-1., 1., 1.]])
    meshes = {("body", "paint"): [(np.vstack([paint, [[0., .91, -1.5]]]),)],
              ("body", "windscreen"): [(np.array([[0., 1.4, -.6]]),)]}
    hubs = {"f": (.68, .30, -1.34), "r": (.68, .30, 1.34)}
    t = np.linspace(0., 2 * np.pi, 72, endpoint=False)
    for end, hub in hubs.items():
        for side, sign in (("l", -1), ("r", 1)):
            tread = .3 * np.c_[0. * t, np.cos(t), np.sin(t)] + hub
            meshes["wheel-" + end + side, "rubber"] = [(tread * [sign, 1., 1.],)]

    def held(height, **options):
        return cars.highlights(meshes, hubs, bonnet=(-1.81, -1.3),
                               panels=((-1., -.2, .6, .8),), pulls=((.20, height, .28),), **options)["held"]

    keep = held(.90)
    meshes["body", "lens"] = [(np.zeros((10, 3)),)]
    meshes["door-fl", "lens"] = [(right * [-1., 1., 1.],)]
    meshes["door-fr", "lens"] = [(right,)]
    assert "lens" not in held(.90)
    assert np.array_equal(held(.90, repeater_finish="lens")["lens"], np.roll(paint, len(right), axis=0))
    assert len(keep["rubber"]) == 4 * len(t), "Lost one of the wheels"
    assert np.array_equal(keep["paint"][:-1], paint[np.arange(10) % 5 < 4]), "Handle shade support"
    try:
        held(1.80)
    except ValueError:
        return
    raise AssertionError("Accepted a pull far off the panel")


def planted():
    # Turn and spin three full rings. Apply the inverse chassis pose directly
    # and compare with the bound without using an equivalent steering angle.
    p = np.array([.79, .356, -1.42])
    base = 2.84
    spin = np.linspace(0., 2. * np.pi, 96, endpoint=False)
    q = np.vstack([np.c_[np.full_like(spin, x), r * np.cos(spin), r * np.sin(spin)]
                   for x, r in ((-.10, .33), (0., .356), (.10, .33))])
    tyres = {}
    bounds = []
    for side, hand in ((-1, "l"), (1, "r")):
        direction = np.array([side, 1., 1.])
        pivot = p * direction
        tyre = (p + q) * direction
        tyres["wheel-f" + hand, "rubber"] = [(tyre,)]
        bound = wheels.planted_inboard(tyre, pivot, base, lock=.60)
        closest = np.inf
        dx, dy, dz = (tyre - pivot).T
        for steer in np.linspace(-.60, .60, 9):
            yaw = np.arctan2(np.tan(steer), 1. + pivot[0] * np.tan(steer) / base)
            x = pivot[0] + dx * np.cos(yaw) + dz * np.sin(yaw)
            z = pivot[2] - dx * np.sin(yaw) + dz * np.cos(yaw)
            for axis in (0., pivot[1] / 2, pivot[1]):
                for heave in (-.0028, .0028):
                    for pitch in (-.074, 0., .074):
                        angle = pitch + .15 * heave
                        y = (pivot[1] + dy - axis - heave) * np.cos(angle) + z * np.sin(angle)
                        for roll in (-.095, 0., .095):
                            across = side * (x * np.cos(roll) + y * np.sin(roll))
                            closest = min(closest, across.min())
        assert bound <= closest < bound + .008, "Inboard bound misses the planted tyre"
        bounds.append(bound)
    assert abs(bounds[0] - bounds[1]) < 1e-9
    hubs = {"f": p, "r": p + [0., 0., base]}
    wall, notch = cars.front_well(tyres, hubs)
    assert .006 <= min(bounds) - wall < .0071
    assert notch.bounds[1] < p[2] - .38 and notch.bounds[3] > p[2] + .38
    scaled, shaped = cars.front_well(tyres, hubs, across=.96, nose=.98)
    assert np.isclose(.96 * scaled, wall) and shaped.bounds[1] < notch.bounds[1]


def contact():
    t = np.linspace(0., 2. * np.pi, 88, endpoint=False)
    outside = np.c_[np.full_like(t, .01), .30 * np.cos(t) + .30, .30 * np.sin(t)]
    inside = np.c_[np.full_like(t, .02), .26 * np.cos(t) + .30, .26 * np.sin(t)]
    tyre = np.vstack([inside, outside])
    assert np.array_equal(cars.tread(tyre, (0., .30, 0.)), outside)
    for v, y, fault in ((tyre, .301, "an axle 1 mm off centre"),
                        (tyre[:-2], .3, "a gap in a tread ring")):
        try:
            cars.tread(v, (0., y, 0.))
        except ValueError:
            continue
        raise AssertionError(f"Accepted {fault}")


def lining():
    # A tight 350 mm circular arch. The standard 10 mm return and 2%
    # taper leave 333.2 mm. Reduce the hidden allowances independently.
    t = np.linspace(0., np.pi, 96)
    outline = np.c_[np.full_like(t, .80), .30 + .35 * np.sin(t), 1.20 + .35 * np.cos(t)]

    def fit(**options):
        pieces = Heap()
        arch(pieces, outline, outline, 1.2, .30, **options)
        lip = pieces["body", "paint"][0][0]
        liner = pieces["body", "within"][0][0]
        distance = np.linalg.norm(liner[:, 1:] - [.30, 1.20], axis=1)
        box = dict(across=(.44, .76), height=(.58, .68), reach=.12)
        crown = cars.liner_band(pieces, [.70, .30, 1.20], **box)
        assert (abs(crown[:, 2] - 1.20) < .12).all() and (crown[:, 1] > .58).all()
        shifted = cars.liner_band(pieces, [.70, .30, 1.60], offset=-.40, **box)
        assert np.array_equal(crown, shifted)
        left = crown[crown[:, 0] < 0.] * [-1., 1., 1.]
        assert len(left) > 0 and np.array_equal(left, crown[crown[:, 0] > 0.])
        with np.testing.assert_raises(ValueError):
            cars.liner_band(pieces, [.70, .30, -1.20], **box)
        return lip[np.isclose(lip[:, 0], .798)], distance.min()

    old, normal = fit()
    new, open_ = fit(inward=.001, taper=0.)
    assert len(old) == 96 and np.array_equal(old, new), "Opening moved at its visible edge"
    assert abs(normal - .3332) < .0001 and abs(open_ - .349) < .0001, "Liner radius"


def sill():
    # Fold a thin wall along an undertray that narrows at each wheel well.
    rail = np.array([[-.90, .775, .201, .784, .247],
                     [ .00, .812, .205, .810, .245],
                     [ .88, .780, .212, .800, .251]])
    mesh = cars.sill_return(rail)
    v, n, f = mesh
    assert len(f) == 20
    assert np.allclose(np.linalg.norm(n, axis=1), 1.)
    a, b, c = v[f].transpose(1, 0, 2)
    face = np.cross(b - a, c - a)
    assert np.all(np.sum(face[:, None] * n[f], axis=2) > 0.)
    for z, sign in ((-.90, -1), (.88, 1)):
        caps = face[(v[f, 2] == z).all(axis=1)]
        assert len(caps) == 2 and (sign * caps[:, 2] > 0.).all()
    # The creases split normals but each edge still has one opposite.
    _, index = np.unique(v, axis=0, return_inverse=True)
    ids = index.reshape(-1)[f]
    edges = np.stack([ids, np.roll(ids, -1, axis=1)], axis=-1).reshape(-1, 2)
    one, count = np.unique(edges, axis=0, return_counts=True)
    assert (count == 1).all() and np.array_equal(one, np.unique(edges[:, ::-1], axis=0))
    height = rail[:, 4] - rail[:, 2]
    expected = np.sum(np.diff(rail[:, 0]) * .004 * (height[1:] + height[:-1]) / 2.)
    for side in (mesh, shapes.mirror(mesh)):
        assert np.isclose(volume(side), expected)
    for bad in (rail[::-1], rail[:1], rail[:, :4], rail[:, [0, 1, 4, 3, 2]]):
        with np.testing.assert_raises(ValueError):
            cars.sill_return(bad)
    with np.testing.assert_raises(ValueError):
        cars.sill_return(rail, gauge=0.)
    # A floor clipped further behind the front wheel on one side cannot
    # safely receive a symmetric rail. Check before touching the mesh.
    foot = np.array([[x, y, z] for x in (-.74, .74) for y in (.235, .237)
                     for z in (-.901, .92)])
    floor = {("body", "within"): [(foot, None, None)]}
    foot[0, 2] += .03
    with np.testing.assert_raises(ValueError):
        cars.close_sills(floor, edge=(.74, .235), top=.273)
    assert len(floor["body", "within"]) == 1
    foot[0, 2] = -.901
    kept = cars.close_sills(floor, edge=(.74, .235), top=.273)
    assert len(floor["body", "within"]) == 2 and len(np.unique(kept, axis=0)) == 16
    assert set(kept[:, 2]) == {-.901, .92}
    assert np.allclose(kept.min(axis=0), [-.7394, .2357, -.901])
    assert np.allclose(kept.max(axis=0), [.7394, .273, .92])


def header():
    # A bowed header in both trace directions, including a sample on
    # the other half. Keep the well guard supplied by the body builder.
    trace = np.array([[-.05, 1.499, -.49], [0., 1.5, -.5],
                      [.28, 1.48, -.48], [.5, 1.45, -.42]])
    prior = np.array([[.7, .6, -1.4]])
    for samples, rear in ((trace, .032), (trace[::-1], .093)):
        parts = {("body", "within"): []}
        held = {"within": prior}
        cars.header_liner(parts, held, samples, rear=rear)
        mesh, = parts["body", "within"]
        v, n, f = mesh
        assert np.array_equal(held["within"], np.vstack([prior, v]))
        assert np.isclose(volume(mesh), (.024 + rear) * .002, atol=1e-10)
        a, b, c = v[f].transpose(1, 0, 2)
        assert np.all((np.cross(b - a, c - a) * n[f].sum(axis=1)).sum(axis=1) > 0)
        welded = np.unique(v, axis=0, return_inverse=True)[1].ravel()[f]
        edges = np.stack([welded, np.roll(welded, 1, axis=1)], axis=2).reshape(-1, 2)
        assert np.all(np.unique(np.sort(edges, axis=1), axis=0, return_counts=True)[1] == 2)
        # Both lips remain below the roof and overlap the join.
        y, z = [np.interp(abs(v[:, 0]), trace[:, 0], q) for q in trace.T[1:]]
        assert np.all(v[:, 1] < y - .013)
        assert np.isclose((v[:, 2] - z).min(), -.024)
        assert np.isclose((v[:, 2] - z).max(), rear)
    for bad in ([], [[0., 0., 0.]], [[.1, 1., .2], [.2, 1., np.nan]]):
        with np.testing.assert_raises(ValueError):
            cars.header_liner({}, {}, bad)
    with np.testing.assert_raises(ValueError):
        cars.header_liner({}, {}, trace, rear=0.)


def registration():
    for side, tilt in ((-1, 0.), (1, -.32)):
        c, s = np.cos(tilt), np.sin(tilt)
        centre = np.array([0., .4, 2. * side])
        forward = np.array([0., -s, side * c])
        upward = np.array([0., c, side * s])
        spot = dict(center=centre, front=(side < 0), tilt=tilt)

        def bumper(gap):
            x = np.array([-.24, .24, .24, -.24])
            y = np.array([-.11, -.11, .11, .11])
            v = centre - gap * forward + np.outer(y, upward)
            v[:, 0] = x
            n = np.broadcast_to(forward, v.shape)
            return {("body", "paint"): [(v, n, np.array([[0, 1, 2], [0, 2, 3]]))]}

        flush = bumper(.004)
        cars.plate_mounts(flush, [spot])
        assert ("body", "trim") not in flush
        recess = bumper(.038)
        cars.plate_mounts(recess, [spot])
        v, n, f = recess["body", "trim"][0]
        height = (v - centre) @ forward
        assert np.isclose(height.max(), -.001), "Backing pokes through or floats"
        assert height.min() < -.040, "Mount does not reach the recess"
        assert np.min(n[np.isclose(height, height.max())] @ forward) > .9
        assert np.abs((v - centre) @ upward).max() < .055
        assert np.abs(v[:, 0]).max() < .165
        # A plate looks supported at the centre but an end of the
        # replacement size could still clip a sloping bumper. Probe a
        # blocked strip beyond the declared edge on each side of the car.
        front = side < 0.
        spot["size"] = [.33, .165] if front else [.52, .11]
        sheet = {"plates": [spot]}
        rows = [(part, finish, *piece)
                for (part, finish), group in recess.items() for piece in group]
        assert np.allclose(cars.plate_fit(rows, sheet), (-1., 1.))
        paint, n, f = bumper(-.003)["body", "paint"][0]
        if front:
            paint[:, 0] = paint[:, 0] * .05 + .203
        else:
            paint = centre + .003 * forward + np.outer([.066, .066, .079, .079], upward)
            paint[:, 0] = [-.13, .13, .13, -.13]
        rows.append(("body", "trim", paint, n, f))
        assert np.allclose(cars.plate_fit(rows, sheet), (3., 1.)), "Replacement size hidden"
        if front:
            short = {"plates": [dict(spot, short=True)]}
            assert np.allclose(cars.plate_fit(rows, short), (-1., 1.)), "Bus took long plate"
        assert np.allclose(cars.plate_fit(rows, sheet, replacement=None, front=None), (-1., 1.))
        assert np.allclose(cars.plate_fit(rows, sheet, replacement=(.24, .10), front=(.32, .11)), (-1., 1.))
        for bad in ((.52,), (.52, 0.), (-.305, .15), (.33, np.nan), (.33, np.inf)):
            with np.testing.assert_raises(ValueError):
                cars.plate_fit(rows, sheet, front=bad)
        # A 0.2 mm rib halfway between sample columns. Both ends
        # lie outside the plate. The highest hit is an edge crossing.
        rib = centre + np.outer([.001, .005, .005], forward)
        rib += np.outer([-.165, .165, .165], upward)
        rib[:, 0] = [.0012, .0011, .0013]
        rows.append(("body", "trim", rib, n[:3], f[:1]))
        assert np.allclose(cars.plate_fit(rows, sheet), (4., 1.)), "Missed narrow rib"
        assert np.isposinf(cars.plate_fit([], sheet)[1])
        with np.testing.assert_raises(ValueError):
            cars.plate_fit(rows, {})
        try:
            cars.plate_mounts({}, [spot])
        except ValueError:
            continue
        raise AssertionError("Accepted an unsupported plate")


def batched_points():
    from unittest.mock import patch

    t = np.random.default_rng(123).normal(size=(5, 3, 3))
    of, w = wrap.spread(t, 8)
    exact = (t[of] * w[:, :, None]).sum(1).astype(np.float32)
    # A stripe in the next block covers the paint. A nearby stripe
    # facing the wrong way does not. Every query sees the full cloud.
    p = np.array([[0., 0., 0.], [1., 0., 0.], [1., 0., .001],
                  [2., 0., 0.], [2., 0., .001]])
    n = np.tile([0., 0., 1.], (5, 1))
    n[-1, 2] = -1.
    k = np.array([0, 0, 1, 0, 1])
    rows = (p, n, np.linspace(.1, .9, 5), k, np.ones(5), ["paint", "stripe"])
    for size in (2, 4, 16):
        with patch.object(wrap, "_POINT_BATCH", size):
            positions = wrap.positions(t, of, w)
            assert positions.dtype == np.float32 and np.array_equal(positions, exact)
            result = wrap.uncovered(rows, .01)
            assert result[-1] == rows[-1]
            for a, b in zip(result[:-1], rows[:-1]):
                assert np.array_equal(a, b[[0, 2, 3, 4]])


def opaque_samples():
    # Keep a clear surface and a row with no faces between the opaque
    # panels. Neither may advance the random seed for the second panel.
    from unittest.mock import patch

    v = np.array([[.5, .1, .7], [.6, .1, .7], [.5, .2, .7], [.6, .2, .7]])
    n = np.tile([0., 0., 1.], (len(v), 1))
    f = np.array([[0, 1, 2], [1, 3, 2]])
    face = ("body", "paint", v, n, f, np.linspace(.2, .8, 4))
    blank = (*face[:4], f[:0], face[5])
    end = ("body", "trim", v + [.1, .1, -.02], n, f, face[5])
    rows = [face, face, blank, end]
    masks = [np.ones(2), None, np.empty(0), np.ones(2)]
    old = wrap.cloud(rows, masks, 0., .018)
    assert old[0].dtype == np.float64
    assert set(old[3]) == {0, 1}
    for step in (1, 13, 1024):
        with patch.object(wrap, "_POINT_BATCH", step):
            p = wrap.cloud(rows, masks, 0., .018, positions_only=True)
        assert p.dtype == np.float64 and np.array_equal(p, old[0])
        # Normal, lighting and coverage values are not read in this path.
        stripped = [(r[0], r[1], r[2], None, r[4], None) for r in rows]
        q = wrap.cloud(stripped, masks, 0., .018, positions_only=True)
        assert np.array_equal(p, q)


def votes():
    # Only the final two query points have company. A missing neighbour
    # has index zero, so two missing neighbours used to pick a far lamp.
    from scipy.spatial import cKDTree

    tree = cKDTree([[10., 0.], [0., 0.], [1., 0.], [2., 0.], [2.04, 0.],
                    [2.08, 0.], [3., 0.], [3.04, 0.]])
    d, near = wrap.nearest(tree, [[0., 0.], [1., 0.], [2., 0.], [3., 0.]], 3, .1)
    for first in (2, 7):
        kinds = np.array([first, 5, 3, 4, 7, 7, 6, 8])
        assert np.array_equal(wrap.finish_vote(kinds, d, near), [5, 3, 7, 6])


def envelopes():
    """A taxi inherits its body and the base sheet. Timestamps can lie."""
    import json
    import os
    import tempfile
    from unittest.mock import patch

    with tempfile.TemporaryDirectory() as temp:
        base, taxi = Path(temp) / "base", Path(temp) / "cab"
        for folder in (base, taxi):
            folder.mkdir()
        body = base / "body.glb.bin"
        own = taxi / "extra.glb.bin"
        body.write_bytes(b"original")
        own.write_bytes(b"markings")
        sheets = [folder / "sheet.json" for folder in (base, taxi)]
        sheets[0].write_text(json.dumps({"finishes": {"trim": {"kind": "trim"}}}))
        sheets[1].write_text(json.dumps({"base": "base"}))
        inputs = []
        with patch.object(far, "rows", return_value=[]):
            _, sheet, _ = far.folder(taxi, inputs=inputs)
        assert set(inputs) == {body, own, *sheets}
        keep = Path(temp) / "work/cab.skin"
        keep.parent.mkdir()
        keep.write_bytes(b"old format with no completion record")
        a = np.arange(9, dtype=np.float32).reshape(3, 3)
        rows = [("body", "trim", a, a, np.array([[0, 1, 2]]), np.ones(3))]
        with patch.object(far, "wrapped", side_effect=range(7)) as made:
            def result(step, pitch=.0075, fine=1.):
                for _ in range(2):
                    assert far.cached_skin(keep, rows, sheet, pitch, fine, inputs) == step
                    assert made.call_count == step + 1

            result(0)
            os.utime(body, None)
            result(0)
            body.write_bytes(b"modified")
            os.utime(body, (10., 10.))
            result(1)
            sheets[0].write_text(sheets[0].read_text() + "\n")
            result(2)
            keep.write_bytes(b"interrupted")
            result(3)
            a[0, 0] = 1.
            result(4)
            result(5, fine=.25)
            result(6, pitch=.009)


def aerial():
    start, tip = np.array([[0., 1.50, 1.13], [0., 1.64, 1.26]])
    detail = i10.mast(start, tip, [.60, .97])
    finish, v, n, f, light = detail
    assert len(f) == 8 and len(v) == len(n) == len(light)
    assert np.linalg.norm(v[3:6].mean(0) - tip) < 1.e-6, "Aerial tip moved"
    assert .006 < np.ptp(v[:, 0]) < .0066, "Aerial changed width"
    assert 0. < min(light) < .60 < max(light) <= 1.
    a, b, c = v[f].transpose(1, 0, 2)
    assert ((np.cross(b - a, c - a) * n[f].mean(1)).sum(1) > 0.).all()
    # An existing trim group and a second detail must share one node.
    prior = far.keep_details([], [detail])
    more = far.keep_details(prior, [detail])
    assert len(more) == 1 and len(prior[0][4]) == 8
    assert more[0][:2] == ("far", finish)
    assert np.array_equal(more[0][4][8:], f + len(v))
    assert np.array_equal(more[0][6], np.tile(light, 2))


if __name__ == "__main__":
    tubes()
    housings()
    housing_joins()
    repeaters()
    mirrors()
    rear_apertures()
    lamp_priority()
    lamp_apertures()
    assert np.allclose(pane(False), pane(True), atol=1e-8)
    side_windows()
    panel_join()
    bumper()
    crease()
    contact()
    planted()
    lining()
    sill()
    header()
    registration()
    pull()
    highlights()
    batched_points()
    opaque_samples()
    votes()
    envelopes()
    aerial()
    print("Checked tube winding, mirror housings, support and repeaters, rear light openings, distant lenses, front and side glass, wipers, panel seating, overhangs, crease taper, pull clearance, shade support, point batches, opaque samples, finish votes, cached skins, tread, liners, plate mounts and planted clearance")
