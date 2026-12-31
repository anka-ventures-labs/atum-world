"""Small houses out of a laser survey, whole, and their gardens, in two places that have nothing in common: python3 tests/homes.py WORK

    flat    a level street of a sunny town at 17 points a square metre: a hip roof, an L of two gables with a chimney, a flat roof with a lower part, a garage
    steep   one in five, 9 points a square metre and a datum of its own: clay tiles on a gable of two storeys, a porch on posts, a low shed

WORK holds the towns of tests/traced.py. Leaves WORK/homes_flat and WORK/homes_steep for tests/anka_homes.gd, and WORK/gardens_avenue and WORK/gardens_lane."""
import json
import sys
from pathlib import Path

import numpy as np
import shapely
import shapely.affinity
from shapely.geometry import LineString, Point, Polygon, box

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.houses import homes, planes
from tools.kerbside.mesh import write
from tools.streets import gardens

work = Path(sys.argv[1])


def hip(w, l, eave, pitch):
    """Four slopes over a rectangle, the ridge along its longer side."""
    return lambda x, z: eave + pitch * np.minimum(w / 2 - abs(x), l / 2 - abs(z))


def gable(w, l, eave, pitch): return lambda x, z: eave + pitch * (w / 2 - abs(x))


def level(high): return lambda x, z: np.full(np.shape(x), float(high))


# Each house: where, how it is turned, and its roofs [middle x, middle z, wide, long, height over its floor there].
FLAT = [dict(at=(0, 0), yaw=0.3, roofs=[(0, 0, 9, 13, hip(9, 13, 2.9, 0.36))], slopes=4),
        dict(at=(24, 2), yaw=0.3, roofs=[(0, 0, 8, 14, gable(8, 14, 2.8, 0.45)), (-4.1, 4, 8.2, 5, lambda x, z: 2.8 + 0.45 * (2.5 - abs(z)))], slopes=4, stack=(1.2, -4.0, 0.8, 0.8, 6.0)),
        dict(at=(49, 0), yaw=0.3, roofs=[(0, 0, 9, 12, level(6.2)), (0, 9.2, 9, 6, level(3.2))], slopes=2),
        dict(at=(26, -22), yaw=0.3, roofs=[(0, 0, 6, 6.4, level(2.8))], slopes=1)]
STEEP = [dict(at=(0, 0), yaw=-0.7, roofs=[(0, 0, 8.4, 12, gable(8.4, 12, 5.8, 0.3))], slopes=2, porch=(0, -7.4, 6, 2.8, 1.8)),
         dict(at=(26, 6), yaw=-0.7, roofs=[(0, 0, 5, 7, gable(5, 7, 3.1, 0.25))], slopes=2)]


def survey(rows, ground, dense, datum, dice):
    x, z = dice.uniform(-30, 75, (2, int(105 * 105 * dense)))
    y = ground(x, z)
    for h in rows:
        c, s = np.cos(h["yaw"]), np.sin(h["yaw"])
        u, v = ((x - h["at"][0]) * c + (z - h["at"][1]) * s), (-(x - h["at"][0]) * s + (z - h["at"][1]) * c)
        floor = float(ground(*h["at"]))
        more = [(p[0], p[1], p[2], p[3], level(p[4])) for p in [h["porch"]]] if "porch" in h else []
        if "stack" in h: more.append((*h["stack"][:4], level(h["stack"][4])))
        for mx, mz, w, l, high in (*h["roofs"], *more):
            on = (abs(u - mx) < w / 2) & (abs(v - mz) < l / 2)
            y[on] = np.maximum(y[on], floor + high(u[on] - mx, v[on] - mz))
    return x, y + datum + dice.normal(0, 0.02, len(x)), z


def inside(tri, shape): return shapely.contains_xy(shape, tri[:, 0], tri[:, 2])


