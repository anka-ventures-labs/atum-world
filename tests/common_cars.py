"""Reflection and traffic budgets on the assembled traffic cars.

Run from a checkout with python3 tests/common_cars.py [cars-directory or one car].
The checks read the same GLB positions and normals as the game, including each
taxi's inherited body. All angles are degrees. They do not depend on sky or gloss.
"""

import json
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from vehicles import far, inspection, skim, wheels
from vehicles.common_cars import plate_fit
from vehicles.common_cars_lenses import aperture
from vehicles.vf_series_mirror import driver_view, glass_support
from vehicles.photos import Camera
from vehicles.visibility import depth, reflected

# Fixed, independent tracks in the cars' metre frame. First the windscreen
# and bonnet Z spans. Then (Z start, Z end, Y bottom, Y top) on the paint.
# Stay between pressed lines, clear of the handles, wheel arches and seals.
TRACKS = {
    "vinfast_limo": ((-1.13, -.49), (-2.02, -1.41),
                     ((-.60, -.01, .81, .91), (.36, .82, .87, .93))),
    "vinfast_minio": ((-.89, -.39), (-1.36, -1.14),
                      ((-.49, .43, .65, .80),)),
    "vinfast_ecvan": ((-.95, -.70), (-1.59, -1.14),
                      ((-.63, -.02, .58, .77), (.35, .69, .59, .76))),
    "vinfast_vfe34": ((-1.07, -.56), (-1.89, -1.46),
                      ((-.62, -.03, .59, .75), (.33, .79, .59, .75))),
    "hyundai_grand_i10": ((-1.10, -.55), (-1.63, -1.34),
                          ((-.60, -.01, .64, .77), (.36, .78, .67, .76))),
    "kia_morning": ((-1.07, -.48), (-1.63, -1.33),
                    ((-.60, .01, .59, .75), (.37, .78, .59, .75))),
    "toyota_vios": ((-1.09, -.39), (-1.86, -1.31),
                    ((-.61, 0., .63, .75), (.38, .81, .63, .75))),
    "mazda_cx5": ((-.87, -.41), (-2.05, -1.15),
                  ((-.60, -.02, .59, .75), (.37, .78, .59, .75))),
}
TAXIS = [name + "_taxi" for name in TRACKS if name.startswith("vinfast_")]


def angle(a, b):
    """Angle between unit vectors via chord length, accurate near zero."""
    return np.degrees(2 * np.arcsin(np.clip(np.linalg.norm(a - b, axis=-1) * .5, 0, 1)))


def bend(rays):
    """Departure of each reflected direction from the two adjacent rays."""
    pair = rays[:-2] + rays[2:]
    return angle(rays[1:-1], pair / np.linalg.norm(pair, axis=-1, keepdims=True))


def mirror_error(rays):
    return angle(rays, rays[:, ::-1] * [-1, 1, 1]).max()


def border_error(pane):
    """How far the top or bottom of the clear opening peaks in plan, in mm."""
    v, f, _ = pane
    a = v[f].reshape(-1, 3)
    b = v[np.roll(f, 1, axis=1)].reshape(-1, 3)

    def ends(x):
        keep = (a[:, 0] <= x) != (b[:, 0] <= x)
        left, right = a[keep], b[keep]
        t = (x - left[:, 0]) / (right[:, 0] - left[:, 0])
        z = left[:, 2] + t * (right[:, 2] - left[:, 2])
        return np.array([z.min(), z.max()])

    return np.abs((ends(-.02) + ends(.02)) * .5 - ends(0.)).max() * 1000.


def pull_clearance(name, meshes):
    """Sight under the pull and through both feet of every traced bar."""
    if name == "kia_morning":
        finish, centres = "gloss", ((.059, .871), (1.002, .934))
    else:
        finish, centres = "chrome", ((.010, .885), (.963, .945))
    feet, gaps, volumes = [], [], []
    for end, (station, height) in zip("fr", centres):
        for side, sign in (("r", 1), ("l", -1)):
            part = f"door-{end}{side}"
            v, f, _ = meshes[part, finish]
            region = (abs(v[:, 1] - height) < .06) & (abs(v[:, 2] - station) < .16)
            f = f[region[f].all(axis=1)]
            assert len(f), f"Missing pull on {part}"
            # A depth query can see both sides of a triangle. Check the
            # winding on the whole closed grip as well, in cubic cm.
            t = v[f].astype(float)
            a, b, c = (t - t.mean(axis=(0, 1))).transpose(1, 0, 2)
            volumes.append(np.sum(a * np.cross(b, c)) * 1e6 / 6.)
            lo, hi = v[f, 2].min(), v[f, 2].max()
            assert hi - lo > .17, f"Missing end of the pull on {part}"
            z = np.linspace(lo + .001, hi - .001, 108)
            y = np.arange(height - .04, height + .04, .001)
            inside = -depth(v, f, y, z, axis=0, sign=-sign)
            paint = depth(*meshes[part, "paint"][:2], y, z, axis=0, sign=sign)
            keep = np.isfinite(inside) & np.isfinite(paint)
            gap = np.full_like(inside, np.inf)
            gap[keep] = inside[keep] - paint[keep]
            for selected in (z < lo + .022, z > hi - .022):
                feet.append(-gap[selected].min())
            clear = (z > lo + .052) & (z < hi - .052)
            assert np.all(keep[clear].any(axis=1)), f"Break in the pull on {part}"
            gaps.append(gap[clear].min())
    return np.min(feet) * 1000., np.min(gaps) * 1000., min(volumes)


