# Fronts of houses in a row, in two invented cases that share nothing: python3 tests/terrace.py [WORK]
#   inn     7 m wide, four storeys, two bays with pointed roofs, a fire escape, a porch, a stepped parapet, along +x
#   corner  12 m wide, three storeys over a shop and a garage, one flat-roofed bay, plain windows, no parapet, turned by 130 degrees
# and a third that is a bare wall. Then two invented streets of such houses out of tools/houses/row.py, once more as the shaders
# want them, and two houses with all that is screwed to a front. Checks: nothing inside out, no empty triangle, everything inside the house's box and what may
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
                                                         plan.get("cornice", {}).get("out", 0.0), plan.get("band", {}).get("out", 0.0) + 0.3, 0.1] + [g["awning"].get("out", 1.1) for g in plan.get("ground", []) if g.get("awning")]) + 0.3      # mouldings stand out a little further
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


def rows():
    """Two invented streets dressed by row.py: one that falls by a metre in ten, askew, with shops; one level with garages and no bays."""
    from tools.houses import row

    def street(start, yaw, widths, heights, fall, uses):
        a, d, out = np.asarray(start, float), np.array([math.cos(yaw), math.sin(yaw)]), []
        for i, (w, h) in enumerate(zip(widths, heights)):
            b = a + d * w
            out.append(dict(id=f"h{i}", a=a.tolist(), b=b.tolist(), height=h, use=uses[i % len(uses)], ya=20.0 - fall * float((a - start) @ d), yb=20.0 - fall * float((b - start) @ d)))
            a = b
        return out

    hill = street((5.0, -3.0), math.radians(25), [6.0, 7.5, 14.0, 2.0, 22.0, 4.2], [11.0, 14.5, 4.6, 9.0, 18.0, 7.8], 0.1, ["retail", None])
    flat = street((-40.0, 60.0), math.radians(200), [8.0, 8.0, 9.5], [7.2, 10.4, 7.5], 0.0, [None])
    total = 0
    for name, fronts, style in (("hill", hill, dict(palettes=["cream", "rose", "sage"], uses={"retail": {"shop": 1}}, out=0.32)),
                                ("flat", flat, dict(palettes=["grey"], kinds={"flat": 1}, ground_use={"garage": 1}, escape=0.0, detail="near"))):
        houses = row.plans(fronts, style, seed=5)
        assert len(houses) == sum(math.dist(f["a"], f["b"]) >= 2.4 for f in fronts), f"{name}: {len(houses)} houses"
        m = Mesh()
        marks = row.build(m, houses)
        for h, f in zip(houses, [f for f in fronts if math.dist(f["a"], f["b"]) >= 2.4]):
            p, at = h["plan"], np.asarray(h["at"])
            assert abs(sum(p["floors"]) - max(f["height"], 3.0)) < 0.01, f"{name} {h['id']}: {sum(p['floors'])} m high, the town says {f['height']}"
            door = np.asarray(marks[h["id"]]["door"])
            share = float((door[[0, 2]] - np.asarray(f["a"])) @ np.asarray(h["along"])) / p["width"]
            assert abs(door[1] - (f["ya"] + (f["yb"] - f["ya"]) * share)) < 0.03, f"{name} {h['id']}: the door's sill is not on the pavement"
            for g in p["ground"]:
                # No opening begins below the pavement where it stands, and a garage is level with it.
                low = min(f["ya"] + (f["yb"] - f["ya"]) * (g["at"] + e * g["wide"] / 2) / p["width"] for e in (-1, 1)) - at[1]
                high = max(f["ya"] + (f["yb"] - f["ya"]) * (g["at"] + e * g["wide"] / 2) / p["width"] for e in (-1, 1)) - at[1]
                if g["kind"] == "garage": assert high < 0.13 and low > -0.26, f"{name} {h['id']}: a garage {low:.2f}..{high:.2f} m off the pavement"
                elif g["kind"] != "door": assert g["low"] > high, f"{name} {h['id']}: a {g['kind']} begins under the pavement"
            assert 0.4 < g["at"] < p["width"] - 0.4
        again = Mesh()
        row.build(again, row.plans(list(reversed(fronts)), style, seed=5))
        assert again.triangles() == m.triangles(), f"{name}: the order of the fronts changed the houses"
        names = set(m.merged())
        # As one finish that points into a picture of the palettes: the same triangles, and every corner on a point of that picture.
        one, known = Mesh(), sorted({h["palette"] for h in houses})
        row.build(one, houses, palettes=known)
        assert one.triangles() == m.triangles() and not any("@" in k for k in one.merged()), sorted(one.merged())
        uv = one.merged()["paint"][2]
        assert set(np.round(uv[:, 0] * len(row.PAINTED) - 0.5, 6)) <= set(range(len(row.PAINTED))) and set(np.round(uv[:, 1] * len(known) - 0.5, 6)) == set(range(len(known))), "paint points beside the picture"
        assert all(f"wall@{c}" in names for c in {h["palette"] for h in houses}), names
        if name == "flat": assert not any("bays" in h["plan"] or "escape" in h["plan"] for h in houses) and any(g["kind"] == "garage" for h in houses for g in h["plan"]["ground"])
        if name == "hill": assert all(g["kind"] in ("door", "shop") for h in houses[::2] for g in h["plan"]["ground"]) and m.triangles() / len(houses) < 4000, m.triangles()
        total += m.triangles()
        # For the shaders: houses that are near, or far and `shaded`, go into a mesh of their own, where each point of the paint says
        # how high it lies and how far under a ledge, in which palette and of what the wall is, and every window is one quad.
        told = row.plans(fronts, style | dict(shaded=True, skins={"boards": 1, "brick": 1}, fixed={fronts[0]["id"]: {"skin": "smooth"}}), seed=5)
        rest, close = Mesh(), Mesh()
        seen = row.build(rest, told, palettes=known, near=close)
        assert not rest.triangles() and set(close.merged()) >= {"paint", "window"}, (rest.triangles(), sorted(close.merged()))
        assert not any(k.startswith("window.") for k in close.merged()), sorted(close.merged())
        p, n, uv, f = close.merged()["paint"]
        assert uv.shape[1] == 8, uv.shape
        wall = np.isclose(uv[:, 4], (row.PAINTED.index("wall") + 0.5) / len(row.PAINTED))
        skins = set(np.round(uv[wall, 6], 3))
        assert skins <= set(row.SKINS.values()) and row.SKINS["smooth"] in skins and len(skins) > 1, skins
        assert (uv[~wall, 6] == 0).all() and (uv[:, 7] >= 0).all() and (uv[:, 7] < 1).all(), "only walls have a skin, and the seed is a share"
        street = wall & (uv[:, 2] > 0)
        assert street.any() and (uv[street, 2] >= 0.99).all() and (uv[street, 3] >= 0.99).all(), "a wall that lies under its own foot or over its own ledge"
        p, n, uv, f = close.merged()["window"]
        panes = sum(len(v["windows"]) for v in seen.values())
        assert uv.shape[1] == 8 and len(f) >= 2 * panes, (uv.shape, len(f), panes)
        assert (uv[:, 2] > 0.2).all() and (uv[:, 3] > 0.2).all() and set(np.unique(uv[:, 5])) <= {0.0, 1.0} and (uv[:, 7] == 1).all(), "a window does not say its size, or whether a lamp burns"
        assert (uv[:, 0] <= uv[:, 2] + 1e-6).all() and (uv[:, 1] <= uv[:, 3] + 1e-6).all() and uv[:, :2].min() >= -1e-6, "a window's metres run past its size"
        total += close.triangles()
    return total


