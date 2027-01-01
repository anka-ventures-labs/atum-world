"""Check the exported VinFast and Honda bikes, optionally against the fitted meshes.

    python3 tests/special_fairings.py
    python3 tests/special_fairings.py ASSET --work WORK [--dense]

For a batch, --work names a folder with a build directory for each scooter ID.
"""

import argparse
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import numpy as np
from scipy.ndimage import binary_erosion
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree, ConvexHull, HalfspaceIntersection

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from vehicles import common_cars, far, pack, special_forks
from vehicles.special_scooters import crown, ends, fairings
from vehicles.visibility import depth, reflected

COWLS = {
    "honda_vision": ("paint",),
    "honda_wave_alpha": ("paint",),
    "vinfast_evo200": ("paint",),
    "vinfast_evo_grand": ("paint",),
    "vinfast_klara_s": ("paint",),
    "vinfast_theon_s": ("panel",),
    "vinfast_vento_s": ("paint", "sill"),
}
# Look into the handlebar cowl at intervals of 1.5 mm, or 1 mm on
# the Hondas where the indicators leave only a narrow strip of paint.
FRONT = (np.arange(-.22, .22001, .0015), np.arange(.914, 1.14001, .0015), 2)
NARROW = (np.arange(-.22, .22001, .001), np.arange(.870, 1.14001, .001), 2)


def angles(a, b):
    return np.degrees(np.arccos(np.clip((a * b).sum(axis=-1), -1, 1)))


def bend(rays):
    """Reflecting an even highlight, how far does a point jump off its neighbours?"""
    expected = rays[:-2] + rays[2:]
    return angles(rays[1:-1], expected / np.maximum(np.linalg.norm(expected, axis=-1, keepdims=True), 1e-9))


def cowl(mesh, limit, view=FRONT, cover=None):
    v, n, f = mesh
    x, y, axis = view
    rays = reflected(v, f, n, x, y, axis=axis, sign=-1)
    d = depth(v, f, x, y, axis=axis, sign=-1)
    inside = np.isfinite(d)
    if cover is not None:
        # A lamp aperture exposes the back of the lamp socket when the
        # optics are removed. Measure the paint outside the lamp covers.
        a, _, b = cover
        inside &= depth(a, b, x, y, axis=axis, sign=-1) < d
    # Test both directions inside each visible piece. Exclude the outline
    # and depth discontinuities at joints using geometry alone.
    interior = binary_erosion(inside)
    for direction in (0, 1):
        z = d.swapaxes(0, direction)
        with np.errstate(invalid="ignore"):
            valid = (np.abs(z[2:] - z[:-2]) < .007) & (np.abs(z[2:] + z[:-2] - 2*z[1:-1]) < .00025)
        valid &= interior.swapaxes(0, direction)[1:-1]
        values = bend(rays.swapaxes(0, direction))[valid]
        assert len(values) > 15000 and len(values) > .65 * inside.sum()
        high = np.percentile(values, 99.5)
        print(f"  {len(values)} points, {inside.sum()-len(values)} edges excluded, 99.5% bend {high:.2f}°")
        assert high < limit, "Highlight breaks up across the handlebar cowl"