def lens_fit(v, shell, strip, centre, normals=None):
    """Skin on either side of the mirror cover, in mm.

    Cross-cut the packed strip at 45 bearings around the mirror glass.
    At half height in each cut, the outside needs to project past the
    housing and the inside needs to penetrate it. Skip the end caps.
    """
    points = v.astype(float) - centre
    x, _, z = points[np.unique(strip)].T
    angles = np.arctan2(x, -z)
    low, high = angles.min(), angles.max()
    edges = np.vstack([strip[:, [i, (i + 1) % 3]] for i in range(3)])
    margins, rays = [], []
    flat = np.arange(strip.size).reshape(-1, 3)
    for bearing in np.linspace(low, high, 51)[3:-3]:
        c, s = np.cos(bearing), np.sin(bearing)
        axes = np.array([[c, 0., s], [0., 1., 0.], [s, 0., -c]])
        local = points @ axes
        a, b = local[edges].transpose(1, 0, 2)
        cuts = (a[:, 0] < 0.) != (b[:, 0] < 0.)
        a, b = a[cuts], b[cuts]
        assert len(a), "Gap along the mirror repeater"
        heights = (a[:, 1] * b[:, 0] - a[:, 0] * b[:, 1]) / (b[:, 0] - a[:, 0])
        y = [(heights.max() + heights.min()) * .5]
        cover = depth(local, shell, [0.], y, axis=2)[0, 0]
        face = depth(local, strip, [0.], y, axis=2)[0, 0]
        foot = -depth(local, strip, [0.], y, axis=2, sign=-1)[0, 0]
        assert 0. < cover and np.isfinite([face, foot]).all(), "Missing mirror or lens wall"
        margins.append((face - cover, cover - foot))
        if normals is not None:
            # Unweld these corners so hard perimeter normals stay separate.
            eye = reflected(local[strip].reshape(-1, 3), flat,
                            normals.reshape(-1, 3) @ axes, [0.], y, axis=2)
            rays.append(eye[0, 0] @ axes.T)
    if rays:
        r = np.asarray(rays)
        jump = angle(r[1:], r[:-1]).max()
        assert jump < 25., f"Broken mirror lens highlight ({jump:.1f} degrees)"
    return 1000. * np.array(margins)


def fixed_parts(rows, right):
    side = 1. if right else -1.
    items = [(p, m, v, n, f) for p, m, v, n, f, _ in rows if p in ("body", "caps")]
    mirror = np.vstack([v[f] for p, m, v, n, f in items if m == "mirror"])
    mirror = mirror[side * mirror[:, 0, 0] > .5]
    centre = (mirror.min((0, 1)) + mirror.max((0, 1))) * .5
    parts = []
    for p, m, v, n, f in items:
        near = (abs(v - centre) < .18).all(axis=1)
        selected = f[near[f].all(axis=1)]
        if len(selected):
            parts.append((m if p == "body" else p + "/" + m, v[selected], n[selected]))
    return parts

def mirror_housings(rows, *, signal=False):
    """Unpaired edges and peak deviation from a straight colour join in mm.

    Identify the shell from its glass. Weld coincident positions across
    the paint and trim, which have separate normals and material records.
    """
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components

    openings, peak = 0, 0.
    for door in ("door-fr", "door-fl"):
        parts = [(m, v[t], n[t]) for p, m, v, n, t, _ in rows if p == door]
        fixed = not parts
        if fixed:
            parts = fixed_parts(rows, door == "door-fr")
        glass = np.vstack([t for m, t, _ in parts if m == "mirror"])
        centre = (glass.max((0, 1)) + glass.min((0, 1))) * .5
        panels = np.vstack([t for m, t, _ in parts if m != "mirror"])
        finishes = np.concatenate([np.full(len(t), m, object) for m, t, _ in parts if m != "mirror"])
        near = (abs(panels - centre) < .18).all((1, 2))
        visible, supported, close = glass_support(glass, panels[near])
        assert visible > .975, f"Obscured mirror on {door} ({visible:.2%} clear)"
        assert supported > .997, f"Missing mirror backing on {door} ({supported:.2%} supported)"
        assert close > .99, f"Mirror over 25 mm off the housing on {door}"
        v, f = np.unique(panels[near].reshape(-1, 3), axis=0, return_inverse=True)
        f = f.reshape(-1, 3)
        edges = np.vstack([f[:, [i, (i + 1) % 3]] for i in range(3)])
        graph = coo_matrix((np.ones(len(edges)), tuple(edges.T)), shape=(len(v), len(v)))
        groups, label = connected_components(graph, directed=False)

        def distance(i):
            points = v[label == i]
            if np.ptp(points, axis=0)[0] < .075:
                return np.inf
            if fixed:
                # The backing is closer to the glass than the housing.
                names = finishes[near][label[f[:, 0]] == i]
                if not any(name.startswith("caps/") for name in names):
                    return np.inf
            return np.linalg.norm((points.max(0) + points.min(0)) * .5 - centre)

        housing = min(range(groups), key=distance)
        assert distance(housing) < .10, f"No mirror housing on {door}"
        edges = edges[label[edges[:, 0]] == housing]
        _, counts = np.unique(np.sort(edges, axis=1), axis=0, return_counts=True)
        openings += int((counts != 2).sum())
        assert len(np.unique(edges, axis=0)) == len(edges), f"Duplicate directed edge on {door}"

        on = label[f[:, 0]] == housing
        if signal:
            # A thin moulding across the front of the housing. One car
            # shares the dark finish with the arm and lower half-shell.
            strips = []
            for group in range(groups):
                q = v[label == group]
                width, height, _ = np.ptp(q, axis=0)
                if width > .070 and height < .045 and q[:, 2].mean() < centre[2] - .04:
                    strips.append(group)
            assert len(strips) == 1, f"Expected one signal on {door}, found {len(strips)}"
            strip = label[f[:, 0]] == strips[0]
            normals = np.vstack([n for m, _, n in parts if m != "mirror"])
            fit = lens_fit(v, f[on], f[strip], centre, normals[near][strip])
            visible, contact = fit.min(axis=0)
            assert visible > .5, f"Repeater sinks through {door} cover ({visible:.2f} mm)"
            assert contact > .5, f"Repeater lifts off {door} cover ({contact:.2f} mm)"
        finish = finishes[near][on]
        names = np.unique(finish)
        if len(names) == 2:
            i = np.intersect1d(*(f[on][finish == m] for m in names))
            assert len(i) > 4, f"Separated finishes on {door}"
            x, y, _ = v[i].T
            slope, level = np.polyfit(x, y, 1)
            peak = max(peak, 1000. * abs(y - slope * x - level).max())
    return openings, peak