def estate(name, yaw, wide, long, gap, lane, dice):
    """A court of small houses that one builder put up, on both sides of a lane, two of them joined and one below a tree, beside a street where everybody built for themselves."""
    c, s = np.cos(yaw), np.sin(yaw)
    put = lambda x, z, w, l: shapely.affinity.affine_transform(box(x - w / 2, z - l / 2, x + w / 2, z + l / 2), [c, -s, s, c, 300.0, -120.0])
    court = [put((k % 8) * (wide + gap) + (lane if k % 8 > 4 else 0), (k // 8) * (long + gap), wide + dice.uniform(-0.3, 0.3), long + dice.uniform(-1, 1)) for k in range(24)]
    court[9] = court[9].union(court[10]).convex_hull
    street = [put(k * 13.0, -(long + 14), dice.uniform(7.5, 12), dice.uniform(10, 16)) for k in range(9)]
    light = [(0.3 + dice.uniform(-0.03, 0.03),) * 3 for _ in court] + [(dice.uniform(0.05, 0.5),) * 3 for _ in street[:-1]] + [None]
    light[3] = (0.17,) * 3
    pitch = [0.34 + dice.uniform(-0.04, 0.04) for _ in court] + [*dice.uniform(0.15, 0.6, len(street) - 1), 0.0]
    got = planes.estates(court + street, light, pitch)
    assert len(set(got[:24].tolist())) == 1 and got[0] >= 0 and (got[24:] != got[0]).sum() >= 8, f"{name}: {got.tolist()}"
    assert (planes.estates(court[:4] + street, light[:4] + light[24:], pitch[:4] + pitch[24:]) == -1).all(), f"{name}: four are no estate"
    print(name, "an estate of", 24, "houses, and", len(street), "beside it that are none")



def hidden(name, yaw, wide, long, eave, pitch, floor):
    """One of them that a tree hid: out of its outline and what its fellows are like comes the house that the survey would have found."""
    c, s = np.cos(yaw), np.sin(yaw)
    ring = np.array([(-wide / 2, -long / 2), (wide / 2, -long / 2), (wide / 2, long / 2), (-wide / 2, long / 2)]) @ np.array([[c, s], [-s, c]]) + (40, 7)
    one = planes.hipped(ring.tolist(), eave, pitch, floor)
    turn = np.array([[np.cos(one["yaw"]), -np.sin(one["yaw"])], [np.sin(one["yaw"]), np.cos(one["yaw"])]])
    out = [shapely.affinity.affine_transform(r["shape"], [*turn.ravel(), *one["at"]]) for r in one["roofs"]]
    assert abs(sum(o.area for o in out) - wide * long) < 1e-6 and shapely.unary_union(out).buffer(1e-6).symmetric_difference(Polygon(ring)).area < 1e-3, f"{name}: another place than its outline"
    high = [np.asarray(r["shape"].exterior.coords) @ np.asarray(r["plane"][:2]) + r["plane"][2] for r in one["roofs"]]
    assert abs(min(h.min() for h in high) - floor - eave) < 1e-9 and all(abs(h.max() - floor - eave - pitch * min(wide, long) / 2) < 1e-9 for h in high), f"{name}: {high}"
    drawn = homes.Drawn()
    told = homes.draw(drawn, one, lambda x, z: np.full(np.shape(x), float(floor)), dict(homes.LOOK, seed=3))
    assert told and len(told["outline"]) == 1 and drawn.base.triangles() > 50, f"{name}: nobody could draw it"


hidden("bungalow", 0.55, 6.0, 15.0, 2.7, 0.33, 45.0)
hidden("cabin", -1.2, 7.0, 4.2, 2.2, 0.6, 0.0)

estate("bungalows", 0.55, 6.0, 15.0, 2.8, 20.0, np.random.default_rng(1))
estate("cabins", -1.2, 4.2, 7.0, 4.5, 9.0, np.random.default_rng(2))


def case(name, rows, ground, dense, datum, cover):
    dice = np.random.default_rng(4)
    x, y, z = survey(rows, ground, dense, datum, dice)
    soil = lambda px, pz: np.asarray(ground(np.asarray(px, float), np.asarray(pz, float)), float) + datum
    corners = [np.array([[-6, -7], [6, -7], [6, 7], [-6, 7]]) @ np.array([[np.cos(h["yaw"]), np.sin(h["yaw"])], [-np.sin(h["yaw"]), np.cos(h["yaw"])]]) + h["at"] for h in rows]
    found = planes.houses(x, y, z, soil, [(str(i), r.tolist()) for i, r in enumerate(corners)])
    assert len(found) == len(rows), f"{name}: {len(found)} houses of {len(rows)}"
    # What the laser met beside a house and nobody could tell from a roof is none of it: two square metres at the kerb would stand in the way. A small porch at its wall is, and so is a shed that is all there is.
    one = max(found, key=lambda f: sum(r["shape"].area for r in f["roofs"]))
    a, b, c, e = shapely.unary_union([r["shape"] for r in one["roofs"]]).bounds
    bush, porch = ({"shape": q} for q in (box(c + 2, b, c + 3.4, b + 1.5), box(c - 0.02, b + 1, c + 1.4, b + 2.5)))
    kept = planes.standing([r["shape"] for r in (*one["roofs"], bush, porch)])
    assert kept == [True] * len(one["roofs"]) + [False, True] and planes.standing([bush["shape"]]) == [True], f"{name}: {kept} of {len(one['roofs'])} roofs, a bush and a porch"
    drawn, told = homes.Drawn(), []
    for h in rows:
        one = min(found, key=lambda f: np.hypot(*(np.asarray(f["at"]) - h["at"])))
        assert one["id"] is not None, f"{name}: a house of the map lost its name"
        assert one["true"] > 0.9, f"{name}: {one['true']:.2f} of the survey lies on the roofs"
        large = [r for r in one["roofs"] if r["shape"].area > 3 and np.hypot(*r["plane"][:2]) < 1]
        want = h["slopes"] + ("porch" in h)
        assert want <= len(large) <= want + 1, f"{name}: {len(large)} slopes instead of {want}"
        area = sum(r["shape"].area for r in one["roofs"])
        real = shapely.unary_union([box(r[0] - r[2] / 2, r[1] - r[3] / 2, r[0] + r[2] / 2, r[1] + r[3] / 2) for r in (*h["roofs"], *([h["porch"]] if "porch" in h else []))]).area
        assert abs(area / real - 1) < 0.08, f"{name}: a roof of {area:.0f} square metres that has {real:.0f}"
        # Its walls run as they were built, to a degree or a quarter turn.
        off = np.degrees(one["yaw"] - h["yaw"]) % 90
        assert min(off, 90 - off) < 1.2, f"{name}: turned by {off:.1f} degrees"
        if "stack" in h:
            assert len(one["stacks"]) == 1 and abs(one["stacks"][0][4] - h["stack"][4] - float(soil(*h["at"]))) < 0.15, f"{name}: chimneys {one['stacks']}"
        else: assert not one["stacks"], f"{name}: a chimney that is none"
        small = real < 45
        look = dict(kind="shed" if small else "spanish" if cover == "tile" else "bungalow", front=0, roof=(cover, (0.2, 0.1, 0.07)), seed=int(real), stacks=one["stacks"])
        # On the level street everything that a front can have, on the slope a gable over the door and a second street beside the house.
        if not small: look.update(dict(porch="shed", bay=True, shutters=(0.05, 0.1, 0.08), cloth=(0.3, 0.06, 0.04), base=("brick", (0.28, 0.11, 0.07), 0.55), room=7.0) if name == "flat" else dict(porch="gable", seen=(1,), room=3.4))
        if small: look["garage_at"] = (np.asarray(h["at"]) + [0, 8]).tolist()
        before = drawn.base.triangles()
        got = homes.draw(drawn, one, soil, look)
        again = homes.Drawn()
        homes.draw(again, one, soil, look)
        assert again.base.triangles() == drawn.base.triangles() - before, f"{name}: another house from the same numbers"
        assert len(got["gates"]) == small and len(got["doors"]) == (not small), f"{name}: {len(got['doors'])} doors, {len(got['gates'])} gates"
        told.append(got)
    palette, picture = homes.paints([drawn])
    groups = {}
    for part, mesh in (("base", drawn.base), ("fine", drawn.fine)):
        surfaces = drawn.surfaces(mesh, palette, picture.shape[0])
        assert set(surfaces) <= {"paint", "roofing", "glass"}, f"{name}: {set(surfaces)}"
        groups[f"0_0/{part}"] = [(finish, *row, None) for finish, row in surfaces.items()]
    where = {finish: row for finish, *row, _ in groups["0_0/base"]}
    # Every pane is in a wall and over the ground, every slope is over the ground, and no wall reaches out over its roof.
    p, n, uv, f = where["glass"]
    assert len(f) >= 2 * 4 * len([t for t in told if t["doors"]]), f"{name}: {len(f) // 2} panes"
    assert (p[:, 1] > soil(p[:, 0], p[:, 2]) + 0.25).all(), f"{name}: a window in the ground"
    rim = shapely.unary_union([Polygon(r).exterior for t in told for r in t["outline"]])
    stands = np.array([rim.distance(Point(a, b)) for a, b in p[::4, [0, 2]]])
    assert stands.max() < 0.35, f"{name}: a window {stands.max():.2f} m from every wall that is told"
    # A bay is part of the house: nobody walks behind its glass.
    for t in told:
        if "bay" not in t: continue
        bay, whole = Polygon(t["bay"]), Polygon(t["outline"][0])
        assert bay.area > 0.8 and whole.contains(bay.buffer(-0.02)), f"{name}: a bay outside the outline of its house"
        assert sum(bay.exterior.distance(Point(a, b)) < 0.1 for a, b in p[::4, [0, 2]]) >= 3, f"{name}: a bay without three panes"
        out = [k for k in range(4) if whole.exterior.distance(LineString([t["bay"][k], t["bay"][(k + 1) % 4]]).centroid) < 0.02]
        assert len(out) == 3 and all(min(LineString([w[:2], w[2:4]]).hausdorff_distance(LineString([t["bay"][k], t["bay"][(k + 1) % 4]])) for w in t["walls"]) < 0.02 for k in out), f"{name}: a side of a bay that stops nobody"
    if name == "flat": assert any("bay" in t for t in told), "no wall was long enough for a bay"
    q, _, over, g = where["roofing"]
    # Every roof, also the small one over the door, has the colour of its house and nothing in the numbers before it.
    known = np.array([(*np.sqrt(tone), homes.COVERS[what]) for what, tone in {(cover, (0.2, 0.1, 0.07)), ("felt", (0.2, 0.1, 0.07)), homes.LOOK["flat"], homes.LOOK["roof"]}])
    away = np.abs(over[:, None, 4:8] - known[None]).max(2).min(1)
    assert away.max() < 0.02 and not over[:, 2:4].any(), f"{name}: roofs of colours that nobody asked for: {np.unique(over[away >= 0.02, 2:8].round(2), axis=0)[:3].tolist()}"
    assert (q[:, 1] > soil(q[:, 0], q[:, 2]) + 1.9).all(), f"{name}: a roof on the ground"
    p, _, uv, f = where["paint"]
    assert (uv[:, 4:6] > 0).all() and (uv[:, 4:6] < 1).all() and picture.max() > 0, f"{name}: a paint without a place"
    ends = np.array([w[k:k + 2] for t in told for w in t["walls"] for k in (0, 2)])
    for t in told:
        assert len(t["outline"]) == 1 and len(t["outline"][0]) <= (13 if "bay" in t else 9), f"{name}: an outline of {[len(r) for r in t['outline']]} corners"
        for c in t["outline"][0]: assert np.hypot(*(ends - c).T).min() < 0.12, f"{name}: a corner without a wall at {c}"
    # A town that has these outlines already is told no wall twice, one that has never heard of them all of them.
    walls = [w for t in told for w in t["walls"]]
    assert homes.lacking(walls, []) == walls and not homes.lacking(walls, [r for t in told for r in t["outline"]]), f"{name}: walls told twice"
    assert homes.lacking(walls, told[0]["outline"]) == [w for t in told[1:] for w in t["walls"]], f"{name}: the walls of the wrong houses"
    # A garden wall that begins behind a house: the town has what stands there, and only the rest of it is told.
    house = [[0, 0], [8, 0], [8, 5], [0, 5]]
    assert np.allclose(homes.lacking([[2, 5.1, 12, 5.1, 3.0], [12, 5.1, 2, 5.1, 3.0], [-4, 2, 11, 2, 1.0], [20, 0, 24, 0, 2.0]], [house]),
                       [[8.28, 5.1, 12, 5.1, 3.0], [12, 5.1, 8.28, 5.1, 3.0], [-4, 2, -0.3, 2, 1.0], [8.3, 2, 11, 2, 1.0], [20, 0, 24, 0, 2.0]], atol=0.02), f"{name}: the piece of a wall that the town has is told again"
    out = work / ("homes_" + name)
    out.mkdir(exist_ok=True)
    write(out / "homes.glb.bin", groups)
    (out / "homes.json").write_text(json.dumps({"version": 1, "palette": picture.ravel().tolist(), "walls": [[round(float(v), 2) for v in w] for t in told for w in t["walls"]]}))
    print(f"PASS homes, {name}: {len(told)} houses, {sum(len(h['roofs']) for h in found)} slopes, {drawn.base.triangles()} + {drawn.fine.triangles()} triangles, {len(palette)} paints")


def garden(name):
    """A house beside a street that is there already: its drive and its path run straight to it, and the kerb goes down."""
    kinds = gardens.Kinds(work / name)
    ids = [tuple(map(int, f.name.split(".")[0].split("_")[1:])) for f in sorted((work / name).glob("s_*.glb.bin"))]
    size = kinds.size
    for way in ((0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)):
        for x, z in ((i * size + a, j * size + b) for i, j in ids for a in np.arange(8, size - 8, 4) for b in np.arange(8, size - 8, 4)):
            if kinds(x, z)[0] != "ground": continue
            walk, road = gardens.ray(kinds, (x, z), way, 20)
            if walk is None or road is None or not 5 < walk < 12: continue
            # No side street before the house, either.
            beside = [gardens.ray(kinds, (x - way[1] * s, z + way[0] * s), way, 20) for s in (-7, -3, 4.5, 7)]
            if all(None not in b and abs(b[0] - walk) < 1.5 and abs(b[1] - road) < 1.5 for b in beside): break
        else: continue
        break
    else: raise AssertionError(name + ": no ground beside a street")
    way, side = np.array(way), np.array([-way[1], way[0]])
    at = np.array([x, z])
    ring = [at + side * a - way * b for a, b in ((-7, 0), (7, 0), (7, 9), (-7, 9))]
    house = dict(outline=[[p.tolist() for p in ring]], gates=[[*(at + side * 4.5), *way, 2.7, 0.0]], doors=[[*(at - side * 3 + way * 1.4), *way, 1.7, 0.0]])
    # The survey saw grass everywhere in front of the house, and nothing on the other side of the street.
    seen = lambda px, pz: np.stack([np.hypot(px - x, pz - z) < 18, np.zeros(np.shape(px)), np.zeros(np.shape(px))], -1).astype(float)
    plan = gardens.plan(kinds, [house], seen)
    assert len(plan["drives"]) == len(plan["paths"]) == len(plan["aprons"]) == 1, f"{name}: {len(plan['drives'])} drives, {len(plan['paths'])} paths, {len(plan['aprons'])} kerbs"

    def edge(p):
        """Metres that a place lies inside a lawn, a bed and paving."""
        i, j = int(p[0] // size), int(p[1] // size)
        a = plan["sections"][i, j]
        return (a[int((p[1] - j * size) / gardens.CELL), int((p[0] - i * size) / gardens.CELL)] / 255.0 - 0.5) * 2 * gardens.REACH
    drive, path = at + side * 4.5, at - side * 3
    for t in np.arange(0.5, walk - 1.5, 0.5):
        assert edge(drive + way * t)[2] > 0.5, f"{name}: a gap in the drive {t} m from its gate"
        assert edge(drive + way * t + side * 2.4)[2] < 0, f"{name}: a drive that spreads"
    for t in np.arange(1.6, walk - 1.5, 0.5): assert edge(path + way * t)[2] > 0.2, f"{name}: a gap in the path"
    assert edge(at + way * 0.4)[1] > 0 and edge(at + way * (walk - 1.5))[0] > 0, f"{name}: no bed along the wall, or no lawn before it"
    kerb = plan["aprons"][0]
    assert kinds(*(np.array(kerb["at"]) + way * 0.4))[0] in gardens.ROADS, f"{name}: a lowered kerb that is not at the street"
    # The strip between the kerb and those who walk: grass beside the house, stone with a bed round one trunk elsewhere. A narrow pavement has none.
    broad = road - walk
    trunk = at + way * (road - 0.9) + side * 22
    strip = lambda px, pz: np.stack([np.hypot(px - x, pz - z) < 18, np.zeros(np.shape(px)), np.hypot(px - x, pz - z) >= 18], -1).astype(float)
    green = gardens.plan(kinds, [house], seen, verge=strip, trees=[trunk.tolist()])
    plan_, plan = plan, green
    lies = [edge(at + way * (road - 0.7) + side * s)[0] for s in np.arange(-1.0, 2.0, 0.25)]
    walked = [edge(at + way * (walk + 0.6) + side * s)[:2].max() for s in np.arange(-6.0, 6.0, 0.5)]
    assert max(walked) < 0, f"{name}: something grows where people walk"
    if broad > 2.5:
        assert min(lies) > 0, f"{name}: no grass at the kerb of a pavement {broad:.1f} m wide: {lies}"
        assert edge(drive + way * (road - 0.7))[0] < 0, f"{name}: grass across the drive"
        if (kinds(*(trunk[:, None] + way[:, None] * [-0.3, 0.3])) == "pavement").all(): assert len(plan["strips"]) and np.hypot(*(plan["strips"] - trunk).T).max() < 1.1, f"{name}: a bed that is not round the trunk"
    else: assert len(plan["strips"]) == 0 and kinds(*(at + way * (road + 0.5)))[0] in gardens.ROADS and edge(at + way * (road + 0.5))[0] < 0, f"{name}: something grows at a kerb with {broad:.1f} m beside it"
    print(f"PASS verge, {name}: a pavement of {broad:.1f} m, {len(plan['strips'])} places for low shrubs")
    # A hedge or a wall across the way: nobody drives or walks through it. One that ends beside the drive is in nobody's way.
    line = lambda a, b, t: LineString([(at + side * a + way * t).tolist(), (at + side * b + way * t).tolist()]).buffer(0.4)
    counts = lambda *rows: tuple(len(gardens.plan(kinds, [house], seen, barriers=rows)[k]) for k in ("drives", "aprons", "paths"))
    assert counts(line(2, 8, 4)) == (0, 0, 1), f"{name}: a drive through a hedge: {counts(line(2, 8, 4))}"
    assert counts(line(-6, -1, 4)) == (1, 1, 0), f"{name}: a path through a wall: {counts(line(-6, -1, 4))}"
    assert counts(line(-1.2, 1.8, 4), line(7.5, 12, 4)) == (1, 1, 1), f"{name}: neither is left out for a hedge that ends beside it"
    # What counts is what is drawn: a broad gate has a broad drive, and the slabs over the strip at the kerb are a path too.
    broad_gate = dict(house, gates=[[*(at + side * 4.0), *way, 4.9, 0.0]])
    beside = [LineString([(at + side * (4.0 + s * 2.4) + way * 1).tolist(), (at + side * (4.0 + s * 2.4) + way * (walk - 1)).tolist()]).buffer(0.1) for s in (1, -1)]
    over = [LineString([(path + side * a + way * (walk + (road - walk) * 0.6)).tolist() for a in (-2, 2)]).buffer(0.15)]
    end = [LineString([(at + side * a + way * (road + 0.3)).tolist() for a in (0.5, 7)]).buffer(0.1)]
    for what, one, bars, least in (("a hedge on both sides of a broad drive", broad_gate, beside, (1, 1)), ("a hedge at the end of the drive", house, end, (0, 1)), ("a hedge across the strip at the kerb", house, over, (1, int(broad > 2.5)))):
        got = gardens.plan(kinds, [one], seen, verge=strip, barriers=bars)
        for ring in (*got["drives"], *got["paths"]):
            assert not any(Polygon(ring).intersects(b) for b in bars), f"{name}: {what}: {Polygon(ring).area:.1f} square metres are paved through it"
        assert len(got["drives"]) >= least[0] and len(got["paths"]) >= least[1] and len(got["aprons"]) == len(got["drives"]), f"{name}: {what}: {len(got['drives'])} drives, {len(got['paths'])} paths are left"
    gardens.write(work / ("gardens_" + name.split("_")[0]), plan)
    print(f"PASS gardens, {name}: a drive of {road:.1f} m, a path of {walk:.1f} m, {len(plan['sections'])} pictures")


def court(name, yaw, wide, long, high):
    """Flats round a court with a shed in it: the shed is drawn, and the outline is that of the flats alone."""
    ring, shed = box(-wide / 2, -long / 2, wide / 2, long / 2).difference(box(-3, -4, 3, 4)), box(-1, -1, 1, 1.5)
    one = {"at": [40.0, -70.0], "yaw": yaw, "stacks": [], "roofs": [{"shape": ring, "plane": [0.0, 0.0, high], "tone": [0.5, 0.5, 0.5]}, {"shape": shed, "plane": [0.0, 0.0, 2.4], "tone": [0.5, 0.5, 0.5]}]}
    drawn = homes.Drawn()
    told = homes.draw(drawn, one, lambda x, z: np.zeros(np.shape(x)), dict(homes.LOOK, seed=5))
    assert len(told["outline"]) == 1 and abs(Polygon(told["outline"][0]).area - wide * long) < 0.5, f"{name}: outlines of {[round(Polygon(r).area) for r in told['outline']]} square metres"
    print(f"PASS court, {name}: one outline round flats and the shed in their court")


def caravan(name, yaw, wide, long, pitch, soil):
    """A home on piers: its floor over the ground, a skirt all the way round and down to it, windows along both sides, steps to its door."""
    rows = [(box(-wide / 2, -long / 2, 0, long / 2), [pitch, 0.0, 3.3 + pitch * wide / 2]), (box(0, -long / 2, wide / 2, long / 2), [-pitch, 0.0, 3.3 + pitch * wide / 2])] if pitch else [(box(-wide / 2, -long / 2, wide / 2, long / 2), [0.0, 0.0, 3.3])]
    one = {"at": [-35.0, 60.0], "yaw": yaw, "stacks": [], "roofs": [{"shape": q, "plane": p, "tone": [0.5, 0.5, 0.5]} for q, p in rows]}
    told = {}
    for with_ in (True, False):
        drawn = homes.Drawn()
        look = dict(homes.LOOK, kind="mobile", seed=7, skin="boards", eaves=True, overhang=0.12, front=0, skirt=("boards", (0.11, 0.23, 0.31)) if with_ else None)
        told[with_] = homes.draw(drawn, one, soil, look), drawn
    t, drawn = told[True]
    more = [k for k in drawn.base.parts if k not in told[False][1].base.parts]
    assert len(more) == 1, f"{name}: the skirt is {more}"
    p = np.concatenate([r[0] for r in drawn.base.parts[more[0]]]).reshape(-1, 3)
    c, s = np.cos(yaw), np.sin(yaw)
    own = (p[:, [0, 2]] - one["at"]) @ np.array([[c, -s], [s, c]])
    for k, half in ((0, wide / 2 - (0.12 if pitch else 0)), (1, long / 2 - (0.12 if pitch else 0))):
        for side in (-1, 1): assert (np.abs(own[:, k] * side - half) < 0.06).any(), f"{name}: no skirt at {'xz'[k]} {side}"
    ground = soil(p[:, 0], p[:, 2])
    assert abs(p[:, 1].max() - (t["floor"] - 0.1)) < 0.01 and (p[:, 1] - ground).min() < -0.2, f"{name}: the skirt ends in the air, {(p[:, 1] - ground).min():.2f}"
    assert len(t["doors"]) == 1 and not t["gates"] and "glass" in str(list(drawn.base.parts) + list(drawn.fine.parts)), f"{name}: {t['doors']}"
    print(f"PASS caravan, {name}: a skirt round four sides up to {t['floor']:.2f}, one door, no parapet")


case("flat", FLAT, lambda x, z: 0.0 * np.asarray(x, float), 17, 0.0, "shingle")
case("steep", STEEP, lambda x, z: 0.2 * np.asarray(x, float) + 0.05 * np.asarray(z, float), 9, 212.0, "tile")
garden("avenue_town")
garden("lane_town")
court("avenue", 0.3, 18.0, 26.0, 7.0)
court("lane", -1.1, 14.0, 15.0, 3.2)
caravan("park", 0.8, 4.6, 11.0, 0.0, lambda x, z: 0.0 * np.asarray(x, float))
caravan("slope", -0.4, 6.8, 15.0, 0.09, lambda x, z: 0.03 * np.asarray(x, float) + 0.02 * np.asarray(z, float))