def rim(mesh):
    """One open back per clear panel, including at the join of face and edge."""
    v, _, f = mesh
    # Weld by position to a tenth of a micron. Across a crease two
    # coincident corners can carry different normals.
    p, remap = np.unique(v.astype(float).round(7), axis=0, return_inverse=True)
    faces = remap[f].reshape(-1, 3)
    faces = faces[~np.any(faces == np.roll(faces, 1, axis=1), axis=1)]
    sides = np.stack([faces, np.roll(faces, -1, axis=1)], axis=-1).reshape(-1, 2)
    edges, count = np.unique(np.sort(sides, axis=1), axis=0, return_counts=True)
    assert len(sides) == len(np.unique(sides, axis=0)), "Lamp cover folds back on itself"
    assert len(np.unique(faces)) == len(p), "Detached lamp cover vertex"

    # A disc has Euler characteristic 1. Check each one independently
    # so a closed bubble cannot hide a hole in another panel.
    graph = csr_matrix((np.ones(len(edges)), (edges[:, 0], edges[:, 1])), shape=(len(p),)*2)
    panels, part = connected_components(graph, directed=False)
    vertices = np.bincount(part)
    sides = np.bincount(part[edges[:, 0]], minlength=panels)
    triangles = np.bincount(part[faces[:, 0]], minlength=panels)
    assert np.all(vertices - sides + triangles == 1), "Hole in a lamp cover"

    boundary = edges[count == 1]
    degree = np.bincount(boundary.ravel())
    assert np.all((degree == 0) | (degree == 2)), "Gap between a lamp cover and its return"
    span = np.max(np.linalg.norm(p[boundary[:, 1]] - p[boundary[:, 0]], axis=1))
    assert span < .025, "Lamp edge skipped a row of the cover"
    print(f"  {panels} clear covers, longest rim edge {1000*span:.2f} mm")


def lamp_case():
    """Bent glass and an inward corner tighter than the requested bead."""
    from shapely.geometry import Polygon, box
    from vehicles import special_lamps

    def fault(mesh):
        try:
            rim(mesh)
        except AssertionError:
            return
        raise AssertionError("Missed a gap in a clear cover")

    centre = np.array([0., 1., -.40])
    v, n, f = special_lamps.round_lamp(centre, .066, .024)
    rim((v, n, f))
    p = (v - centre) / [.066, .066, .024]
    assert np.allclose(np.linalg.norm(p, axis=1), 1.)
    normal = p / [.066, .066, .024]
    assert np.min((normal*n).sum(1) / np.linalg.norm(normal, axis=1)) > .9999
    assert np.count_nonzero(np.linalg.norm(p[:, :2], axis=1) < 1e-8) == 1
    fault((v[:-1], None, f[~(f == len(v)-1).any(1)]))
    try:
        lens((v, -n, f), True)
    except AssertionError as exc:
        assert "reflections face" in str(exc)
    else:
        raise AssertionError("Reversed lamp normals passed")

    class Tail:
        def at(self, q, z):
            u, v = q.T
            # A sharp shoulder near the lower corner.
            x = v * (1. - 4*u)
            y = .56 + u
            p = np.c_[x, y, .91 - 2*x*x - 3*u*u]
            n = np.c_[4*x, 6*u, np.ones(len(q))]
            return p + n*z[:, None]/np.linalg.norm(n, axis=1)[:, None]

    for r in (0., .001):
        v, n, f = special_lamps.wrap_lamp(Tail(), box(-.06, -.05, .06, .05), .0022, -.0072, r, .008)
        rim((v, n, f))
        assert np.allclose(np.linalg.norm(n, axis=1), 1.)
        centreline = np.abs(v[:, 0]) < 1e-8
        assert centreline.any() and np.max(np.abs(n[centreline, 0])) < 1e-7
        p = v[f]
        face = np.cross(p[:, 1]-p[:, 0], p[:, 2]-p[:, 0])
        assert np.all(np.sum(n[f].sum(1)*face, axis=1) > 0)

    # The exporter welds points within .2 mm of the centre. A pair of
    # tiny knots on a buffered top edge must not become a folded return.
    shoulder = [(.08, .052), (.000087, .050001), (.000044, .0500002)]
    narrow = Polygon([(-.08, -.05), (.08, -.05), *shoulder, (0., .05),
                      *((-x, y) for x, y in shoulder[::-1])])
    sample, _, _ = special_lamps._sample_lamp(narrow, .004, True)
    assert not np.any((np.abs(sample[:, 0]) < .0002) & (sample[:, 0] != 0.))

    profile = Polygon([(-.08, 0), (-.03, .045), (.03, .035), (.08, 0),
                       (.03, .01), (.02, -.01)]).buffer(.002)
    for sign in (1, -1):
        def place(q, h):
            return np.c_[q, sign*(h-.8*(q*q).sum(1))]

        front = box(-.06, -.04, .06, .04).buffer(.004)
        v, n, f = special_lamps.lens(front, place, .0022, .001, 2, .008, symmetric=True)
        rim((v, n, f))
        tree = cKDTree(np.c_[v, n])
        paired = np.c_[v, n] * [-1., 1., 1., -1., 1., 1.]
        assert np.max(tree.query(paired)[0]) < 1e-8

        fine = special_lamps.lens(front, place, .0022, .001, 2, .008,
                                  symmetric=True, normal_step=.004)
        assert np.array_equal(fine[0], v) and np.array_equal(fine[2], f)
        try:
            special_lamps.lens(front, place, .0022, .001, 2, .008,
                               symmetric=True, normal_step=0.)
        except ValueError as exc:
            assert "positive normal step" in str(exc)
        else:
            raise AssertionError("Zero normal step passed")

        # Reject a reflected half that would move the opposite side.
        try:
            shifted = box(-.06002, -.04, .06, .04).buffer(.004)
            special_lamps.lens(shifted, place, .0022, .001, 2, .008, symmetric=True)
        except ValueError as exc:
            assert "symmetric" in str(exc)
        else:
            raise AssertionError("An asymmetric lamp was silently mirrored")

        v, n, f = special_lamps.lens(profile, place, .0022, .001, 2, .008)
        rim((v, n, f))
        p = v[f]
        face = np.cross(p[:, 1]-p[:, 0], p[:, 2]-p[:, 0])
        assert ((n[f].sum(1)*face).sum(1) > 0).all()

    # Split one side of an internal edge and leave its neighbour alone.
    a, b, c = f[0]
    extra = len(v)
    q = np.vstack([v, (v[a]+v[b])*.5])
    t = np.vstack([f[1:], [a, extra, c], [extra, b, c]])
    fault((q, None, t))