def front_indicators(rows, sheet):
    """Isolate the VF e34 bumper lights. The mirror repeaters share their material."""
    sizes = []
    for lamp, hand in (("turn-fl", -1), ("turn-fr", 1)):
        body = []
        for p, m, v, n, f, a in rows:
            if m == lamp:
                f = f[(v[f, 2] < -1.50).all(axis=1)]
            body.append((p, m, v, n, f, a))
        sizes.append(aperture(body, sheet, lamp, hand, -1) * 1e6)
    return sizes


def indicator_covers(rows):
    """Minimum cover clearance on each bumper indicator, ignoring transparent cutouts."""
    v, f = next((v, f) for p, m, v, _, f, _ in rows if p == "body" and m == "lens")
    lens = f[(v[f, 2] < -1.5).all(axis=1)]
    depths = []
    for hand, light in ((-1, "turn-fl"), (1, "turn-fr")):
        q, t = next((v, f) for p, m, v, _, f, _ in rows if p == "body" and m == light)
        t = t[(q[t, 2] < -1.5).all(axis=1)]
        assert len(t), "Missing bumper light"
        bounds = q[np.unique(t), :2]
        x, y = [np.arange(lo, hi, .001) for lo, hi in zip(bounds.min(0), bounds.max(0))]
        emitter = depth(q, t, x, y, axis=2, sign=-1)
        cover = depth(v, lens, x, y, axis=2, sign=-1)
        mask = np.isfinite(emitter)
        assert mask.sum() > 2200 and np.sign(x.mean()) == hand
        depths.append(1000. * np.min(cover[mask] - emitter[mask]))
    return depths


def rear_lights(rows, sheet):
    """Visible rear running and stop lamp area on each side, in square mm."""
    # A rear view with back faces culled. Include the opaque red surround
    # in the depth buffer but see through clear lamp covers.
    rows = list(rows)
    lamps = ("tail", "brake")
    # Ignore the central high-level stop lamp. Limit the raster to the
    # two outboard lenses and triangles that could obscure them.
    parts = [v[f] for _, m, v, _, f, *_ in rows if m in lamps]
    assert parts, "No rear light geometry"
    lit = np.vstack(parts)
    lit = lit[(np.abs(lit[:, :, 0]) > .2).any(axis=1)]
    assert len(lit), "No outboard rear lights"
    xmin, xmax = np.abs(lit[:, :, 0]).min(), np.abs(lit[:, :, 0]).max()
    _, ymin, zmin = lit.min((0, 1))
    ymax = lit[:, :, 1].max()
    groups = {}
    for _, finish, v, _, f, *_ in rows:
        spec = sheet["finishes"].get(finish, {})
        if spec.get("kind") == "glass" and spec.get("lamp"):
            continue
        near = v[:, 2] >= zmin
        if not near.any():
            continue
        q = v[f[near[f].any(axis=1)]]
        left, lower, _ = q.min(axis=1).T
        right, upper, _ = q.max(axis=1).T
        region = ((lower <= ymax) & (upper >= ymin) & (left <= xmax) &
                  (right >= -xmax) & ((left <= -xmin) | (right >= xmin)))
        q = q[region]
        a, b, c = q.transpose(1, 0, 2)
        q = q[np.cross(b - a, c - a)[:, 2] > 0.]
        if len(q):
            key = finish if finish in lamps else "body"
            groups.setdefault(key, []).append(q)
    assert all(key in groups for key in lamps), "Missing or rear lamps facing the wrong way"
    # Pixel centres at odd millimetres, area 4 mm² each.
    x = np.arange(-.999, 1., .002)
    x = x[(np.abs(x) >= max(.2, xmin)) & (np.abs(x) <= xmax)]
    y = np.arange(.401, 1.301, .002)
    y = y[(y >= ymin) & (y <= ymax)]
    images = {}
    for key, parts in groups.items():
        v = np.vstack(parts).reshape(-1, 3)
        images[key] = depth(v, np.arange(len(v)).reshape(-1, 3), x, y, axis=2)
    closest = np.maximum.reduce(list(images.values()))
    result = {}
    for key in lamps:
        behind = images[key]
        lit = np.isfinite(behind) & (behind >= closest - 1.e-7)
        result[key] = [4 * int(lit[:, side].sum()) for side in (x < 0., x > 0.)]
    return result


