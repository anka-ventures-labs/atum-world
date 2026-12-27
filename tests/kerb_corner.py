"""tools/kerbside with the houses of tools/houses/plain.py and yard.py: a bend under a high sun and a quay under a low one.

python3 tests/kerb_corner.py       seconds, no window

Faces look where their normals do, nothing is empty or outside its place, paint follows the ground and leaves gaps where it should, shadows fall away from the sun, and a place turned or moved is the same place.
"""

import json
import struct
import sys
import tempfile
from importlib.util import find_spec
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.houses import plain, yard  # noqa: E402
from tools.kerbside import light, paint, things  # noqa: E402
from tools.kerbside.mesh import Mesh, write  # noqa: E402

BEND = dict(kerb=[(-40, 9), (-25, 2), (-10, -5), (0, -8), (12, -7), (25, 0)], slope=(0.03, -0.05), latitude=34.0, day=-10.0, hours=(8.1, 12.5, 16.8),
            house=dict(at=[0, 6], yaw=0.55, parts=[dict(box=[-5, -4, 5, 4], roof="gable", way=0, eave=2.6, rise=1.4), dict(box=[5, -3, 10, 3], roof="flat", way=0, eave=2.4, rise=0)]))  # fmt: skip
QUAY = dict(kerb=[(-30, -4), (0, -4), (30, -4)], slope=(0.0, 0.0), latitude=59.9, day=-20.0, hours=(10.0, 12.0, 14.0),
            house=dict(at=[3, 7], yaw=0.0, parts=[dict(box=[-4, -5, 4, 5], roof="hip", way=0, eave=5.4, rise=2.0), dict(box=[-9, -2, -4, 3], roof="shed", way=1, eave=2.6, rise=0.8)]))  # fmt: skip


def draw(place):
    a, b = place["slope"]

    def height(p):
        p = np.asarray(p, float).reshape(-1, 2)
        return p[:, 0] * a + p[:, 1] * b

    m, kerb = Mesh(), paint.curve(place["kerb"])
    v = np.linspace(-45, 45, 46)
    gx, gz = np.meshgrid(v, v)
    m.grid("ground", np.stack([gx, height(np.c_[gx.ravel(), gz.ravel()]).reshape(gx.shape), gz], -1), np.stack([gx, gz], -1), (0, 1, 0))
    paint.ribbon(m, "paint.green", kerb[:20], 0.45, 2.05, height)
    paint.dashes(m, "paint.dash", kerb, 0.5, 2.0, height, 0.9, 0.95)
    paint.buffer(m, "paint.white", kerb[20:], 1.35, 2.15, height)
    paint.cyclist(m, "paint.white", kerb[12], kerb[13] - kerb[12], height)
    paint.arrow(m, "paint.white", kerb[16], kerb[17] - kerb[16], height, turn=-1)
    for p in paint.beside(kerb, 1.75)[::6]:
        things.flex_post(m, p[0], float(height(p)[0]), p[1])
    seats = [things.pole(m, x, float(height((x, -20))[0]), -20.0, 12.0, (0, 1), ((11.6, 2.4),))[0] for x in (-15.0, 15.0)]
    for u, w in zip(*seats):
        things.wire(m, u, w)
    things.street_lamp(m, 10.0, float(height((10, -12))[0]), -12.0, 8.0, (10.0, -9.0))
    boxes = plain.build(m, place["house"], 0.0, dict(doors=[[0, 2, 0.3]], garages=[[1, 2, 0.5]], holes=[[0, 0, -1, 0, 0.8, 2.0]], seed=3))
    at = np.array([-20.0, float(height((-20, 8))[0]), 8.0])
    for k, thing in enumerate((yard.wheeled_bin, yard.gable_vent, yard.meter, yard.lantern)):
        thing(m, at + [k * 1.5, 1.4 if k else 0, 0], 0.4)
    yard.downspout(m, at + [7, 0, 0], 2.4), yard.gutter(m, (-14, 8), (-10, 8), 2.4)
    return m, height, kerb, boxes


def sound(m, name):
    for finish, (p, n, uv, f) in m.merged().items():
        assert np.isfinite(p).all() and np.isfinite(uv).all(), f"{name} {finish}: not a number"
        assert abs(np.linalg.norm(n, axis=1) - 1).max() < 1e-3, f"{name} {finish}: normals"
        cross = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
        big = np.linalg.norm(cross, axis=1) > 1e-7
        assert big.mean() > 0.97, f"{name} {finish}: {1 - big.mean():.0%} empty faces"
        # glTF looks at the side from which a, b and c go against the clock.
        same = np.sum(cross[big] * n[f[big]].mean(1), 1) > 0
        assert same.mean() > 0.995, f"{name} {finish}: {1 - same.mean():.1%} faces look the wrong way"
        assert np.abs(p[:, [0, 2]]).max() < 60, f"{name} {finish}: outside of its place"