def lens(mesh, on_bar):
    """Paired light guides and covers. The measured rows need not be perfectly symmetric."""
    rim(mesh)
    v, n, f = mesh
    p = v.astype(float)[f]
    face = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    aligned = (face * n[f].sum(axis=1)).sum(axis=1)
    assert np.all(aligned > 0.), "Lamp reflections face into a cover"
    right = [-1., 1., 1.]
    # A 35 mm lever arm distinguishes the face from its turned edge.
    tree = cKDTree(np.c_[v, n*.035])
    _, near = tree.query(np.c_[v*right, n*right*.035])
    offset = np.percentile(np.linalg.norm(v - v[near]*right, axis=1), 99)
    turn = np.percentile(angles(n, n[near]*right), 99)
    print(f"  {len(v)} cover corners, reflected pairs at 99% differ by {offset*1000:.2f} mm and {turn:.2f}°")
    if on_bar:
        assert offset < .00005 and turn < .5, "Unmatched headlamp rows"
    else:
        assert offset < .0085 and turn < 11, "Lamp covers lost their paired rows"


def compare(source, actual, view, limit):
    """Measure thinning error where the fitted panels are locally smooth."""
    x, y, axis = view

    def trace(mesh):
        v, n, f = mesh
        return reflected(v, f, n, x, y, axis=axis, sign=-1)

    expected, rays = trace(source), trace(actual)
    inside = np.isfinite(expected[..., 0])
    keep = binary_erosion(inside)
    for direction in (0, 1):
        ref = expected.swapaxes(0, direction)
        mask = keep.swapaxes(0, direction)
        mask[1:-1] &= bend(ref) < 1.
        mask[1:] &= (ref[1:] * ref[:-1]).sum(axis=-1) > .986
    assert keep.sum() > .3 * inside.sum()
    assert np.isfinite(rays[keep]).all(), "Gap within a fitted fairing"
    high = np.percentile(angles(rays[keep], expected[keep]), 99)
    print(f"  {keep.sum()} fitted points, {inside.sum()-keep.sum()} edges and folds excluded, 99% error {high:.2f}°")
    assert high < limit, "Reflected direction drifted too far from the fitted panel"