def well_gap(rows, sheet):
    """Check the inner liner at hub level against the complete planted envelope."""
    spec = {k: np.array(v["pivot"]) for k, v in sheet["parts"].items() if v["role"] == "wheel"}
    base = np.ptp([p[2] for p in spec.values()])
    v, f = next((v, f) for part, finish, v, n, f, *_ in rows if part == "body" and finish == "within")
    gaps = []
    for part in ("wheel-fl", "wheel-fr"):
        pivot = spec[part]
        sign = np.sign(pivot[0])
        tyre = np.vstack([v for p, m, v, *_ in rows if p == part and m == "rubber"])
        inward = wheels.planted_inboard(tyre, pivot, base, lock=.60)
        # Two heights at both ends of the support region. Ignore the
        # outer cover and test the nearest stationary inboard face.
        radius = sheet["parts"][part]["radius"]
        y = pivot[1] + radius * np.array([.01, .20])
        z = pivot[2] + radius * np.array([-.62, -.52, .52, .62])
        inside = (sign * v[:, 0] > 0.) & (sign * v[:, 0] < abs(pivot[0]) - .01)
        wall = depth(v, f[inside[f].all(axis=1)], y, z, axis=0, sign=sign)
        assert np.isfinite(wall).all(), f"Missing inner wall at {part}"
        gaps.append(inward - wall.max())
    return np.min(gaps) * 1000.


def rocker_views(meshes, x, levels, z, degrees, finishes):
    """Count only near faces so the far side cannot disguise a gap."""
    for side in (-1., 1.):
        covered = np.zeros((len(z), len(levels)), bool)
        for finish in finishes:
            v, f, _ = meshes["body", finish]
            q = v.copy()
            q[:, 1] += (x - side * q[:, 0]) * np.tan(np.radians(degrees))
            a, b, c = q[f].transpose(1, 0, 2)
            visible = side * np.cross(b - a, c - a)[:, 0] > 0.
            surface = depth(q, f[visible], levels, z, axis=0, sign=side)
            covered |= surface > x - .15
        yield covered


def sill_gap(meshes, edge):
    """Largest visible break up from a floor edge, in millimetres."""
    x, y = edge
    levels = np.arange(y + .001, y + .029, .0005)
    z = np.linspace(-.644, .644, 66)
    views = rocker_views(meshes, x, levels, z, 6., ("within", "trim"))
    return max(.5 * (~v).sum(axis=1).max() for v in views)


def hem_gap(meshes):
    """The i10 hem rises behind the wheel. Count gaps inside the silhouette."""
    levels = np.arange(.150, .255, .0005)
    z = np.linspace(-.814, .812, 202)
    worst = 0.
    for area in rocker_views(meshes, .75, levels, z, 12., ("within", "trim", "paint")):
        assert area.any(axis=1).all(), "Missing sill section"
        above = np.maximum.accumulate(area, axis=1)
        below = np.maximum.accumulate(area[:, ::-1], axis=1)[:, ::-1]
        worst = max(worst, .5 * (above & below & ~area).sum(axis=1).max())
    return worst


def liner_at_sill(meshes):
    """Does a reduced arch pass through the Vios sill? Return millimetres."""
    y = np.arange(.215, .345, .0005)
    z = np.arange(.812, .952, .0005)
    peak = 0.
    for hand in (-1., 1.):
        heights = []
        for finish in ("paint", "within"):
            v, f, _ = meshes["body", finish]
            # Cull back faces. Even an almost edge-on liner can emerge.
            a, b, c = v[f].transpose(1, 0, 2)
            front = np.cross(b - a, c - a)[:, 0] * hand > 0.
            heights.append(depth(v, f[front], y, z, axis=0, sign=hand))
        paint, lining = heights
        visible = paint > .785
        assert visible.any(), "Missing Vios sill"
        peak = max(peak, (lining[visible] - paint[visible]).max())
    return peak * 1000.


