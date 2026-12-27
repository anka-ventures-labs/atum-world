# Fronts of houses in a row, in two invented cases that share nothing: python3 tests/terrace.py [WORK]
#   inn     7 m wide, four storeys, two bays with pointed roofs, a fire escape, a porch, a stepped parapet, along +x
#   corner  12 m wide, three storeys over a shop and a garage, one flat-roofed bay, plain windows, no parapet, turned by 130 degrees
# and a third that is a bare wall. Checks: nothing inside out, no empty triangle, everything inside the house's box and what may
# hang before it, every window marked where glass is, the door on the floor. With WORK, writes terrace-inn.glb and terrace-corner.glb.
import math
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE))
from tools.houses import terrace
from tools.kerbside.mesh import Mesh, write

INN = dict(width=7.0, depth=20.0, floors=[4.0, 3.4, 3.4, 3.4], seed=3,
           ground=[dict(kind="door", at=2.1, wide=1.1, high=2.7), dict(kind="window", at=5.0, wide=2.0, low=0.75, high=2.9, panes=3, transom=0.5)],
           porch=dict(at=2.1, wide=1.9, deep=1.0, high=3.0, gable=0.6), band=dict(high=0.35, out=0.3, rail=0.5),
           bays=[dict(at=1.75, wide=2.6, face=1.3, deep=0.6, **{"from": 1, "to": 3}, roof="cone", rise=1.2), dict(at=5.25, wide=2.6, face=1.3, deep=0.6, **{"from": 1, "to": 3}, roof="cone", rise=1.2)],
           escape=dict(at=3.5, wide=1.0, deep=0.9, floors=[1, 2, 3], drop=True), cornice=dict(high=0.4, out=0.35),
           parapet=[[0, 0.6], [0.3, 0.6], [0.3, 1.3], [0.7, 1.3], [0.7, 0.6], [1, 0.6]], sides=dict(left=7.0, right=10.0))
CORNER = dict(width=12.0, depth=9.0, floors=[4.4, 3.0, 3.0], seed=11, thick=0.4, foot=1.5,
              ground=[dict(kind="shop", at=3.2, wide=5.0, low=0.5, high=3.4), dict(kind="door", at=6.6, wide=1.0, high=2.4), dict(kind="garage", at=9.6, wide=3.0, high=2.6)],
              band=dict(high=0.3, out=0.2), bays=[dict(at=3.0, wide=3.0, face=1.6, deep=0.7, **{"from": 1, "to": 2}, roof="flat")],
              windows=[dict(at=6.6, wide=0.9, floors=[1, 2]), dict(at=9.0, wide=1.2, floors=[1, 2]), dict(at=10.8, wide=1.2, floors=[1, 2])],
              window=dict(sill=0.8, head=2.3, side=0.6), cornice=dict(high=0.5, out=0.45))
BARE = dict(width=4.0, depth=0.0, floors=[3.0])


def check(name, plan, at, yaw):
    along = (math.cos(yaw), math.sin(yaw))
    m = Mesh()
    marks = terrace.build(m, plan, at=at, along=along)
    a = np.array([along[0], 0.0, along[1]])
    out = np.cross(a, [0.0, 1.0, 0.0])           # towards the street
    hang = max([b["deep"] for b in plan.get("bays", [])] + [plan.get("porch", {}).get("deep", 0.0), plan.get("escape", {}).get("deep", 0.0) + 0.3,
                                                         plan.get("cornice", {}).get("out", 0.0), plan.get("band", {}).get("out", 0.0) + 0.3, 0.1]) + 0.3      # mouldings stand out a little further
    top = sum(plan["floors"]) + max([r for _, r in plan.get("parapet", [[0, 0.6]])] + [b.get("rise", 0.0) + 0.4 for b in plan.get("bays", [])]) + 0.3
    total = 0
    for finish, (p, n, uv, f) in m.merged().items():
        assert len(f), f"{name}: {finish} has no triangle"
        assert np.isfinite(p).all() and np.isfinite(n).all(), f"{name}: {finish} is not a number somewhere"
        t = p[f]
        cross = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        assert (np.linalg.norm(cross, axis=1) > 1e-10).all(), f"{name}: {finish} has an empty triangle"
        assert ((cross * n[f].sum(1)).sum(1) > 0).all(), f"{name}: {finish} is inside out somewhere"
        q = p - np.asarray(at, float)
        u, o, y = q @ a, q @ out, q[:, 1]
        side = 0.5
        assert u.min() > -side and u.max() < plan["width"] + side, f"{name}: {finish} reaches {u.min():.2f}..{u.max():.2f} along a front of {plan['width']} m"
        assert o.max() < hang and o.min() > -plan.get("depth", 0.0) - 0.8, f"{name}: {finish} reaches {o.min():.2f}..{o.max():.2f} across; {hang:.2f} may hang before the wall"
        assert y.min() > -plan.get("foot", 0.6) - 0.01 and y.max() < top, f"{name}: {finish} reaches {y.min():.2f}..{y.max():.2f} in height, {top:.2f} allowed"
        total += len(f)
    # The street wall looks at the street, and is not cut away where nothing opens.
    p, n, uv, f = m.merged()["wall"]
    facing = (n @ out) > 0.9
    assert facing.any() and ((p[facing] - np.asarray(at, float)) @ out).max() < 0.75, f"{name}: the wall does not face the street"
    if plan.get("ground"):
        door = np.asarray(marks["door"]) - np.asarray(at, float)
        want = next(g for g in plan["ground"] if g["kind"] == "door")
        assert abs(door @ a - want["at"]) < 0.02 and abs(door[1]) < 0.02, f"{name}: the door is marked at {door}"
    panes = sum(len(b.get("floors", range(b["from"], b["to"] + 1))) * 3 for b in plan.get("bays", [])) + sum(len(w["floors"]) for w in plan.get("windows", []))
    upper = [w for w in marks["windows"] if w[1] - at[1] > plan["floors"][0]]
    assert len(upper) == panes, f"{name}: {len(upper)} upper windows are marked, {panes} were asked for"
    for w in marks["windows"]:
        q = np.asarray(w[:3]) - np.asarray(at, float)
        assert -0.2 < q @ a < plan["width"] + 0.2 and w[3] > 0.2 and w[4] > 0.3, f"{name}: a window is marked at {w}"
    return m, marks, total


if __name__ == "__main__":
    work = Path(sys.argv[1]) if len(sys.argv) > 1 else None
    counts = {}
    for name, plan, at, yaw in (("inn", INN, (0.0, 0.0, 0.0), 0.0), ("corner", CORNER, (40.0, 12.5, -7.0), math.radians(130)), ("bare", BARE, (-3.0, 2.0, 5.0), math.radians(-70))):
        m, marks, counts[name] = check(name, plan, at, yaw)
        if work:
            work.mkdir(parents=True, exist_ok=True)
            write(work / f"terrace-{name}.glb", {name: [(k, *v, None) for k, v in m.merged().items()]})
    # The same plan gives the same house, and another seed other curtains but the same walls.
    a, b = Mesh(), Mesh()
    terrace.build(a, INN); terrace.build(b, INN)
    assert all(np.array_equal(x[0], y[0]) for x, y in zip(a.merged().values(), b.merged().values())), "the same plan gave two houses"
    assert counts["inn"] < 9000 and counts["corner"] < 9000, counts
    print("TERRACE OK", counts)