def main():
    # A square hipped roof ends at one point, with no ridge of its own.
    square = Mesh()
    plain.build(square, dict(at=[0, 0], yaw=0.4, parts=[dict(box=[-4, -4, 4, 4], roof="hip", way=0, eave=3, rise=2)]), 0, {})
    sound(square, "square")
    # The name in the README is a string.
    with tempfile.TemporaryDirectory() as folder:
        write(str(Path(folder) / "square.glb"), {"House": [(k, *v, None) for k, v in square.merged().items()]})
    for name, place in (("bend", BEND), ("quay", QUAY)):
        m, height, kerb, boxes = draw(place)
        sound(m, name)
        parts = m.merged()
        for finish in ("paint.green", "paint.dash", "paint.white"):
            p = parts[finish][0]
            up = p[:, 1] - height(p[:, [0, 2]])
            assert 0 < up.min() and up.max() < 0.03, f"{name} {finish}: {up.min():.3f} to {up.max():.3f} m over the road"

        def area(finish):
            p, _, _, f = parts[finish]
            return np.linalg.norm(np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]), axis=1).sum() / 2

        share = area("paint.dash") / (1.5 * paint.length(kerb))
        assert 0.4 < share < 0.57, f"{name}: dashes cover {share:.0%}"
        assert abs(area("paint.green") / (1.6 * paint.length(kerb[:20])) - 1) < 0.12
        assert len(boxes) == 2 and all(high > low for _, low, high in boxes)
        # Moved by a hundred metres it is the same place.
        far = Mesh()
        plain.build(far, dict(place["house"], at=[place["house"]["at"][0] + 100, place["house"]["at"][1]]), 0.0, dict(seed=3))
        near = Mesh()
        plain.build(near, place["house"], 0.0, dict(seed=3))
        for k, (p, *_) in near.merged().items():
            assert np.allclose(p + [100, 0, 0], far.merged()[k][0]), f"{name} {k}: another house elsewhere"
        shade = {}
        if find_spec("embreex"):
            tris = np.concatenate([p[f] for k, (p, _, _, f) in parts.items() if not k.startswith("paint")])
            rays = light.Rays(tris, place["latitude"], place["day"], place["hours"])
            east = [s[0] for s in rays.suns]
            assert east[0] > 0 > east[2] and all(0 < s[1] < 1 for s in rays.suns), f"{name}: the sun rises in the east"
            assert rays.suns[1][2] > 0, f"{name}: at noon it stands in the south"
            # Behind the house as seen from the sun there is shade, before it there is none, and close to a wall there is less sky.
            c, high = np.array(place["house"]["at"], float), 1.0
            for i, s in enumerate(rays.suns):
                flat = s[[0, 2]] / np.linalg.norm(s[[0, 2]])
                spots = np.stack([np.r_[c[0] - flat[0] * d, high, c[1] - flat[1] * d] for d in (7.0, -30.0)])
                got = rays.light(spots, np.tile([0, 1.0, 0], (2, 1)), 32)
                assert got[1, i] == 1, f"{name}: shade in the open at {place['hours'][i]}"
                if s[1] < 0.35:
                    assert got[0, i] == 0, f"{name}: no shade behind the house at {place['hours'][i]}"
            for k, (p, n, _, _) in parts.items():
                shade[k] = rays.light(p, n, 8)
                assert shade[k].min() >= 0 and shade[k].max() <= 1.0001
        with tempfile.TemporaryDirectory() as folder:
            size = write(Path(folder) / "a.glb", {"Place": [(k, *v, shade.get(k)) for k, v in parts.items()]})
            data = (Path(folder) / "a.glb").read_bytes()
            assert len(data) == size and data[:4] == b"glTF"
            told = json.loads(data[20 : 20 + struct.unpack("<I", data[12:16])[0]])
            assert [q["name"] for q in told["materials"]] == list(parts), "finishes keep their names"
        print(f"{name}: {m.triangles():,} triangles, {len(parts)} finishes, {size / 1e6:.1f} MB")
    print("PASS kerb corner" + ("" if find_spec("embreex") else ", without shadows: no embreex"))


if __name__ == "__main__":
    main()