def header_gap(name, rows):
    """Width of a slot looking deeper than 100 mm behind the upper glass joint."""
    folder = ROOT / "recipes/cars" / name / "measured"
    if name == "vinfast_ecvan":
        trace = json.loads((folder / "laid.json").read_text())["ws_top"]
    else:
        lines = json.loads((folder / "lines.json").read_text())
        trace = lines["screen_top"] if name == "vinfast_vfe34" else lines["ws_top"]["at"]
    guide = np.array(trace)
    right = guide[guide[:, 0] >= 0.]
    right = right[np.argsort(right[:, 0])]
    x = np.linspace(-.95, .95, 151) * right[-1, 0]
    y, z = [np.interp(abs(x), right[:, 0], q) for q in right.T[1:]]
    # Include the actual frame and upper trim only. The opposite side
    # of the car or a seat visible through the slot cannot close it.
    panels = []
    for _, _, v, _, f, _ in rows:
        if v[:, 1].max() < y.min() - .15:
            continue
        active = (v[:, 1] > y.min() - .15) & (v[:, 2] > z.min() - .18) & (v[:, 2] < z.max() + .18)
        if active.any():
            panels.append(v[f[active[f].any(axis=1)]])
    triangles = np.vstack(panels).astype(float)
    a, b, d = triangles.transpose(1, 0, 2)
    normals = np.cross(b - a, d - a)
    values = []
    for degrees in (0., 30., 55., 70.):
        c, s = np.cos(np.radians(degrees)), np.sin(np.radians(degrees))
        edge = y * s + z * c
        u = np.arange(edge.min() - .018, edge.max() + .018, .0005)
        # Cull backfaces. A dark inside-out panel does not hide a hole.
        selected = triangles[normals[:, 1] * c > normals[:, 2] * s]
        p, q, r = selected.reshape(-1, 3).T
        v = np.c_[p, q * c - r * s, q * s + r * c]
        top = depth(v, np.arange(len(v)).reshape(-1, 3), x, u)
        deep = ((y * c - z * s) - top > .100) & (abs(u[:, None] - edge) < .018)
        values.append(.5 * deep.sum(axis=0).max())
    return max(values)


def wing_step(meshes):
    """Extrapolate both panels to the measured Vios shut line at 45 degrees."""
    path = ROOT / "recipes/cars/toyota_vios/measured/lines.json"
    line = np.array(json.loads(path.read_text())["bonnet"]["at"])
    line = line[line[:, 2].argsort()]
    z = np.linspace(-1.625, -1.265, 37)
    x, y = (np.interp(z, line[:, 2], component) for component in line[:, :2].T)
    # Keep clear of the rolled edges. At the front the lens meets the bonnet.
    offsets = .0065 * np.array([-2, -1, 1, 2])
    across, index = np.unique((x - y)[:, None] / np.sqrt(2) + offsets, return_inverse=True)
    samples = np.arange(len(z))[:, None], index.reshape(len(z), 4)

    def read(material, side):
        v, f, _ = meshes["body", material]
        a, b, c = v.T
        q = np.c_[(side * a - b) / np.sqrt(2), (side * a + b) / np.sqrt(2), c]
        return depth(q, f, across, z)[samples]

    steps = []
    for side in (-1, 1):
        heights = np.maximum(read("paint", side), read("lens", side))
        assert np.isfinite(heights).all(), "Hole beside the Vios bonnet"
        a, b, c, d = heights.T
        steps.append(abs((2 * b - a) - (2 * c - d)))
    return np.max(steps) * 1000.


def cowl_recess(meshes):
    """Look 22° down over the CX-5 bonnet at both ends of the wiper tray."""
    half = np.arange(.41, .59, .003)
    x = np.r_[-half[::-1], half]
    # Project a narrow strip around the nominal foot of the glass.
    y, z = 1.128 + .012 * abs(x), -1.010 + .342 * x**2
    c, s = np.cos(np.radians(68)), np.sin(np.radians(68))
    edge = y * s + z * c
    u = np.arange(edge.min() - .04, edge.max() + .015, .0005)
    top = np.full((len(u), len(x)), -np.inf)
    for finish in ("paint", "gloss", "trim", "windscreen", "black"):
        v, f, _ = meshes["body", finish]
        a, b, d = v.T
        q = np.c_[a, b * c - d * s, b * s + d * c]
        top = np.maximum(top, depth(q, f, x, u))
    offset = u[:, None] - edge
    recess = y * c - z * s - top
    return recess[(offset > -.035) & (offset < .012)].max() * 1000.


def cowl_ends(meshes):
    """Maximum exposed depth of the black tray near either CX-5 pillar in mm."""
    half = np.arange(.671, .734, .001)
    x = np.r_[-half[::-1], half]
    c, s = np.cos(np.radians(20)), np.sin(np.radians(20))
    edge = (1.128 + .012 * abs(x)) * c + (-1.010 + .342 * x**2) * s
    u = np.arange(edge.min() - .105, edge.max() + .020, .001)

    def view(finish):
        v, f, _ = meshes["body", finish]
        a, b, d = v.T
        q = np.c_[a, b * s - d * c, b * c + d * s]
        return depth(q, f, x, u)

    trim = view("trim")
    cover = np.maximum.reduce([view(f) for f in ("paint", "gloss", "windscreen", "black")])
    exposed = (trim > cover) & (u[:, None] < edge + .010) & (u[:, None] > edge - .1)
    return exposed.sum(axis=0).max()