def fitted():
    """Two invented houses with everything that is screwed to a front: a low shop with an awning and a door in an alcove, a tall
    house with garages. Then the same written to a file, to see that the second coordinates and the colours arrive."""
    import json, struct, tempfile
    shop = dict(width=9.0, depth=6.0, floors=[3.8, 3.0], seed=2, reveal=0.25, brackets=0.7,
                ground=[dict(kind="shop", at=2.6, wide=3.6, low=0.5, high=3.0, awning=dict(out=1.2, drop=0.5)), dict(kind="door", at=6.4, wide=1.1, high=2.4, recess=0.9, step=0.15)],
                windows=[dict(at=2.0, wide=1.2, floors=[1]), dict(at=6.5, wide=1.2, floors=[1])], cornice=dict(high=0.4, out=0.3),
                fittings=[dict(kind="pipe", at=8.6), dict(kind="meter", at=7.6), dict(kind="standpipe", at=5.2), dict(kind="plate", at=5.55)])
    tall = dict(width=7.5, depth=5.0, floors=[3.0, 2.9, 2.9, 2.9], seed=9, brackets=0,
                ground=[dict(kind="garage", at=1.9, wide=2.6, high=2.3), dict(kind="garage", at=5.6, wide=2.6, high=2.3, panels=6)],
                windows=[dict(at=2.0, wide=1.1, floors=[1, 2, 3])], fittings=[dict(kind="pipe", at=0.3)])
    counts = {}
    for name, plan, at, yaw in (("shop", shop, (3.0, 1.0, -2.0), math.radians(40)), ("tall", tall, (-20.0, 7.0, 9.0), math.radians(-115))):
        m, marks, counts[name] = check(name, plan | dict(ground=plan["ground"] + ([] if name == "shop" else [dict(kind="door", at=3.75, wide=0.9, high=2.2)])), at, yaw)
        got = m.merged()
        if name == "shop":
            assert {"awning", "pipe", "brass", "step", "window"} <= set(got), sorted(got)
            along = np.array([math.cos(yaw), 0, math.sin(yaw)]); out = np.cross(along, [0, 1, 0])
            reach = ((got["awning"][0] - np.asarray(at)) @ out).max()
            assert 1.1 < reach < 1.3, f"the awning reaches {reach:.2f} m"
            back = ((got["step"][0] - np.asarray(at)) @ out).min()
            assert back < -0.5, f"the alcove's step goes {back:.2f} m in"
        else:
            assert len(marks["garages"]) == 2 and "pipe" in got, marks.get("garages")
            for g in marks["garages"]: assert abs(g[1] - at[1]) < 0.05, g
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "house.glb"
            write(path, {name: [(k, *v, None) for k, v in got.items()]})
            raw = path.read_bytes()
            head = json.loads(raw[20: 20 + struct.unpack("<I", raw[12:16])[0]])
            kinds = {head["materials"][q["material"]]["name"]: set(q["attributes"]) for q in head["meshes"][0]["primitives"]}
            assert {"TEXCOORD_1", "COLOR_0"} <= kinds["window"] and "TEXCOORD_1" in kinds["wall"] and "COLOR_0" not in kinds["pipe"], kinds
    return counts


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
    counts["rows"] = rows()
    counts |= fitted()
    print("TERRACE OK", counts)
