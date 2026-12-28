"""What stands and lies along a kerb, on two invented grounds that share nothing: a road that falls by one in eight towards +x and
tilts across, and a level yard 300 m up. Everything lies on its ground, nothing is inside out or empty, and each thing has its size:
python3 tests/kerb_things.py"""
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.kerbside import things
from tools.kerbside.mesh import Mesh


def sound(name, m):
    for finish, (p, n, uv, f) in m.merged().items():
        assert len(f) and np.isfinite(p).all() and np.isfinite(n).all(), f"{name}: {finish} is empty or not a number"
        t = p[f]
        cross = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        assert (np.linalg.norm(cross, axis=1) > 1e-12).all(), f"{name}: {finish} has an empty triangle"
        assert ((cross * n[f].sum(1)).sum(1) > 0).all(), f"{name}: {finish} is inside out somewhere"
    return np.concatenate([v[0] for v in m.merged().values()])


def case(name, height, a, b):
    """A kerb from a to b: paint along it, a mended strip beside it, a driveway, two covers, a lid, a hydrant, a meter, a sign."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    long = float(np.linalg.norm(b - a))
    way = (b - a) / long
    left = np.array([way[1], -way[0]])           # on a map with x to the east and z to the south
    total = 0
    # What lies: never more than a finger over its ground, never under it.
    for what, make, room in (
            ("paint", lambda m: things.strip(m, "paint.red", a, b, 0.15, height, every=1.0), 0.02),
            ("mended", lambda m: things.strip(m, "road.new", a + left * 2, b + left * 2, 1.2, height, every=1.0, side=-0.5), 0.02),
            ("cover", lambda m: things.cover(m, *(a + way * 3 + left * 3), height), 0.02),
            ("lid", lambda m: things.lid(m, *(a + way * 5 - left * 1), height, yaw=0.4), 0.05)):
        m = Mesh()
        make(m)
        p = sound(f"{name} {what}", m)
        over = p[:, 1] - np.array([height(x, z) for x, _, z in p])
        assert over.min() > 0.0 and over.max() < room, f"{name}: the {what} lies {over.min():.3f}..{over.max():.3f} m over its ground"
        total += m.triangles()
    m = Mesh()
    things.strip(m, "paint.red", a, b, 0.15, height, every=1.0, side=-0.5)
    q = sound(f"{name} side", m)[:, [0, 2]] - a
    assert (q @ left).min() > -1e-6 and (q @ left).max() < 0.151 and (q @ way).max() < long + 1e-6, f"{name}: paint to the left of its line lies elsewhere"
    # A driveway: at the road's edge on the road, `deep` metres in on the pavement, a kerb higher.
    m = Mesh()
    things.apron(m, a + way * 6, a + way * 9, height, kerb=0.14, deep=1.0, wing=0.5)
    p = sound(f"{name} apron", m)
    into = (p[:, [0, 2]] - a) @ left
    over = p[:, 1] - np.array([height(x, z) for x, _, z in p])
    along = (p[:, [0, 2]] - a) @ way
    ramp = (along > 5.99) & (along < 9.01)          # beyond it the wings' far ends are the kerb's own top
    assert over[ramp & (into < 0.05)].max() < 0.02 and abs(over[into > 0.9].min() - 0.148) < 0.005 and into.max() < 1.01, f"{name}: the driveway rises {over.min():.3f}..{over.max():.3f}"
    assert abs(over[~ramp].max() - 0.148) < 0.005, f"{name}: the wings end {over[~ramp].max():.3f} m up, the kerb is 0.14"
    assert 5.49 < along.min() and along.max() < 9.51, f"{name}: the driveway's wings reach {along.min():.2f}..{along.max():.2f}"
    total += m.triangles()
    # What stands: on its foot, upright, of its size.
    for what, make, high, wide in (("hydrant", things.hydrant, 0.79, 0.45), ("meter", lambda m, x, y, z: things.parking_meter(m, x, y, z, yaw=1.1), 1.34, 0.2),
                                   ("sign", lambda m, x, y, z: things.sign(m, x, y, z, yaw=-2.0, tall=2.4), 2.4, 0.32)):
        x, z = a + way * 4 + left * 0.6
        y = height(x, z)
        m = Mesh()
        make(m, x, y, z)
        p = sound(f"{name} {what}", m)
        assert abs(p[:, 1].min() - y) < 1e-6 and abs(p[:, 1].max() - y - high) < 0.011, f"{name}: the {what} stands {p[:, 1].min() - y:.2f}..{p[:, 1].max() - y:.2f} m"
        assert np.hypot(p[:, 0] - x, p[:, 2] - z).max() < wide, f"{name}: the {what} is {np.hypot(p[:, 0] - x, p[:, 2] - z).max():.2f} m from its foot"
        total += m.triangles()
    # A stop sign looks where it is told to, and its red lies before its back. A bus stop's posts are where it says.
    to = np.array([way[0], way[1]])
    x, z = a + way * 7 + left * 0.6
    y = height(x, z)
    m = Mesh()
    things.stop_sign(m, x, y, z, to)
    p = sound(f"{name} stop sign", m)
    red, back = (np.concatenate([r[0] for r in m.parts[k]])[:, [0, 2]] @ to for k in ("stop.red", "stop.back"))
    assert red.min() > back.max() and 2.85 < p[:, 1].max() - y < 2.95, f"{name}: the stop sign's face {red.min() - back.max():.3f} m before its back, {p[:, 1].max() - y:.2f} m high"
    m = Mesh()
    feet = things.bus_stop(m, x, y, z, to, canopy=True, bench=True)
    p = sound(f"{name} bus stop", m)
    for fx, fz, thick in feet: assert (np.hypot(p[:, 0] - fx, p[:, 2] - fz) < thick).any(), f"{name}: no post at {fx:.1f}, {fz:.1f}"
    assert ((p[:, [0, 2]] - (x, z)) @ to).max() < 0.55, f"{name}: the bus stop stands in the road"
    m = Mesh()
    things.bin_(m, x, y, z)
    assert abs(sound(f"{name} bin", m)[:, 1].max() - y - 1.08) < 0.01
    return total


if __name__ == "__main__":
    counts = {"hill": case("hill", lambda x, z: 12.0 - x / 8 + 0.03 * z, (4.0, -2.0), (16.0, 3.0)),
              "yard": case("yard", lambda x, z: 300.0, (-50.0, 80.0), (-50.0, 68.0))}
    assert max(counts.values()) < 1200, counts
    # Plain colours folded into one surface: the same triangles, each point with its finish's colour, the rest untouched.
    from tools.kerbside.mesh import plain
    m = Mesh()
    things.hydrant(m, 0.0, 0.0, 0.0)
    things.sign(m, 2.0, 0.0, 0.0)
    whole = m.merged()
    folded = plain(whole, {"hydrant.body": "#ff0000", "hydrant.cap": "#0000ff", "meter.post": "#808080"})
    assert set(folded) == {"plain", "sign.face"} and folded["sign.face"][0] is whole["sign.face"][0], sorted(folded)
    p, n, uv, f = folded["plain"]
    assert len(f) == sum(len(whole[k][3]) for k in ("hydrant.body", "hydrant.cap", "meter.post")) and f.max() == len(p) - 1
    reds = (uv[:, 4:8] == [1, 0, 0, 1]).all(1)
    assert reds.sum() == len(whole["hydrant.body"][0]) and np.allclose(p[reds], whole["hydrant.body"][0]), "a point lost its colour"
    print("KERB THINGS OK", counts)