def minio_rolls(meshes):
    """Reflections across the nose and rear shoulder, 5 mm sample pitch."""
    v, f, n = meshes["body", "paint"]
    x, y, z = v.T

    def roll(pick, horizontal, vertical, axis, sign):
        rays = reflected(v, f[pick[f].any(axis=1)], n,
                         horizontal * .005, vertical * .005, axis=axis, sign=sign)
        if axis == 0:  # The side view samples along Z at each height.
            rays = rays.transpose(1, 0, 2)
        elevation = np.degrees(np.arcsin(np.clip(rays[:, :, 1], -1., 1.)))
        turn = np.abs(np.diff(elevation, 2, axis=1)) * .5
        assert np.isfinite(turn).mean() > .85, "Incomplete reflection track"
        return np.nanpercentile(turn, 95.)

    nose = (abs(x) < .62) & (z < -1.30) & (y > .42) & (y < .94)
    side = (x > .48) & (z > .42) & (z < 1.22) & (y > .65) & (y < 1.07)
    return (roll(nose, np.arange(-92, 93), np.arange(119, 144), 2, -1),
            roll(side, np.arange(144, 195), np.arange(108, 204), 0, 1))


def minio_ends(meshes):
    """Compare both ends with all 11 available end traces in four views."""
    folder = ROOT / "recipes/cars/vinfast_minio/measured"
    views = json.loads((folder / "cameras.json").read_text())
    traces = json.loads((folder / "traces.json").read_text())
    finishes = {"paint", "trim", "black", "roof", "gloss"}
    body = np.vstack([v for (part, m), (v, _, _) in meshes.items()
                      if part == "body" and m in finishes])
    x, y, z = body.T
    regions = {
        "over_front": (z < -.95) & (y < 1.15),
        "over_bump": (z > 1.22) & (y < .8),
        "over_tail": (z > 1.2) & (y > .45),
        "over_nose": (z < -.88) & (y > .74) & (abs(x) < .56),
    }
    errors = []
    for key, keep in regions.items():
        inside = (0., .8, -.95 if key in ("over_front", "over_nose") else .95)
        for view, trace in traces[key].items():
            record = views[view]
            # The saved size already includes the solved optical centre.
            camera = Camera(record["c"], record["size"])
            centre = camera.project([inside])[0][0]
            planes = skim.planes(camera, trace[3:-3], centre, n=36)
            mm, _ = inspection.contour(body[keep], planes)
            errors.extend(abs(mm))
    assert len(errors) == 396, "Missing measured Minio outlines"
    return np.percentile(errors, [50, 90])


def side_glass(meshes):
    """Compare reflected rays on the assembled side windows, sampled every 5 mm.

    Exclude the rolled edges and 17.5 mm beside the seals. The e34 shares a
    glazing finish between its windscreen, rear screen and side windows.
    """
    from scipy.ndimage import distance_transform_edt

    coverage = {-1: 0, 1: 0}
    score = []
    for (part, finish), (v, f, n) in meshes.items():
        if finish != "tint":
            continue
        for sign in (-1, 1):
            use = ((sign * v[f, 0] > .40) & (sign * n[f, 0] > .65)).all(axis=1)
            if not use.any():
                continue
            piece = f[use]
            q = v[np.unique(piece), 1:]
            y, z = [np.arange(np.ceil(lo / .005), np.ceil(hi / .005)) * .005
                    for lo, hi in zip(q.min(0), q.max(0))]
            r = reflected(v, piece, n, y, z, axis=0, sign=sign)
            aperture = np.isfinite(r[..., 0])
            safe = distance_transform_edt(np.pad(aperture, 1))[1:-1, 1:-1] > 3.5
            if safe.sum() < 600:
                continue
            coverage[sign] += safe.sum()
            for axis in range(2):
                error = bend(r.swapaxes(0, axis))[safe.swapaxes(0, axis)[1:-1]]
                score.append([np.percentile(error, 95), error.max()])
    assert min(coverage.values()) > 6000, f"Missing side glazing ({coverage})"
    assert abs(coverage[1] - coverage[-1]) < max(coverage.values()) * .01, "Unequal side openings"
    return np.max(score, axis=0)


