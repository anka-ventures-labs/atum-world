"""Meet the VF 3 bonnet at the steep front turn of both wings."""

import numpy as np
from scipy.interpolate import CubicSpline
from scipy.ndimage import gaussian_filter1d

from vehicles import shapes

from kit import fair
from sheets import BL, band, bonnet


def guide():
    """The leading part of the wing cut in body.py, up to the pillar."""
    return np.vstack([
        fair([(.646, .94, -1.48), (.646, .9615, -1.478)]),
        BL[:-1],
        fair([(.722, 1.074, -.70), (.730, 1.072, -.64)]),
    ])


def ease(t):
    t = np.clip(t, 0, 1)
    return t * t * t * (10 + t * (-15 + 6 * t))


def backing(edge, basis):
    # A dark seal follows the leading 20 cm of the join. The measured
    # surface guides its path. The width and the 11 mm recess are estimated.
    s = np.linspace(-.804, -.603, 54)
    x = np.interp(s, edge[:, 1], edge[:, 0])
    h = np.interp(s, edge[:, 1], edge[:, 2])
    middle = np.column_stack([x, s, h - .011])
    rows = middle[:, None, :] + np.array([[-.015, 0., 0.], [.015, 0., 0.]])
    return shapes.both(shapes.grid(rows @ basis))


def carrier(front):
    """Fold a dark shelf behind the grille and below the bonnet lip.

    Follow the sampled leading edge. Depth and overlap are estimates.
    """
    x = np.linspace(0., .665, 64)
    y = np.interp(x, front[:, 0], front[:, 1])
    z = np.interp(x, front[:, 0], front[:, 2]) + .7 * np.maximum(x - front[-1, 0], 0.)
    lead = np.interp(x, [.395, .545], [0., .012])
    section = [(.061, .014), (.020, lead), (.008, .014), (.008, .066)]
    rows = np.stack([np.column_stack([x, y - down, z + inset]) for down, inset in section], axis=1)
    return shapes.both(shapes.grid(rows, flip=True))


def movement():
    # Follow the seam on the uncut surfaces. Project along a 30 degree
    # climb so each station intersects each edge exactly once, even as
    # the rounded leading edge turns nearly vertical.
    c = np.sqrt(.75)
    basis = np.array([[1., 0., 0.], [0., .5, c], [0., c, -.5]])
    skin = band()
    top = bonnet(skin).S
    wing = skin.at(skin.on(guide(), n=2000)) @ basis
    edge = top.P.reshape(*top.shape, 3)[-1] @ basis
    if any(np.diff(p[:, 1]).min() <= 0 for p in (wing, edge)):
        raise ValueError("The VF 3 bonnet shut line folds back on itself")
    station = np.linspace(edge[0, 1], edge[-1, 1], 1200)

    def section(p):
        return np.column_stack([np.interp(station, p[:, 1], p[:, k]) for k in (0, 2)])

    def smooth(points):
        # Fair the difference over 8 mm to avoid tracing tiny changes
        # of direction from one projection sample to the next.
        sigma = .008 / (station[1] - station[0])
        return CubicSpline(station, gaussian_filter1d(points, sigma, axis=0, mode="nearest"))

    rail = smooth(section(wing))
    # Meet the bonnet across the car, leaving a slight step in height.
    rise = smooth(section(edge) - section(wing))

    def move(v):
        q = v @ basis
        s = q[:, 1]
        t = np.clip(s, station[0], station[-1])
        delta = (q[:, [0, 2]] - rail(t)) * [1., 1.6]
        # Carry the roll and wall together. Ease the correction out
        # over 75 mm of wing and away from the front corner.
        radius = np.linalg.norm(delta, axis=1)
        weight = 1 - ease((radius - .004) / .075)
        weight *= ease((s - station[0] + .020) / .020) * ease((-.610 - s) / .070)
        return v + (rise(t) * [1., .85] * weight[:, None]) @ basis[[0, 2]]

    return move, (backing(edge, basis), carrier(top.P.reshape(*top.shape, 3)[:, 0]))


def join_wings(heap):
    """Adjust the exterior pressings. Keep the measured cabin shell intact."""
    move, seals = movement()
    held = {}
    for finish in ("paint", "black", "within"):
        pieces = heap["body", finish]
        keep = []
        for sign in (-1, 1):
            side = np.array([sign, 1., 1.])
            # Identify the panels spanning the headlamp and front arch.
            matches = []
            for i, (v, n, f) in enumerate(pieces):
                x, y, z = (v * side).T
                if (x.min() > .50 and x.max() > .74 and y.max() > 1.
                        and y.min() < .8 and z.min() < -1.43 and z.max() > -.65):
                    matches.append(i)
            if len(matches) != 1:
                raise ValueError(f"Expected one VF 3 front wing in {finish} on side {sign}")
            i, = matches
            v, n, f = pieces[i]
            p = v * side
            moved = move(p)
            mask = np.any(moved != p, axis=1)
            # Transform normals with the inverse transpose. Estimate each
            # tangent by sampling 10 micrometres to either side.
            q = p[mask]
            jac = np.stack([(move(q + d) - move(q - d)) / .00002 for d in np.eye(3) * .00001], 1)
            if not len(q) or np.linalg.det(jac).min() < .8:
                raise ValueError("Check the VF 3 wing deformation")
            normal = np.linalg.solve(jac, (n[mask] * side)[:, :, None])[:, :, 0]
            out = n.copy()
            out[mask] = normal * side / np.linalg.norm(normal, axis=1, keepdims=True)
            pieces[i] = (moved * side, out, f)
            keep.append(moved[mask] * side)
        held[finish] = np.vstack(keep)
    heap["body", "within"].extend(seals)
    held["within"] = np.vstack([held["within"], *(piece[0] for piece in seals)])
    return held