def cover(source, actual):
    # pack.compact drops faces that collapse at GLB precision.
    a, b, t = pack.compact(("part", "lens", *source, None, None, None))[2:5]
    v, n, f = actual
    assert np.array_equal(v[f], a[t]) and np.array_equal(n[f], b[t]), "A lamp cover was thinned"


def floor(meshes):
    """Look through the joint between footboard and seat box at rider height."""
    y, z = np.arange(.31, .3801, .001), np.arange(-.15, .0501, .001)
    total = 0
    for side in (-1, 1):
        for turn, rise in ((55, 15), (42, 22)):
            a, b = np.radians((turn * side, rise))
            eye = np.array([np.sin(a), np.tan(b), -np.cos(a)])
            hits = np.zeros((len(z), len(y)), dtype=bool)
            for m in ("paint", "mat", "black"):
                v, _, f = meshes["body", m]
                # Ignore the undersides, just as the game culls back faces.
                normals = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
                f = f[normals @ eye > 0]
                p = v.astype(float)
                p[:, 1:] -= p[:, :1] * eye[1:] / eye[0]
                hits |= np.isfinite(depth(p, f, y, z, axis=0))
            assert hits.all(), f"Footboard joint open on {hits.size - hits.sum()} rays"
            total += hits.size
    print(f"  {total} rays through the footboard region covered")


def profiles(rows, sheet):
    """Enclose the rolling tyre between two solids of revolution.

    The outer profile uses every vertex at its full radius. A ring
    (x, r) is inside the tread hull at *every* spin angle if its edge
    is behind each plane (n, b), i.e. n.x*x + |n.yz|*r + b <= 0.
    Intersect those half-planes to get the inner profile. The support
    between the two profiles brackets the packed tyre at every roll.
    """
    angle = np.linspace(-1., 1., 2049)
    directions = np.stack((np.sin(angle), np.cos(angle)))
    seen = 0
    for g, m, v, _, f, _ in rows:
        part = sheet["parts"].get(g, {})
        if m != "rubber" or part.get("role") != "wheel":
            continue
        a, b = part["crown"]
        radius = part["radius"]
        assert 0 < min(a, b) <= max(a, b) < radius
        points = v[np.unique(f)] - part["pivot"]
        faces = ConvexHull(points).equations
        lines = np.c_[faces[:, 0], np.linalg.norm(faces[:, 1:3], axis=1), faces[:, 3]]
        inside = HalfspaceIntersection(np.vstack((lines, [0., -1., 0.])), np.array([0., .5*radius])).intersections
        outer = np.c_[points[:, 0], np.linalg.norm(points[:, 1:], axis=1)]
        outside = outer[ConvexHull(outer).vertices]
        hi, lo = ((profile @ directions).max(axis=0) for profile in (outside, inside))
        lateral, radial = directions
        desired = (radius-b)*radial + np.hypot(a*lateral, b*radial)
        error = max(np.max(hi-desired), np.max(desired-lo))
        # Allow both supports to change at their maximum rate between
        # samples, bounded by their distance to the axle centre.
        rate = np.max(np.linalg.norm(outer, axis=1)) + radius-b + max(a, b)
        bound = error + rate * (angle[1]-angle[0]) / 2
        assert bound < .0015, f"{g} crown misses the rolling tread by up to {1000*bound:.2f} mm"
        print(f"  {g} contact within {1000*bound:.2f} mm through all roll angles")
        seen += 1
    assert seen == 2