def measure(name, meshes):
    glass, bonnet, sides = TRACKS[name]
    pane = meshes["body", "tint" if name == "vinfast_vfe34" else "windscreen"]
    x = np.linspace(-.34, .34, 69)
    z = np.linspace(*glass, round((glass[1] - glass[0]) / .01) + 1)
    r = reflected(*pane, x, z)
    assert np.isfinite(r).all(), "Hole in the windscreen"
    turn = np.diff(np.degrees(np.unwrap(np.arctan2(r[..., 2], r[..., 1]), axis=0)), axis=0)
    y = depth(*pane[:2], x, z)
    mid = len(y) // 2
    rise = (y[mid] + y[-1 - mid] - y[0] - y[-1]) * 500.
    score = dict(rise=rise.min(), step=turn.min(), variation=np.ptp(turn, axis=0).max(),
                 glass_mirror=mirror_error(r))
    if name != "vinfast_vfe34":  # shared tint includes the rear window on this model
        score["border"] = border_error(pane)
    if name in ("kia_morning", "hyundai_grand_i10"):
        score["pull_seat"], score["pull_gap"], score["pull_cm3"] = pull_clearance(name, meshes)
    if name == "vinfast_limo":
        # Along the measured gate_foot the bumper casts a narrow shadow.
        # A long triangle pulls that darkness into the middle of the paint.
        v, f, _ = meshes["body", "paint"]
        tri = v[f]
        cx, cy, cz = tri.mean(axis=1).T
        panel = tri[(abs(cx) < .56) & (cz > 2.295) & (cy > .65) & (cy < .692)]
        assert len(panel), "No paint along the tailgate"
        score["gate_edge"] = np.linalg.norm(panel - np.roll(panel, 1, axis=1), axis=2).max() * 1000.
    if name == "toyota_vios":
        score["wing_step"] = wing_step(meshes)
    if name == "mazda_cx5":
        score["cowl"] = cowl_recess(meshes)
    if name == "vinfast_minio":
        score["ends_median"], score["ends_p90"] = minio_ends(meshes)

    # Across the bonnet centre, check the mirror join as well as both faces.
    r = reflected(*meshes["body", "paint"], np.linspace(-.29, .29, 59), np.arange(*bonnet, .004))
    assert np.isfinite(r).all(), "Hole in the bonnet"
    score.update(bonnet=bend(r).max(), across=bend(r.transpose(1, 0, 2)).max(),
                 paint_mirror=mirror_error(r))

    for tag, (start, stop, low, high) in zip("fr", sides):
        y, z = np.arange(low, high, .005), np.arange(start, stop, .003)
        pair = []
        for side, sign in (("l", -1), ("r", 1)):
            # The e34 and the rear of the van have static side panels.
            part = "body" if name == "vinfast_vfe34" or (name == "vinfast_ecvan" and tag == "r") else "door-" + tag + side
            rays = reflected(*meshes[part, "paint"], y, z, axis=0, sign=sign)
            assert np.isfinite(rays).all(), f"Hole in {part} paint"
            pair.append(rays * [sign, 1, 1])
        score["door_" + tag] = max(bend(r).max() for r in pair)
        score["side_" + tag] = angle(*pair).max()
    return score


def check(score):
    # An actual outward crown, plus smooth and consistently turning reflections
    # along each separate vertical section. Average slope alone can hide a kink.
    assert score["rise"] > 1., "Windscreen crown under 1 mm"
    assert score["step"] > .001, "Reflected sky stops or reverses on the windscreen"
    assert score["variation"] < .19, "Uneven reflected turn per 10 mm up the glass"
    if "border" in score:
        assert score["border"] < 1., "Peak over 1 mm in the clear windscreen border"
    if "pull_seat" in score:
        assert score["pull_cm3"] > 0., "Inward door pull"
        assert score["pull_seat"] > 1., "Detached door pull"
        assert score["pull_gap"] > 2., "Finger space blocked under a door pull"
    if "plate_peak" in score:
        # The picture itself is 2 mm in front of the plate centre.
        assert score["plate_peak"] < 1.8, "Body obscures a number plate"
        assert score["plate_gap"] < 8., "Unsupported number plate"
    if "header_gap" in score:
        assert score["header_gap"] <= .5, "Deep slot behind the upper windscreen joint"
    if "gate_edge" in score:
        assert score["gate_edge"] < 22., "Long shadow triangles at the Limo tailgate"
    if "wing_step" in score:
        assert score["wing_step"] < 4., "Step over 4 mm beside the Vios bonnet"
    if "cowl" in score:
        assert score["cowl"] < 40., "Opening deep under the CX-5 windscreen"
    if "ends_median" in score:
        assert score["ends_median"] < 18.5 and score["ends_p90"] < 49., "Minio contour miss in mm"
    assert score["bonnet"] < .25, "Abrupt highlight along the bonnet"
    assert score["across"] < .40, "Abrupt highlight across the bonnet centre"
    for k, value in score.items():
        if k.startswith("door_"):
            assert value < .16, f"Sharp reflection on {k}"
        if k.endswith("_mirror") or k.startswith("side_"):
            assert value < .035, f"Left and right reflections disagree at {k}"


def run(folder):
    name = folder.name.removesuffix("_taxi")
    rows, sheet, _ = far.folder(folder)
    assert sheet["id"] == folder.name, "Unexpected vehicle id"
    meshes = {(p, m): (v, f, n) for p, m, v, n, f, _ in rows}
    result = measure(name, meshes)
    p95, peak = side_glass(meshes)
    assert p95 < .17 and peak < .405, f"Side reflection step p95 {p95:.3f}°, peak {peak:.3f}°"
    result["well_gap"] = well_gap(rows, sheet)
    result["header_gap"] = header_gap(name, rows)
    result["plate_peak"], result["plate_gap"] = plate_fit(rows, sheet)
    trays = {"vinfast_limo": (.800, .205), "vinfast_ecvan": (.740, .235),
             "mazda_cx5": (.800, .285)}
    if name in trays:
        air = sill_gap(meshes, trays[name])
        assert air <= .5, f"Daylight between floor and sill reaches {air:.1f} mm"
    if name == "mazda_cx5":
        depth_mm = cowl_ends(meshes)
        assert depth_mm < 14, f"Exposed rain channel reaches {depth_mm:.1f} mm at the pillar"
    if name == "hyundai_grand_i10":
        assert hem_gap(meshes) <= .5, "Daylight above the lower door trim"
    if name == "vinfast_vfe34":
        lights, gap = front_indicators(rows, sheet), indicator_covers(rows)
        assert min(lights) > 2450, f"Fascia blocks the front indicator ({lights} mm²)"
        assert min(gap) > 2., f"Indicator outside its lens ({gap} mm)"
    if name == "toyota_vios":
        assert liner_at_sill(meshes) <= .20, "The liner broke through the sill"
        area = rear_lights(rows, sheet)
        assert min(area["tail"]) > 5500, f"Running lamps hidden by trim ({area['tail']} mm²)"
        assert min(area["brake"]) > 2000, f"Stop lamps hidden by trim ({area['brake']} mm²)"
    signal = name in ("vinfast_limo", "mazda_cx5", "toyota_vios", "vinfast_vfe34")
    opened, joint = mirror_housings(rows, signal=signal)
    assert opened == 0, f"{opened} open edges on the door mirrors"
    assert joint < .50, f"Mirror finish join steps by {joint:.2f} mm"
    clear = {key for key, spec in sheet["finishes"].items() if spec.get("kind") == "glass"}
    for hand in (-1, 1):
        visibility, blocked = driver_view(rows, sheet["driver"], hand, clear)
        assert visibility > .94, f"Mirror {hand} only {visibility:.2%} visible from seat ({blocked})"
    print(folder.name, " ".join(f"{k}={v:.4f}" for k, v in result.items()))
    check(result)
    assert result["well_gap"] > 5., "Front wheel well inside the planted tyre allowance"
    if name == "vinfast_minio":
        nose, shoulder = minio_rolls(meshes)
        assert nose < .020 and shoulder < .030, f"Minio reflection steps {nose:.3f}, {shoulder:.3f}"
        assert abs(sheet["size"][0] - 3.090) < .001, "Minio length including both bumpers"
        assert abs(sheet["size"][1] - 1.496) < .003, "Minio width excluding mirror arms"
        # Even a sphere enclosing all wheel material must stay out of the
        # adjusted region at every steering and spin angle.
        for part, wheel in sheet["parts"].items():
            if wheel["role"] == "wheel":
                pivot = wheel["pivot"]
                radius = max(np.linalg.norm(v - pivot, axis=1).max()
                             for p, m, v, *_ in rows if p == part)
                clearance = 1.350 - abs(pivot[2]) - radius
                assert clearance > .030, "Wheel within 30 mm of the overhang fit"
                # chassis.gd restores planted wheels through the inverse
                # body pose. Its final rotation about Z leaves Z unchanged.
                heave = .0028
                pitch = .074 + heave * .15
                extra = (pivot[1] + heave) * np.sin(pitch)
                assert clearance - extra > .015, "Overhang close to the pitched wheel envelope"
    for level, budget in (("mid", 12000), ("far", 2500)):
        light = list(far.rows(folder / (level + ".glb.bin")))
        count = sum(len(row[4]) for row in light)
        assert 0 < count <= budget, f"{level} has {count} triangles, budget {budget}"
        stray = far.stray_lamps(rows, light, sheet)
        assert not stray, f"{level} has stray lights on {stray}"
        if name == "vinfast_vfe34":
            # A bumper facet can swallow one lamp even with both finishes present.
            for hand in (-1, 1):
                area = aperture(light, sheet, "beam", hand, -1) * 1.e6
                assert area > 1000., f"Small {level} headlamp on side {hand} ({area:.1f} mm²)"
        if name == "kia_morning" and level == "far":
            # The high-mounted centre light masks a missing outer ribbon
            # if the test only checks whether a brake material exists.
            area = rear_lights(light, sheet)
            assert min(area["brake"]) > 3500, f"Missing outer brake light ({area['brake']} mm²)"
            assert min(area["tail"]) > 24000, f"Too little running light ({area['tail']} mm²)"
        if name == "hyundai_grand_i10" and level == "far":
            for lamp, hand in (("turn-fl", -1), ("turn-fr", 1), ("beam", -1), ("beam", 1)):
                size = aperture(light, sheet, lamp, hand, -1) * 1e6
                assert size > 470., f"Small {lamp} on side {hand} ({size:.1f} mm²)"
        if name == "hyundai_grand_i10":
            trim = meshes["body", "trim"][0]
            tip = trim[np.argmax(trim[:, 1])]
            poles = np.vstack([v[np.unique(t)] for p, m, v, _, t, _ in light
                               if (p, m) == ("far", "trim")])
            high = poles[np.linalg.norm(poles - tip, axis=1) < .010]
            assert len(high) >= 3, f"Lost the i10 aerial in {level}"
            assert .005 < np.ptp(high[:, 0]) < .007, f"Aerial width in {level}"


if __name__ == "__main__":
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "assets/cars"
    folders = [root] if (root / "sheet.json").is_file() else [root / c for c in (*TRACKS, *TAXIS)]
    failures = []
    for folder in folders:
        try:
            run(folder)
        except (AssertionError, KeyError, ValueError, OSError) as problem:
            failures.append(f"{folder.name} — {problem}")
    if failures:
        raise SystemExit("\n".join(failures))
    print(f"Verified reflections and distance meshes for {len(folders)} cars")