def crown_case():
    """Recover a known elliptical section, and reject a bad shoulder."""
    t = np.linspace(-1., 1., 25)
    p = np.c_[.047*np.sin(t), .24-.032*(1-np.cos(t)), np.zeros_like(t)]
    wheel = dict(radius=.24, pivot=[0., 0., 0.])
    assert crown(p, wheel) == [.047, .032]
    p[3, 1] += .004
    try:
        crown(p, wheel)
    except ValueError:
        return
    raise AssertionError("Accepted an uneven tread")


def obstruction(rows, sheet):
    """A fixed obstruction in the path of the steered wheel, clear at rest."""
    parts = sheet["parts"]
    fork, wheel = parts["fork"], parts["wheel-f"]
    p = np.array(fork["pivot"])
    axis = np.array(fork["axis"])
    axis /= np.linalg.norm(axis)
    a = fork["lock"]
    q = np.array(wheel["pivot"]) - [0., 0., wheel["radius"] - .012] - p
    centre = p + q*np.cos(a) + np.cross(axis, q)*np.sin(a) + axis*(axis @ q)*(1-np.cos(a))
    v = centre + np.array([[-.008, -.006, 0.], [.008, -.006, 0.], [0., .009, 0.]])
    wheels = [r for r in rows if r[0].startswith("wheel-")]

    def gap(group):
        patch = (group, "black", v, None, np.array([[0, 1, 2]]), None)
        return special_forks.clearance(wheels + [patch], sheet)["wheel-f"]["gap_mm"]

    assert gap("body") < 0 < gap("fork"), "A planted fork and a sprung body moved together"

    # A second obstruction moves through the rear tread a quarter of the
    # way through deployment. At zero, half and full travel it swings wide.
    rear = parts["wheel-r"]
    target = np.array(rear["pivot"]) - [0., 0., rear["radius"] - .010]
    pivot = target - [0., 0., .21]
    centre = pivot + .21*np.array([-np.sin(.6), 0., np.cos(.6)])
    tip = centre + np.array([[-.003, -.002, 0.], [.003, -.002, 0.], [0., .003, 0.]])
    swing = {"role": "stand", "pivot": pivot, "axis": [0., 1., 0.], "angle": 2.4}
    test = {**sheet, "parts": {**parts, "tip": swing}}
    probe = wheels + [("tip", "black", tip, None, np.array([[0, 1, 2]]), None)]
    assert special_forks.clearance(probe, test)["wheel-r"]["gap_mm"] > 0
    hit = special_forks.clearance(probe, test, dense=True)["wheel-r"]
    assert hit["gap_mm"] < 0 and hit["pose"][3] == .25, "Missed the stand during deployment"


def fixture():
    """A shallow double curve and two clear covers attached to different parts."""
    # Neither an unused control point nor an empty piece should stretch
    # a vehicle's declared length in traffic.
    corners = np.array([[0., 0., -1.04], [0., .1, .31], [.1, .1, 0.], [0., .1, 9.]])
    face = np.array([[0, 1, 2]])
    assert ends({("bar", "paint"): [(corners, None, face)],
                 ("body", "paint"): [(corners, None, face[:0]), (-corners, None, face)]}) == [1.04, 1.04]
    x, y = np.meshgrid(np.linspace(-.135, .135, 55), np.linspace(-.06, .06, 21))
    z = .009*np.cos(x/.025) + .004*np.cos(y/.015)
    v = np.stack((x, y, z), axis=-1).reshape(-1, 3)
    dx, dy = -.009/.025*np.sin(x/.025), -.004/.015*np.sin(y/.015)
    n = np.stack((dx, dy, -np.ones_like(y)), axis=-1).reshape(-1, 3)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    a = np.arange(x.size).reshape(x.shape)[:-1, :-1].ravel()
    b, c, d = a+1, a+x.shape[1], a+x.shape[1]+1
    f = np.vstack((np.c_[a, c, b], np.c_[b, c, d]))
    pieces = {("bar", "paint"): [(v, n, f)], ("bar", "lens"): [(v+[0, 0, -.2], n, f)],
              ("body", "lens"): [(v+[0, .3, -.2], n, f)]}
    with TemporaryDirectory() as temp:
        target, prefix = Path(temp) / "body.glb.bin", str(Path(temp) / "scene")
        np.savez(prefix + "-open.npz", none=np.zeros(1))  # Draft without baked shade.
        pack.write(pieces, str(target), error=dict(lens=.02, paint=.00017),
                   kept=True, tmp=prefix, **fairings(pieces, {}))
        saved = {(g, m): (v, n, f) for g, m, v, n, f, _ in far.rows(target)}
        for key, original in pieces.items():
            source = pack.join(original)[:3]
            if key[1] == "lens":
                cover(source, saved[key])
            else:
                view = (np.arange(-.13, .13, .0015), np.arange(-.055, .055, .0015), 2)
                compare(source, saved[key], view, 5.5)


def reference(meshes, name, path):
    with np.load(path) as raw:
        def fitted(g, m):
            return tuple(raw[f"{m}.{g}_{k}"] for k in "vnf")

        for (g, m), mesh in meshes.items():
            if m == "lens":
                cover(fitted(g, m), mesh)

        for finish in COWLS[name]:
            view = NARROW if name.startswith("honda_") else FRONT
            compare(fitted("bar", finish), meshes["bar", finish], view, 8.)
        side = (np.arange(.30, .83001, .002), np.arange(.01, .90001, .002), 0)
        shield = (np.arange(-.262, .26201, .002), np.arange(.342, .93001, .002), 2)
        for view in (side, shield):
            compare(fitted("body", "paint"), meshes["body", "paint"], view, 4.)


def check(asset, work=None, *, dense=False):
    sheet = json.loads((asset / "sheet.json").read_text())
    name = sheet["id"]
    rows = list(far.rows(asset / "body.glb.bin"))
    meshes = {(g, m): (v, n, f) for g, m, v, n, f, _ in rows}
    print(name)
    assert .020 <= sheet["bump_travel"] <= .030
    profiles(rows, sheet)
    # The picture is 2 mm forward of the centre of the 3 mm metal
    # plate. Its rear face should touch the mounting hardware.
    peak, gap = common_cars.plate_fit(rows, sheet, replacement=(.19, .14), front=None)
    assert -1.5 <= peak < 1.8 and gap < 8., (name, peak, gap)
    for wheel, report in special_forks.clearance(rows, sheet, dense=dense).items():
        print(f"  {wheel} minimum sampled gap {report['gap_mm']:.2f} mm")
        assert report["gap_mm"] > 1.5, report
    if name == "vinfast_evo200":
        obstruction(rows, sheet)
    if name in ("vinfast_evo200", "vinfast_evo_grand"):
        floor(meshes)
    for finish in COWLS[name]:
        if name.startswith("honda_"):
            cowl(meshes["bar", finish], 16, NARROW, meshes["bar", "lens"])
        else:
            # The Vento has two nested painted pieces and a tighter return.
            cowl(meshes["bar", finish], 16 if name == "vinfast_vento_s" else 12)
    for part in ("body",) if name == "vinfast_theon_s" else ("body", "bar"):
        lens(meshes[part, "lens"], part == "bar")
    if work is not None:
        folder = work if (work / "pack-raw.npz").is_file() else work / name
        reference(meshes, name, folder / "pack-raw.npz")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folders", type=Path, nargs="*")
    parser.add_argument("--work", type=Path)
    parser.add_argument("--dense", action="store_true", help="sample 25 fork angles, 5 stand positions and 15 spring poses")
    args = parser.parse_args()
    fixture()
    lamp_case()
    crown_case()
    for directory in args.folders or [ROOT / "assets/bikes" / name for name in COWLS]:
        check(directory, args.work, dense=args.dense)
