"""An invented quarter, built twice: on the level where they drive on the right, and moved, turned and on a slope where they
drive on the left. No real place is in here."""
import contextlib
import hashlib
import io
import json
import math
import shutil
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET
import zlib
from pathlib import Path
from types import SimpleNamespace

import numpy as np
from shapely import LineString, Point, Polygon, STRtree, box

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from tools.streets import build as builder, envelope
from tools.streets.fetch import query, tidy
from tools.streets.ground import FLUSH, HOUSE, RAISED, WET, Slope
from tools.streets.strip import strip
from tools.streets.town import Map, Plane, beneath, meets_again, swept
from tools.streets.ways import ways


def quarter(folder, lat, lon, turn, yard=0, close=False, school=""):
    """A main road crossed by a street with lights, an alley, a one-way street, houses, a yard, a park and a pond. `close`: houses wall to wall, one like a wedge, one that is turned, and one in the yard of another."""
    plane, c, s = Plane(lat, lon), math.cos(math.radians(turn)), math.sin(math.radians(turn))
    nodes, ways, relations, spot = [], [], [], {}

    def node(x, z, **tags):
        key = (x, z)
        if key not in spot:
            spot[key] = len(nodes) + 1
            u, v = x * c - z * s, x * s + z * c
            nodes.append([lat - v / plane.north, lon + u / plane.east, {}])
        nodes[spot[key] - 1][2].update({k.replace("__", ":"): v for k, v in tags.items()})
        return spot[key]

    def way(points, **tags):
        ways.append(([node(*p) for p in points], {k.replace("__", ":"): v for k, v in tags.items()}))
        return len(ways)

    def house(x, z, w, d, **tags): return way([(x, z), (x + w, z), (x + w, z + d), (x, z + d), (x, z)], **{"building": "yes", **tags})
    node(0, 0, highway="traffic_signals")
    node(-40, 0, highway="crossing", crossing="marked")
    way([(-400, 0), (-100, 0), *([(-52.6, 0)] if school else []), (-40, 0), (0, 0), (60, 0), (400, 0)], highway="secondary", name="Long Road", lanes="2", width="9", sidewalk="both", sidewalk__both__width="3")      # 1: runs past the map
    way([(0, -90), (0, 0), (0, 60), (0, 90)], highway="residential", name="Cross Street", sidewalk="both")   # 2
    way([(0, 60), (60, 60), (60, 0)], highway="residential", name="One Way", oneway="yes", sidewalk="no")    # 3
    way([(-100, 0), (-100, 60), (0, 60)], highway="service", name="Alley")                                   # 4
    way([(60, 60), (60, 85)], highway="footway")                                                             # 5
    house(-90, 10, 30, 12, height="11")                                                                      # 6
    house(-50, 10, 20, 12, building__levels="3")                                                             # 7
    house(12, 14, 20, 20)                                                                                    # 8
    house(-60, 51.7, 16, 6)                                                                                  # 9: its corner narrows the alley
    e, n = 50 + yard, -60 - yard / 2
    way([(10, n), (e, n), (e, -20), (10, -20), (10, n)])                                                     # 10, outer
    way([(20, n + 10), (e - 10, n + 10), (e - 10, -30), (20, -30), (20, n + 10)])                            # 11, inner
    if close:
        house(26, -44, 8, 8, building__levels="2")
        house(-30, 10, 18, 12, building__levels="2")
        way([(-90, -14), (-60, -14), (-75, -24), (-90, -14)], building="yes", building__levels="3")
        way([(-52, -45), (-32, -65), (-12, -45), (-32, -25), (-52, -45)], building="yes", building__levels="3")
    else:
        way([(-90, -80), (-20, -80), (-20, -12), (-90, -12), (-90, -80)], leisure="park")                    # 12
        way([(-70, -60), (-50, -60), (-50, -40), (-70, -40), (-70, -60)], natural="water")                   # 13
    node(-30, -30, natural="tree")
    # Round two of the houses and a part of a third, with a bend, over the pavements of two streets.
    if school: way([(-97, 5), (-5, 5), (-5, 57), (-64, 57), (-64, 40), (-97, 40), (-97, 5)], amenity="school", name=school)
    # And a drive into its yard, close to a wall, so that there is no room beside it.
    if school: way([(-52.6, 0), (-52.6, 42)], highway="service")
    relations.append(([("way", 10, "outer"), ("way", 11, "inner")], {"type": "multipolygon", "building": "yes", "height": "15"}))
    text = ['<osm version="0.6">']
    say = lambda tags: "".join(f'<tag k="{k}" v="{v}"/>' for k, v in tags.items())
    for i, (a, b, tags) in enumerate(nodes): text.append(f'<node id="{i + 1}" version="1" lat="{a:.9f}" lon="{b:.9f}">{say(tags)}</node>')
    for i, (refs, tags) in enumerate(ways): text.append(f'<way id="{i + 1}" version="1">' + "".join(f'<nd ref="{r}"/>' for r in refs) + say(tags) + "</way>")
    for i, (members, tags) in enumerate(relations): text.append(f'<relation id="{i + 1}" version="1">' + "".join(f'<member type="{t}" ref="{r}" role="{o}"/>' for t, r, o in members) + say(tags) + "</relation>")
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    (folder / "map.osm").write_text("\n".join(text) + "</osm>")
    half = 92 if turn == 0 else 118
    (folder / "map.json").write_text(json.dumps(dict(box=[lat - half / plane.north, lon - 1.25 * half / plane.east, lat + half / plane.north, lon + 1.25 * half / plane.east], credit="Nobody, it is invented")))
    return lambda x, z: (x * c - z * s, x * s + z * c)


def surfaces(out, slots=None):
    """Every triangle by finish, from the files that a game reads."""
    found = {}
    for path in sorted(out.glob("*.glb.bin")):
        data = zlib.decompress(path.read_bytes())
        size = struct.unpack_from("<I", data, 12)[0]
        head, body = json.loads(data[20:20 + size]), data[28 + size:]

        def read(i):
            a = head["accessors"][i]
            wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
            return np.frombuffer(body, {5126: "<f4", 5125: "<u4"}[a["componentType"]], a["count"] * wide, head["bufferViews"][a["bufferView"]]["byteOffset"]).reshape(-1, wide)
        for p in head["meshes"][0]["primitives"]:
            at, normal, index = read(p["attributes"]["POSITION"]), read(p["attributes"]["NORMAL"]), read(p["indices"]).reshape(-1, 3)
            name = head["materials"][p["material"]]["name"]
            if slots is not None and name == "sheet":
                uv = read(p["attributes"]["TEXCOORD_0"])[index, 0]
                ids = np.rint(uv[:, 0]).astype(int)
                assert (uv == ids[:, None]).all() and ids.min() >= 0 and ids.max() < len(slots)
                for slot in np.unique(ids):
                    faces = index[ids == slot]
                    found.setdefault(slots[slot], []).append((at[faces], normal[faces]))
            else:
                found.setdefault(name, []).append((at[index], normal[index]))
    return {k: tuple(np.concatenate([r[i] for r in v]) for i in (0, 1)) for k, v in found.items()}


def refuses(call, why):
    try: call()
    except SystemExit as error: assert why in str(error), error
    else: raise AssertionError("allowed: " + why)


def judge(folder, out, rules, at, sloping):
    report = builder.build(folder, out, rules)
    first = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in out.iterdir()}
    builder.build(folder, out, rules)
    assert first == {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in out.iterdir()}, "a second build differs"
    town, net = (json.loads((out / n).read_text()) for n in ("town.json", "network.json"))
    faces = surfaces(out)

    # Every spot belongs to one thing: from above, all pieces together cover the map once.
    def seen(at, normal): return np.abs(np.cross(at[:, 1] - at[:, 0], at[:, 2] - at[:, 0])[:, 1])[normal[:, 0, 1] > 0.5].sum() / 2
    area = {k: seen(*v) for k, v in faces.items() if k != "wall"}
    x0, z0, x1, z1 = town["box"]
    whole = (x1 - x0) * (z1 - z0)
    assert abs(sum(area.values()) / whole - 1) < 0.004, (sum(area.values()), whole)
    for finish in ("road", "pavement", "kerb", "path", "ground", "grass", "water", "roof", "zebra", "line_centre", "line_stop"): assert area.get(finish, 0) > 0.5, finish
    assert abs(area["water"] - 400) < 1
    # What is seen is wound like its normal says, or it is drawn from the wrong side.
    for finish, (p, n) in faces.items():
        turn = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
        turn = turn[np.linalg.norm(turn, axis=1) > 1e-3], n[np.linalg.norm(turn, axis=1) > 1e-3, 0]
        assert ((turn[0] * turn[1]).sum(1) > 0).all(), finish

    raw, cell, size = (out / "levels.bin").read_bytes(), town["cell"], town["section"]
    rows = {tuple(r["at"]): r for r in town["sections"]}

    def kind(x, z):
        key = (math.floor(x / size) * size, math.floor(z / size) * size)
        a, n = rows[key]["levels"]
        wide = round(size / cell)
        return zlib.decompress(raw[a:a + n])[int((z - key[1]) / cell) * wide + int((x - key[0]) / cell)]
    # A house is seen from the street and from its yard, a kerb from the road. Winding and normal may agree and both be wrong.
    p, n = faces["wall"]
    middle, out_ = p.mean(1), n[:, 0]
    assert all(kind(*(m + o * 0.3)[[0, 2]]) != HOUSE and kind(*(m - o * 0.3)[[0, 2]]) == HOUSE for m, o in zip(middle, out_)), "walls face inwards"
    p, n = faces["kerb"]
    up = np.abs(n[:, 0, 1]) < 0.1
    sides = [(kind(*(m + o * 0.2)[[0, 2]]), kind(*(m - o * 0.2)[[0, 2]])) for m, o in zip(p[up].mean(1), n[up, 0])]
    assert sum(s == (FLUSH, RAISED) for s in sides) > 0.95 * len(sides), "kerbs face away from the road"
    # Whoever brings houses of their own finds whole ground below them, and nobody drives through it any more than before.
    bare = out.parent / (out.name + "_bare")
    builder.build(folder, bare, {**rules, "houses": False})
    own = surfaces(bare)
    assert not {"wall", "roof"} & set(own) and abs(sum(seen(*v) for v in own.values()) / whole - 1) < 0.004, "holes in the ground where houses would be"
    assert (bare / "levels.bin").read_bytes() == raw, "another ground to walk on without the boxes"
    p, n = own["kerb"]
    up = np.abs(n[:, 0, 1]) < 0.1
    assert not any(kind(*(m + o * 0.2)[[0, 2]]) == HOUSE for m, o in zip(p[up].mean(1), n[up, 0])), "a kerb across a house"
    # A survey has the first house smaller and says that the second is no more. The third stays as the map has it.
    plane = Plane(town["latitude"], town["longitude"])
    ring = [(plane.lon + x / plane.east, plane.lat - z / plane.north) for x, z in (at(-88, 11), at(-70, 11), at(-70, 19), at(-88, 19))]
    said = {"gone": ["way/6", "way/7"], "houses": [{"id": "drawn/1", "rings": [ring], "height": 5.0}]}
    (folder / "drawn.json").write_text(json.dumps(said))
    builder.build(folder, bare, {**rules, "houses": False, "drawn": "drawn.json"})
    plan, data = json.loads((bare / "town.json").read_text()), (bare / "levels.bin").read_bytes()

    def stands(x, z):
        key = (math.floor(x / size) * size, math.floor(z / size) * size)
        a, n = next(r["levels"] for r in plan["sections"] if tuple(r["at"]) == key)
        return zlib.decompress(data[a:a + n])[int((z - key[1]) / cell) * round(size / cell) + int((x - key[0]) / cell)] == HOUSE
    was = [kind(*at(*p)) == HOUSE for p in ((-80, 15), (-63, 14), (-45, 14), (20, 24))]
    now = [stands(*at(*p)) for p in ((-80, 15), (-63, 14), (-45, 14), (20, 24))]
    assert was == [True] * 4 and now == [True, False, False, True], f"the ground knows other houses than those that stand there: {was}, {now}"
    known = {h["id"]: h["known"] for h in json.loads((bare / "buildings.json").read_text())}
    assert known["drawn/1"] == "survey" and not {"way/6", "way/7"} & set(known) and "way/8" in known, known
    (folder / "drawn.json").write_text(json.dumps({**said, "gone": ["way/77"]}))
    refuses(lambda: builder.build(folder, bare, {**rules, "houses": False, "drawn": "drawn.json"}), "way/77")
    # A lane that a car could take is there after the survey too: a house in it is wrong, or the line of the lane is.
    ring = [(plane.lon + x / plane.east, plane.lat - z / plane.north) for x, z in (at(60.6, 20), at(70, 20), at(70, 30), at(60.6, 30))]
    (folder / "drawn.json").write_text(json.dumps({"houses": [{"id": "drawn/2", "rings": [ring], "height": 5.0}]}))
    refuses(lambda: builder.build(folder, bare, {**rules, "houses": False, "drawn": "drawn.json"}), "One Way")
    refuses(lambda: builder.build(folder, bare, {**rules, "houses": False, "drawn": "drawn.json"}), "drawn/2")
    # The photograph shows the lane farther east. It goes there with its joints: they stay on the streets that stay, and cars go through as before.
    by = np.array(at(-2.5, 0)) - at(0, 0)
    builder.build(folder, bare, {**rules, "houses": False, "drawn": "drawn.json"}, {"roads": {"way/3": by.tolist()}})
    old, new = net["lanes"], json.loads((bare / "network.json").read_text())["lanes"]
    assert [(l["name"], l.get("next")) for l in old] == [(l["name"], l.get("next")) for l in new], "a road that was moved lost its joints"
    spots = lambda lanes, name: np.array([p for l in lanes if l["name"] == name and "junction" not in l for p in np.reshape(l["points"], (-1, 3))[:, [0, 2]]])
    side_ = lambda p: (p - np.array(at(0, 0))) @ (np.array(at(1, 0)) - at(0, 0))
    assert abs(side_(spots(new, "One Way")).max() - side_(spots(old, "One Way")).max() + 2.5) < 0.05, "the lane did not go where it was told"
    long_ = lambda p: np.abs((p - np.array(at(0, 0))) @ (np.array(at(0, 1)) - at(0, 0)))
    assert abs(long_(spots(new, "Long Road")).max() - long_(spots(old, "Long Road")).max()) < 0.02, "a joint pulled a street along that stays"
    # Told so, its joint stays where it is, and only the rest of it goes.
    ends = lambda some: np.array([some.nodes[k] for k in some.ways["way/4"]]) * [plane.east, -plane.north]
    as_was, went, stayed = (ends(Map(folder / "map.osm", c)) for c in ({}, {"roads": {"way/4": by.tolist()}}, {"roads": {"way/4": [*by.tolist(), 0]}}))
    far = [np.hypot(*(some - as_was).T).round(2).tolist() for some in (went, stayed)]
    assert far[1][1] == far[0][1] == 2.5 and max(far[0][0], far[0][2]) > 0 and far[1][0] == far[1][2] == 0, far
    refuses(lambda: builder.build(folder, bare, rules, {"roads": {"way/6": [1, 0]}}), "way/6")
    # Between two houses that leave it too little for a car that lane still leads through no wall: here somebody moves it into one of them.
    tight = [[(plane.lon + x / plane.east, plane.lat - z / plane.north) for x, z in (at(a, 20), at(b, 20), at(b, 30), at(a, 30))] for a, b in ((50, 59.2), (60.8, 70))]
    houses_ = [{"id": f"drawn/{k}", "rings": [r], "height": 5.0} for k, r in enumerate(tight)]
    narrow_ = np.array([at(60, 40), at(60, 12)])
    solid = [Polygon([plane.metres(*p) for p in r]) for r in tight]
    row = lambda by, clear: dict(id=0, name="One Way", points=narrow_ + np.array(at(by, 0)) - at(0, 0), swept=1.6 * (by == 0), clear=clear)
    some = [{**h, "shape": g} for h, g in zip(houses_, solid)]
    builder.lost([row(0, 1.6)], [row(0, 1.6)], some)
    refuses(lambda: builder.lost([row(2.0, 0.0)], [row(0, 1.6)], some), "10.00 m through drawn/1")
    stood(folder, bare, rules, at)
    # A quarter whose houses were all drawn over a picture that lay two metres aside, the one with a yard too. Who has a correction of its own keeps that, and beyond the ring nothing moves.
    degrees = lambda *p: [plane.lon + p[0] / plane.east, plane.lat - p[1] / plane.north]
    builder.build(folder, bare, {**rules, "houses": False}, {"aside": {"way/7": [0.0, 1.0]}, "frame": [{"ring": [degrees(*at(*p)) for p in ((-95, -70), (30, -70), (30, 13), (70, 13), (70, 36), (-95, 36))], "by": [2.0, -1.0]}, {"ring": [degrees(*at(*p)) for p in ((0, -70), (70, -70), (70, -10), (0, -10))], "by": [2.0, -1.0]}]})
    middle = lambda f: {h["id"]: np.array(h["middle"]) for h in json.loads((f / "buildings.json").read_text())}
    went = {k: (m - middle(out)[k]).round(1).tolist() for k, m in middle(bare).items()}
    assert went == {"way/6": [2.0, -1.0], "way/7": [0.0, 1.0], "way/8": [2.0, -1.0], "way/9": [0.0, 0.0], "relation/1": [2.0, -1.0]}, went
    (folder / "drawn.json").unlink()
    # Nine metres were measured, so nine it is, and three on either side of it.
    across = [kind(*at(-70, z / 10)) for z in range(-90, 91)]
    assert abs(across.count(FLUSH) / 10 - 9) < 0.25, across.count(FLUSH)
    assert all(kind(*at(-70, z)) == RAISED for z in (-7, -5, 5, 7)) and kind(*at(-70, 14)) == HOUSE and kind(*at(-60, -50)) == WET
    assert kind(*at(30, -40)) != HOUSE and kind(*at(15, -40)) == HOUSE, "the yard of a house is open"

    houses = {h["id"]: h for h in json.loads((out / "buildings.json").read_text())}
    assert len(houses) == 5 and [houses[k]["known"] for k in ("way/6", "way/7", "way/8")] == ["height", "levels", "guess"]
    assert houses["way/6"]["height"] == 11 and abs(houses["way/7"]["height"] - 3 * town["rules"]["storey"]) < 1e-6
    faced = houses["way/6"]["fronts"]
    assert [f[4] for f in faced] == ["Long Road", "Alley"] and abs(math.dist(faced[0][:2], faced[0][2:4]) - 30) < 0.05
    # From left to right for somebody in the street.
    a, b, eye = np.array(faced[0][:2]), np.array(faced[0][2:4]), np.array(at(-75, 0))
    assert np.cross([*(a - eye), 0], [*(b - eye), 0])[2] > 0

    lanes, side = net["lanes"], 1 if rules["side"] == "right" else -1
    path = [np.array(l["points"]).reshape(-1, 3) for l in lanes]
    for l, p in zip(lanes, path):
        assert np.isfinite(p).all() and p[:, 0].min() > x0 - 5 and p[:, 0].max() < x1 + 5, "a lane leaves the map"
        for n in l["next"]: assert np.linalg.norm(p[-1] - path[n][0]) < 0.06, (l["id"], n)
        for n in l.get("cross", []): assert l["id"] in lanes[n]["cross"]
        if l["name"] == "Long Road":
            d, m = (p[-1] - p[0])[[0, 2]], p[len(p) // 2][[0, 2]]
            on = np.array(at(1, 0)) - at(0, 0)
            left = m @ [-on[1], on[0]]
            assert left * side * np.sign(d @ on) > 1, "somebody drives on the wrong side"
            assert abs(l["width"] - 4.5) < 0.01
    one = [l for l in lanes if l["name"] == "One Way"]
    assert one and all(sum(a["road"] == b["road"] for b in one) == 1 for a in one)
    lit = {l["phase"] for l in lanes if "junction" in l}
    assert lit == {-1, 0, 1}
    assert any(l["enter"] for l in lanes if "enter" in l) and any(l["leave"] for l in lanes if "leave" in l)
    assert report["widths_known"] >= 3 and report["buildings"] == 5 and report["heights_known"] == 3 and town["trees"], report
    assert any(t["name"] == "Alley" for t in report["tight"]), report["tight"]
    if sloping:
        ground = Slope(json.loads((folder / "heights.json").read_text()), 8)
        for q in path:
            for a, b in zip(q, q[1:]):
                for t in (0.25, 0.5, 0.75):
                    m = a + t * (b - a)
                    assert abs(m[1] - ground(m[0], m[2])) < 0.02, "a lane leaves the ground"
        heights = [p[:, 1] for p in path]
        assert max(h.max() for h in heights) - min(h.min() for h in heights) > 5
        # No cracks: along the seams of the ground, both sides have the same height.
        spots = {}
        for finish in ("road", "line_centre", "zebra"):
            for q in faces[finish][0].reshape(-1, 3): spots.setdefault((round(float(q[0]), 2), round(float(q[2]), 2)), []).append(float(q[1]))
        assert max(max(v) - min(v) for v in spots.values()) < 0.02
    return report


def stood(folder, bare, rules, at):
    """Trunks beside the lane, set by the town as it was. The lane moves and runs into one: the town is built and says so, and is content when that trunk has stepped back."""
    more, solid = {**rules, "houses": False, "stands": "solid.npz"}, folder / "solid.npz"
    refuses(lambda: builder.build(folder, bare, more), "solid.npz")
    builder.build(folder, bare, {**rules, "houses": False})
    before = lanes_of(bare)
    middle, over = np.array(at(60, 30)), np.array(at(1, 0)) - at(0, 0)
    trunks = [[*(middle + over * d), 0.4] for d in (-1.6, 1.6)]
    parked = [[*(middle + over * -3.0 + (np.array(at(0, 8)) - at(0, 0))), 1.9, 4.7, math.atan2(*(np.array(at(60, 30)) - at(60, 29)))]]
    envelope.save(solid, {"trunk": envelope.posts(trunks), "car": envelope.boxes(parked)})
    builder.build(folder, bare, more)
    refuses(lambda: builder.build(folder, bare, more, {"roads": {"way/3": (over * -0.9).tolist()}}), ": trunk at")
    after, (walls, kinds, _) = lanes_of(bare), envelope.read(solid)
    east_ = lambda lanes: (envelope.flat([l for l in lanes if l["name"] == "One Way" and "junction" not in l])[0] @ over).max()
    assert abs(east_(before) - east_(after) - 0.9) < 0.05, "the town was not built"
    assert not len(envelope.tight(before, walls)) and not envelope.blocked(before, walls)
    lost = envelope.blocked(after, walls)
    assert len(lost) == 1 and after[lost[0][0]]["name"] == "One Way" and lost[0][1] < 0.7 and kinds[lost[0][3]] == "trunk", lost
    # What was known to be tight stays allowed, and not a step more.
    known = envelope.tight(after, walls)
    envelope.save(solid, {"trunk": envelope.posts(trunks)}, known)
    builder.build(folder, bare, more, {"roads": {"way/3": (over * -0.9).tolist()}})
    refuses(lambda: builder.build(folder, bare, more, {"roads": {"way/3": (over * -1.1).tolist()}}), "and had")
    way = envelope.Way(after)
    east = lambda p: (p - middle) @ over < 5
    went = [way.aside(t[:2], t[2], free=east) for t in trunks]
    assert (went[1] == trunks[1][:2]).all() and 0.4 < np.hypot(*(went[0] - trunks[0][:2])) < 0.95 and way.far(went[0])[0] >= 0.975 + 0.2 + 0.1 - 1e-6, went
    assert way.aside(trunks[0][:2], 0.4, free=lambda p: np.zeros(len(p), bool)) is None
    envelope.save(solid, {"trunk": envelope.posts([[*p, 0.4] for p in went])})
    builder.build(folder, bare, more, {"roads": {"way/3": (over * -0.9).tolist()}})
    solid.unlink()


def walls_of_things():
    """The same walls as footing.gd makes: a post is a cross, a car has four sides however it stands, a hedge is as wide as it is."""
    # Two obstacles on a lane, one hidden by the worse one in blocked(). The
    # other lane is already narrow. Reordering the lanes must keep its allowance.
    lanes = [{"points": [[x, -12], [x, 12]]} for x in (0, 14)]
    walls = np.array([[.5, 0, .5, 1], [.8, 3, .8, 4], [14.6, 0, 14.6, 1], [15, 2, 15, 3]])
    known = envelope.tight(lanes, walls[2:])
    way = envelope.Way(lanes[::-1])
    assert way.obstructions([], known).size == 0
    assert way.obstructions(walls, known).tolist() == [0, 1]
    assert way.obstructions(walls).tolist() == [0, 1, 2]
    walls[2, [0, 2]] -= .03
    assert way.obstructions(walls, known).tolist() == [0, 1, 2]
    assert envelope.posts([[1, 2, 0.4]]).round(3).tolist() == [[0.8, 2, 1.2, 2], [1, 1.8, 1, 2.2]]
    for turn in (0.0, 0.7, -2.0):
        ring = Polygon(envelope.boxes([[5, -3, 1.9, 4.7, turn]])[:, :2])
        nose = np.array([5, -3]) + 2.3 * np.array([-np.sin(turn), -np.cos(turn)])
        assert abs(ring.area - 1.9 * 4.7) < 1e-6 and ring.contains(Point(nose)), turn
    hedge = Polygon(envelope.ribbon([[0, 0], [4, 0], [8, 1]], [1.0, 1.0, 1.0], part=0.5)[:, :2])
    assert hedge.is_valid and abs(hedge.area - 8.1) < 0.3 and hedge.contains(Point(4, 0.3))


def surveyed_roofs(folder, out, rules, at):
    """Houses take their height from a laser where the map says none: past a crown over a corner, and not from a wood above, nor from bare ground where a house is to come."""
    x, z = np.meshgrid(np.arange(-240.0, 241, 2), np.arange(-240.0, 241, 2))
    a, b = at(1, 0), at(0, 1)
    u, v = x * a[0] + z * a[1], x * b[0] + z * b[1]
    of = lambda x0, z0, w, d, by=0: (u > x0 - by) & (u < x0 + w + by) & (v > z0 - by) & (v < z0 + d + by)
    roof = np.where(of(12, 14, 20, 20), 5.2, 0.1) + np.where(of(12, 14, 7, 7, 1), 9.0, 0) + np.where(of(-90, 10, 30, 12), 20.0, 0)
    tell = lambda more: {h["id"]: (h["height"], h["known"]) for h in (builder.build(folder, out, {**rules, "above": "../above.npz"}, more), json.loads((out / "buildings.json").read_text()))[1]}
    np.savez(folder.parent / "above.npz", height=roof, at=[-240, -240], step=2.0)
    got = tell(None)
    assert got["way/8"] == (5.2, "laser") and got["way/6"] == (11, "height") and got["way/7"][1] == "levels" and got["way/9"][1] == "guess", got
    np.savez(folder.parent / "above.npz", height=np.where(of(12, 14, 20, 20, 9), 26.0, 0) + np.where(of(-60, 51.7, 16, 6, 3), 3.4, 0), at=[-240, -240], step=2.0)
    got = tell(None)
    assert got["way/8"][1] == "guess" and got["way/9"] == (3.4, "laser"), got
    # A survey that ends at the first metres of a house does not know how high it is.
    np.savez(folder.parent / "above.npz", height=np.where(of(12, 14, 20, 20), np.where(of(12, 14, 20, 4), 5.2, np.nan), 0.1), at=[-240, -240], step=2.0)
    assert tell(None)["way/8"][1] == "guess", "a corner tells for the whole house"
    (folder.parent / "above.npz").unlink()
    refuses(lambda: tell(None), "above.npz")


def lanes_of(out): return json.loads((out / "network.json").read_text())["lanes"]


def messy(work):
    """Maps as people draw them."""
    right, made = dict(side="right"), work / "none"
    text = (work / "level/map.osm").read_text()

    def with_(name, *swaps):
        folder = work / name
        shutil.rmtree(folder, ignore_errors=True)
        shutil.copytree(work / "level", folder)
        new = text
        for a, b in swaps:
            assert a in new, a
            new = new.replace(a, b, 1)
        (folder / "map.osm").write_text(new)
        return builder.build(folder, made, right)

    def on(name): return [l for l in lanes_of(made) if l["name"] == name]
    long = '<tag k="name" v="Long Road"/>'
    # Drawn against its direction, with its pavement on one side only.
    with_("against", (long, long + '<tag k="oneway" v="-1"/>'), ('<tag k="sidewalk" v="both"/>', '<tag k="sidewalk" v="left"/>'))
    assert on("Long Road") and all(l["points"][-3] < l["points"][0] for l in on("Long Road")), "one way, and that way is west"
    # Arrows on the road: the left lane only turns left, the right one only right.
    with_("arrows", (long, long + '<tag k="oneway" v="yes"/><tag k="turn:lanes" v="left|right"/>'))
    all_ = lanes_of(made)
    turns = {all_[n]["turn"] for l in on("Long Road") for n in l["next"] if len(l["next"]) == 1 and all_[n]["phase"] >= 0}
    assert "straight" not in turns and {"left", "right"} <= turns, turns
    with_("arrows", (long, long + '<tag k="oneway" v="yes"/><tag k="turn:lanes" v="left|left"/>'))
    all_ = lanes_of(made)
    ways = [sorted(all_[n]["turn"] for n in l["next"]) for l in on("Long Road") if any(all_[n]["phase"] >= 0 for n in l["next"])]
    assert ways == [["left"], ["left"]], ways
    # Nobody turns left from the main road into the cross street.
    free = [l for l in builder_turns(builder.build(work / "level", made, right) and lanes_of(made), "Long Road", "Cross Street") if l["turn"] == "left"]
    with_("no left", ("</osm>", '<relation id="9" version="1"><member type="way" ref="1" role="from"/><member type="node" ref="1" role="via"/><member type="way" ref="2" role="to"/>'
                      '<tag k="type" v="restriction"/><tag k="restriction" v="no_left_turn"/></relation></osm>'))
    barred = [l for l in builder_turns(lanes_of(made), "Long Road", "Cross Street") if l["turn"] == "left"]
    assert len(barred) < len(free), (len(barred), len(free))
    with_("riders", ('<tag k="name" v="Cross Street"/>', '<tag k="name" v="Cross Street"/><tag k="motorcar" v="no"/>'))
    assert on("Cross Street") and all(l["who"] == ["motorcycle", "bus"] for l in on("Cross Street"))
    # A crossing drawn as a line and a tree drawn as a ring.
    with_("odd", ('<tag k="leisure" v="park"/>', '<tag k="natural" v="tree"/>'), ('<tag k="highway" v="footway"/>', '<tag k="highway" v="crossing"/><tag k="crossing" v="marked"/>'))
    # The middle of the town is missing: nobody drives across the gap, and the report says what lacks a part.
    node = text[text.index('<node id="1" '):text.index("</node>") + 7]
    report = with_("hole", (node, ""))
    assert {"way/1", "way/2"} <= set(report["broken"]), report["broken"]
    assert not any(l["points"][0] * l["points"][-3] < 0 for l in on("Long Road")), "a street was made up"
    # The corner of a house is missing: no wall is made up across it.
    ring = text[text.index('<way id="6"'):]
    lost = ring[ring.index('ref="', ring.index("<nd", ring.index("<nd") + 3)) + 5:]
    node = text[text.index(f'<node id="{lost[:lost.index(chr(34))]}" '):]
    assert "way/6" in with_("hole", (node[:node.index("</node>") + 7], ""))["broken"]
    assert "way/6" not in [h["id"] for h in json.loads((made / "buildings.json").read_text())]
    # A yard whose outline is not closed.
    ring = text[text.index('<way id="11"'):]
    ring = ring[:ring.index("</way>")]
    assert "relation/1" in with_("yard", (ring, ring[:ring.rindex("<nd")] + ring[ring.index("/>", ring.rindex("<nd")) + 2:]))["broken"]
    # Two halves of an avenue have an island between them, behind a kerb. A bay drawn as an outline is asphalt.
    box_ = json.loads((work / "level/map.json").read_text())["box"]
    plane = Plane((box_[0] + box_[2]) / 2, (box_[1] + box_[3]) / 2)
    spots = {901: (-90, -78), 902: (-10, -78), 903: (-90, -70), 904: (-10, -70), 905: (-82, 4), 906: (-76, 4), 907: (-76, 6.5), 908: (-82, 6.5)}
    street = lambda k, a, b: f'<way id="{k}" version="1"><nd ref="{a}"/><nd ref="{b}"/><tag k="highway" v="secondary"/><tag k="oneway" v="yes"/><tag k="lanes" v="2"/><tag k="width" v="7"/><tag k="sidewalk" v="no"/></way>'
    bay = '<way id="90" version="1">' + "".join(f'<nd ref="{r}"/>' for r in (905, 906, 907, 908, 905)) + '<tag k="area:highway" v="tertiary"/></way>'
    more = "".join(f'<node id="{k}" version="1" lat="{plane.lat - z / plane.north:.9f}" lon="{plane.lon + x / plane.east:.9f}"/>' for k, (x, z) in spots.items())
    with_("halves", ("</osm>", more + street(91, 901, 902) + street(92, 902, 904) + street(93, 904, 903) + street(94, 903, 901) + bay + "</osm>"))
    town = json.loads((made / "town.json").read_text())
    raw, size, wide = (made / "levels.bin").read_bytes(), town["section"], round(town["section"] / town["cell"])

    def level(x, z):
        row = next(r for r in town["sections"] if r["at"] == [math.floor(x / size) * size, math.floor(z / size) * size])
        a, n = row["levels"]
        return zlib.decompress(raw[a:a + n])[int((z - row["at"][1]) / town["cell"]) * wide + int((x - row["at"][0]) / town["cell"])]
    assert (level(-50, -74), level(-50, -71)) == (RAISED, FLUSH), "no kerb round an island"
    assert (level(-79, 5.5), level(-70, 5.5)) == (FLUSH, RAISED), "a bay drawn as an outline"
    # Gravel is drawn as such only where the rules want it.
    layers = lambda: {f for s in json.loads((made / "town.json").read_text())["sections"] for f in s["finishes"]}
    gravel = (long, long + '<tag k="surface" v="gravel"/>')
    with_("plain", (long, long))
    before = layers(), (made / "levels.bin").read_bytes()
    with_("gravel", gravel)
    assert "dirt" not in before[0] and (layers(), (made / "levels.bin").read_bytes()) == before, "a town changed its looks unasked"
    builder.build(work / "gravel", made, {**right, "dirt_roads": True})
    assert "dirt" in layers()
    # So is concrete, as long and as broad as its way, and the paint lies on it as on asphalt.
    with_("slab", (long, long + '<tag k="surface" v="concrete"/>'))
    assert layers() == before[0] and "concrete" not in (made / "town.json").read_text(), "a town changed its looks unasked"
    builder.build(work / "slab", made, {**right, "concrete_roads": True})
    assert layers() - before[0] == {"concrete_road"}, layers()
    # Beside asphalt, round a corner, and beside a square of concrete that is no road.
    spot = lambda n, x, z: f'<node id="{n}" version="1" lat="{12 - z / 110628:.8f}" lon="{30 + x / 108902:.8f}"/>'
    way = lambda n, nodes, *tags: f'<way id="{n}" version="1">' + "".join(f'<nd ref="{k}"/>' for k in nodes) + "".join(f'<tag k="{k}" v="{v}"/>' for k, v in tags) + "</way>"
    slabs = (("highway", "residential"), ("surface", "concrete"))
    (work / "odd/map.osm").write_text('<osm version="0.6">' + "".join(spot(*s) for s in ((1, -40, 0), (2, 40, 0), (3, -40, 6.2), (4, 40, 6.2), (5, -30, -60), (6, 0, -60), (7, 0, -30), (8, 20, -50), (9, 25, -50), (10, 25, -45), (11, 20, -45)))
        + way(1, (1, 2), *slabs) + way(2, (3, 4), ("highway", "residential"), ("surface", "asphalt")) + way(3, (5, 6, 7), *slabs) + way(4, (8, 9, 10, 11, 8), ("leisure", "pitch"), ("surface", "concrete")) + "</osm>")
    sizes = {}
    for asked in (False, True):
        builder.build(work / "odd", made, {**right, "corner": 0.0, "ground": {"concrete": ["leisure=pitch"]}, "widths": {"residential": 3.0}, "concrete_roads": asked})
        sizes[asked] = {k: float(np.abs(np.linalg.det(at[:, 1:, ::2] - at[:, :1, ::2])).sum() / 2) for k, (at, _) in surfaces(made).items()}
    was, now = sizes[False], sizes[True]
    assert abs(was["concrete"] - now["concrete"]) < 0.5 and now["concrete"] > 20, ("the square is gone", was, now)
    assert abs(now["road"] + now["concrete_road"] - was["road"]) < 0.5, ("ground is lost", was, now)
    # The asphalt from x = -38 to 38, and the corner of the other road.
    inside = lambda name, where: sum(Polygon(t[:, ::2]).intersection(box(*where)).area for t in surfaces(made)[name][0])
    assert inside("concrete_road", (-38, 3.2, 38, 9.2)) < 0.5 and inside("road", (-38, 3.2, 38, 9.2)) > 455, "concrete lies on asphalt"
    assert abs(inside("concrete_road", (-3, -63, 3, -57)) - 36) < 0.2, "a corner of the concrete is asphalt"
    # Of two files with heights heights.json counts, and neither may have holes.
    folder = work / "gravel"
    np.savez(folder / "heights.npz", height=np.full((3, 3), 50.0), at=np.array([-240.0, -240.0]), step=240.0)
    assert builder.surveyed(folder)["y"].min() == 50
    (folder / "heights.json").write_text(json.dumps(dict(cell=240, x=-240, z=-240, columns=3, rows=3, y=[7.0] * 9)))
    assert builder.surveyed(folder)["y"].max() == 7
    (folder / "heights.json").write_text(json.dumps(dict(cell=240, x=-240, z=-240, columns=3, rows=3, y=[7.0] * 8 + [math.nan])))
    refuses(lambda: builder.build(folder, made, right), "holes")
    # One straight street from west to east, and no street at all.
    plain = lambda ways: '<osm version="0.6"><node id="1" version="1" lat="12.0" lon="29.9995"/><node id="2" version="1" lat="12.0" lon="30.0005"/>' + ways + "</osm>"
    (work / "odd/map.osm").write_text(plain('<way id="1" version="1"><nd ref="1"/><nd ref="2"/><tag k="highway" v="residential"/></way>'))
    assert builder.build(work / "odd", made, right)["lanes"] == 2
    (work / "odd/map.osm").write_text(plain(""))
    refuses(lambda: builder.build(work / "odd", made, right), "no street")
    # A line round a corner may be clear of the house in it, and the car on that line not. A rider is.
    walls = STRtree([box(-9, 1.3, -1.3, 9)])
    a, b, c = np.array([[-9.0, 0], [-1, 0]]), np.array([[-1.0, 0], [0, 0], [0, 1]]), np.array([[0, 1.0], [0, 9]])
    # Two ways out of one lane that part and cross later, and two that only part.
    wide, plain = [(0, 0), (10, 6), (30, 6), (40, -6)], [(0, 0), (40, 0)]
    assert meets_again(wide, plain, 2.5) and meets_again(plain, wide, 2.5) and not meets_again([(0, 0), (10, 6), (30, 8)], plain, 2.5)
    assert swept(a, b, c, walls) < 1.8 and abs(swept(a[:0], a, a[:0], walls) - 2.6) < 0.01, (swept(a, b, c, walls), swept(a[:0], a, a[:0], walls))
    # A bridge of 77 m over a canyon, and one of 30 m in a town, each whichever way it was drawn. A drive joins at its end, and the map has the two cross there by a foot. Another street passes below.
    for long, half, other in ((77, 3.66, 2.6), (30, 4.5, 3.0)):
        for turned in (False, True):
            road = lambda half, *points: SimpleNamespace(half=half, line=LineString(points[::-1] if turned else points))
            over = road(half, (0, 0), (long, 0))
            assert not beneath(over, road(other, (0.3, -20), (0.3, 1))) and not beneath(over, road(other, (long - 0.3, -1), (long - 0.3, 20))), "a drive at the end of a bridge takes the bridge away"
            assert beneath(over, road(other, (long / 2, -20), (long / 2, 20))) and not beneath(over, road(other, (0, 30), (long, 30))), "a street below a bridge is not seen"
            assert beneath(over, road(other, (0.3, 20), (0.3, -5), (long / 2, -5), (long / 2, 20))), "of two crossings only the first counts"
    # A short one over a street, whose ends would leave nothing between them.
    road = lambda half, *points: SimpleNamespace(half=half, line=LineString(points))
    assert beneath(road(3.66, (0, 0), (12, 0)), road(3.0, (6, -20), (6, 20))) and not beneath(road(3.66, (0, 0), (12, 0)), road(3.0, (0.3, -20), (0.3, 1))), "a short bridge has no street below it"
    for turned in (1, -1):
        through, drive = [(3.75, -20), (3.75, 20)][::turned], [(3.75, -20), (3.75, 1)][::turned]
        for long in (12, 40):
            assert beneath(road(3.66, (0, 0), (long, 0)), road(3.0, *through)) and not beneath(road(3.66, (0, 0), (long, 0)), road(3.0, *([(2.0, -20), (2.0, 20)][::turned]))), "a street that fits below the end of a bridge is lost, or one is seen in its bank"
        assert not beneath(road(3.66, (0, 0), (40, 0)), road(3.0, *drive)), "a drive that ends on a bridge passes below it"
    # A town says which tools built it, and the checks of a place say when those are not the ones beside them.
    from tools.streets import stamp
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools/play"))
    import check as checks
    def quietly():
        """What it says of the towns below, without its words: they would read like a failure of this test."""
        with contextlib.redirect_stdout(io.StringIO()): return checks.towns(place)
    place = work / "stamped"
    shutil.rmtree(place, ignore_errors=True)
    shutil.copytree(made, place / "data/town")
    plan = json.loads((made / "town.json").read_text())
    assert stamp.older(made) is None and quietly() == [], "a town just built passes for older than its tools"
    (place / "data/town/town.json").write_text(json.dumps({**plan, "tools": "0123456789abcdef"}))
    assert "other tools" in stamp.older(place / "data/town") and quietly() == ["data/town"], "a town of other tools is not noticed"
    (place / "data/town/town.json").write_text(json.dumps({k: v for k, v in plan.items() if k != "tools"}))
    assert "does not say" in stamp.older(place / "data/town") and quietly() == [], "one from before the mark fails, or nothing is said of it"
    # What is not an earlier town stays.
    kept = work / "kept"
    shutil.rmtree(kept, ignore_errors=True)
    kept.mkdir()
    (kept / "notes.txt").write_text("mine")
    refuses(lambda: builder.build(work / "level", kept, right), "something else")
    for name in ("town.json", "network.json", "buildings.json"): (kept / name).write_text('{"mine": 1}')
    refuses(lambda: builder.build(work / "level", kept, right), "something else")
    assert all((kept / n).read_text() == '{"mine": 1}' for n in ("town.json", "network.json", "buildings.json"))
    refuses(lambda: builder.build(work / "level", work / "level", right), "folder of its own")
    (made / "notes.txt").write_text("mine")
    # Neither does a file that only bears the name of one that open country has.
    (made / "land.bin").write_text("mine")
    builder.build(work / "level", made, right)
    assert (made / "land.bin").read_text() == "mine"
    (made / "land.bin").unlink()
    assert (kept / "notes.txt").exists() and (made / "notes.txt").exists() and not list(work.glob("town*x*"))


def along_a_route(folder, town, out, rules, at, lat, lon):
    """Only a strip beside the way from one end to the other: the way stays what it was, and what lies far from it is gone."""
    plane = Plane(lat, lon)
    degrees = lambda x, z: [plane.lon + at(x, z)[0] / plane.east, plane.lat - at(x, z)[1] / plane.north]
    ends = degrees(-80, 0), degrees(0, -70)
    there, back = ways(town, *ends)
    assert there["streets"] == ["Long Road", "Cross Street"] and back["streets"] == ["Cross Street", "Long Road"], (there["streets"], back["streets"])
    short = folder.with_name(folder.name + "_strip")
    told = strip(folder, short, [there["line"], back["line"]], wide=30, houses=20)
    assert strip(folder, short, [there["line"], back["line"]], wide=30, houses=20) == told, "the same map and route give another strip"
    if (folder / "heights.json").exists(): shutil.copy(folder / "heights.json", short)
    builder.build(short, out, rules)
    again = ways(out, *ends)
    assert [one["streets"] for one in again] == [there["streets"], back["streets"]] and abs(again[0]["metres"] - there["metres"]) < 3, again
    whole, less = ({f for s in json.loads((t / "town.json").read_text())["sections"] for f in [s["id"]]} for t in (town, out))
    names = {lane["name"] for lane in lanes_of(out)}
    assert "One Way" not in names and len(less) < len(whole), "what lies far from the way is still there"
    # The ground ends with the strip too, not with its box.
    area = sum(Polygon(t).area for t in ground_of(out))
    assert area < 0.75 * sum(Polygon(t).area for t in ground_of(town)), area


def a_strip(folder, out, rules, at, lat, lon):
    """A steel strip in a road and a footway border, on a level block and on a rotated hill."""
    here = Plane(lat, lon)
    def point(x, z):
        u, v = at(x, z)
        return [lon + u / here.east, lat - v / here.north]

    def face(meshes, x, z):
        px, pz = at(x, z)
        found = []
        for name, (tri, _) in meshes.items():
            ax, ay, az = tri.transpose(2, 0, 1)
            pick = (ax.min(1) <= px) & (px <= ax.max(1)) & (az.min(1) <= pz) & (pz <= az.max(1))
            for corners in tri[pick]:
                p = corners[:, [0, 2]]
                if Polygon(p).area < 1e-8 or not Polygon(p).covers(Point(px, pz)): continue
                w = np.linalg.solve(np.column_stack([p, np.ones(3)]).T, [px, pz, 1])
                found.append((name, float(w @ corners[:, 1])))
        assert len(found) == 1, (x, z, found)
        return found[0]

    line = [point(22, -11), point(22, 11)]
    marks = [dict(line=line, width=.11, over=["road"], finish="rail"),
             dict(line=line, width=.45, over=["road"], finish="dirt"),
             dict(line=[point(14, 6), point(30, 6)], width=.4, over=["pavement"], finish="line_white")]
    builder.build(folder, out, rules)
    before = surfaces(out)
    fixed = {f: (out / f).read_bytes() for f in ("network.json", "levels.bin", "walls.bin")}
    builder.build(folder, out, rules, {"inlays": marks})
    after = surfaces(out)
    for x, z, old, new in ((22.01, 1.32, "road", "rail"), (21.83, 1.32, "road", "dirt"),
                           (21.68, 1.32, "road", "road"), (22.01, 5.31, "pavement", "pavement"),
                           (19.51, 6.06, "pavement", "line_white")):
        was, y = face(before, x, z)
        now, h = face(after, x, z)
        assert (was, now) == (old, new) and abs(h - y) < .002, (x, z, was, now, y, h)
    for f, data in fixed.items(): assert (out / f).read_bytes() == data, f
    order = ["pavement", "road", "rail"]
    builder.build(folder, out, {**rules, "sheet": order}, {"inlays": marks})
    names = json.loads((out / "town.json").read_text())["sheet"]
    assert names[:len(order)] == order and "line_white" in names and len(names) == len(set(names))
    assert order == ["pavement", "road", "rail"]
    merged = surfaces(out, names)
    for x, z in ((22.01, 1.32), (21.83, 1.32), (21.68, 1.32), (19.51, 6.06)):
        assert face(merged, x, z) == face(after, x, z)
    refuses(lambda: builder.build(folder, out, rules, {"inlays": [{**marks[0], "width": -1}]}), "inlay 0")
    refuses(lambda: builder.build(folder, out, {**rules, "sheet": ["road", "road"]}), "distinct")


def a_flush_yard(folder, out, rules, at, lat, lon):
    """A yard beside the street that lies as low as it does."""
    plane = Plane(lat, lon)
    ring = [[plane.lon + at(x, z)[0] / plane.east, plane.lat - at(x, z)[1] / plane.north] for x, z in ((-34, 3), (-6, 3), (-6, 30), (-34, 30))]
    def look():
        town = json.loads((out / "town.json").read_text())
        n, data = round(town["section"] / town["cell"]), (out / "levels.bin").read_bytes()
        x, z = at(-15, 20)
        for s in town["sections"]:
            if 0 <= x - s["at"][0] < town["section"] and 0 <= z - s["at"][1] < town["section"]:
                rows = np.frombuffer(zlib.decompress(data[s["levels"][0]:sum(s["levels"])]), "u1").reshape(n, n)
                return rows[int((z - s["at"][1]) / town["cell"]), int((x - s["at"][0]) / town["cell"])]
    builder.build(folder, out, rules)
    before = look()
    builder.build(folder, out, rules, dict(flush=[ring]))
    after = look()
    assert (before, after) == (RAISED, FLUSH), (before, after)


def a_hole(folder, out, rules, at, lat, lon):
    """A place that brings its own ground: nothing of the town is in it, not even a house, everything beside it stays, and cars know the way through."""
    plane = Plane(lat, lon)
    corners = [at(x, z) for x, z in ((-40, -35), (10, -35), (10, 34), (-40, 34))]
    hole = Polygon(corners)
    builder.build(folder, out, rules)
    beside = lambda: sum(Polygon(t).difference(hole).area for t in ground_of(out))
    ways, was = json.loads((out / "network.json").read_text()), beside()
    houses = json.loads((out / "buildings.json").read_text())
    builder.build(folder, out, rules, dict(holes=[[[plane.lon + x / plane.east, plane.lat - z / plane.north] for x, z in corners]]))
    inside = sum(Polygon(t).intersection(hole.buffer(-0.05)).area for name, (tris, _) in surfaces(out).items() if name not in ("wall", "roof") for t in tris[:, :, [0, 2]])
    # Houses that are gone may have stood over the edge.
    assert was * 0.97 < beside() <= was + 1, (was, beside())
    left = json.loads((out / "buildings.json").read_text())
    assert inside < 0.01, inside
    assert len(left) < len(houses) and {h["id"] for h in left} < {h["id"] for h in houses}
    assert not json.loads((out / "town.json").read_text())["trees"], "the town planted a tree inside the hole"
    assert json.loads((out / "network.json").read_text()) == ways


def ground_of(out):
    return [t[:, [0, 2]] for name, (corners, _) in surfaces(out).items() if name in ("road", "pavement", "ground", "grass", "path", "water", "roof") for t in corners]


def builder_turns(lanes, one, two): return [l for l in lanes if "junction" in l and lanes[l["from"]]["name"] == one and lanes[l["next"][0]]["name"] == two]


def sparse(work):
    # Long lanes with no intermediate survey points, well away from a high-latitude town's origin.
    folder = work / "sparse"
    folder.mkdir()
    plane = Plane(70, -30)
    degrees = lambda x, z: [plane.lon + x / plane.east, plane.lat - z / plane.north]
    (folder / "town.json").write_text(json.dumps(dict(latitude=plane.lat, longitude=plane.lon)))
    lanes = [dict(points=[i, 0, 4000, j, 0, 4000], name="Way", who=["car"], next=[1 - k], speed=12, kind="primary")
             for k, (i, j) in enumerate([(0, 500), (500, 0)])]
    (folder / "network.json").write_text(json.dumps(dict(lanes=lanes)))
    for start in [0, 130]:
        route = ways(folder, degrees(start, 4000), degrees(500 - start, 4000))
        for one, first in zip(route, [start, 500 - start]):
            assert all(abs(plane.metres(*p)[1] - 4000) < 0.01 for p in one["line"]), "route moved from the street"
            assert abs(plane.metres(*one["line"][0])[0] - first) < 0.01 and one["metres"] == 500 - 2 * start, "started at the wrong end of a lane"
    lanes[0]["next"] = []
    (folder / "network.json").write_text(json.dumps(dict(lanes=lanes[:1])))
    refuses(lambda: ways(folder, degrees(0, 4000), degrees(500, 4000)), "No way by car")
    (folder / "map.json").write_text("{}")
    points = [(-100, 0), (100, 0), (-90, -90), (90, -90), (90, 90), (-90, 90)]
    nodes = "".join(f'<node id="{i}" lon="{lon}" lat="{lat}"/>' for i, (lon, lat) in enumerate(degrees(*p) for p in points))
    (folder / "map.osm").write_text(f'<osm>{nodes}<way id="1"><nd ref="0"/><nd ref="1"/><tag k="highway" v="primary"/></way>'
                                    '<way id="2"><nd ref="2"/><nd ref="3"/><nd ref="4"/><nd ref="5"/><nd ref="2"/><tag k="leisure" v="park"/></way></osm>')
    kept = strip(folder, work / "narrow", [[degrees(0, -20), degrees(0, 20)]], wide=10, houses=5)
    assert kept["ways"] == 2 and kept["nodes"] == 6, "lost a crossing street or surrounding park with no vertices inside"
    # The road cuts both arms of a bend without any survey point on either arm.
    town = builder.Map(folder / "map.osm", {})
    town.place([69.999, -30.01, 70.001, -29.99], {"route": [[degrees(x, z) for x, z in [(-50, -40), (-50, 40), (50, 40), (50, -40)]]], "wide": 10})
    town.moved("right", folder / "bend.osm")
    assert len(town.drawn) == 2 and all(abs(LineString(p).length - 20) < 2 for p in town.drawn.values()), town.drawn


if __name__ == "__main__":
    work = Path(sys.argv[1])
    sparse(work)
    at = quarter(work / "level", 12.0, 30.0, 0)
    judge(work / "level", work / "town_right", dict(side="right"), at, False)
    at = quarter(work / "hill", -41.0, -70.0, 27)
    grid = dict(cell=8, x=-240, z=-240, columns=61, rows=61, y=[])
    for j in range(61):
        for i in range(61): grid["y"].append(round(0.05 * (i * 8 - 240) + 0.8 * math.sin(j / 6), 3))
    (work / "hill/heights.json").write_text(json.dumps(grid))
    judge(work / "hill", work / "town_left", dict(side="left"), at, True)
    along_a_route(work / "level", work / "town_right", work / "town_strip", dict(side="right"), lambda x, z: (x, z), 12.0, 30.0)
    along_a_route(work / "hill", work / "town_left", work / "town_strip", dict(side="left"), at, -41.0, -70.0)
    a_flush_yard(work / "level", work / "town_strip", dict(side="right"), lambda x, z: (x, z), 12.0, 30.0)
    a_flush_yard(work / "hill", work / "town_strip", dict(side="left"), at, -41.0, -70.0)

    a_strip(work / "level", work / "town_strip", dict(side="right"), lambda x, z: (x, z), 12.0, 30.0)
    a_strip(work / "hill", work / "town_strip", dict(side="left"), at, -41.0, -70.0)
    walls_of_things()
    a_hole(work / "level", work / "town_strip", dict(side="right"), lambda x, z: (x, z), 12.0, 30.0)
    a_hole(work / "hill", work / "town_strip", dict(side="left"), at, -41.0, -70.0)
    surveyed_roofs(work / "level", work / "town_roofs", dict(side="right"), lambda x, z: (x, z))
    surveyed_roofs(work / "hill", work / "town_roofs", dict(side="left"), at)
    refuses(lambda: builder.build(work / "level", work / "none"), "which side")
    refuses(lambda: builder.build(work / "level", work / "none", dict(side="right"), dict(remove=["way/77"])), "way/77")
    refuses(lambda: query([10, 10, 11, 11]), "less")
    refuses(lambda: query([10, 10, 9, 11]), "SOUTH")
    # What says who lives or can be reached somewhere does not stay in a map.
    private = ["addr:street", "addr:housenumber", "contact:fax", "phone", "email", "website:menu", "somecounty:ain", "somecounty:bld_id", "ref:apn"]
    kept = ["building", "name", "main", "barrier", "operator"]
    raw = "<way id='1'>\n" + "".join(f'    <tag k="{k}" v="phone"/>\n' for k in private + kept) + "</way>\n"
    left = [t.get("k") for t in ET.fromstring(tidy(raw.encode())).iter("tag")]
    assert left == kept, left
    changed = builder.build(work / "level", work / "none", dict(side="right"), dict(remove=["way/9"], tags={"way/8": {"height": "7"}}))
    assert changed["buildings"] == 4 and changed["heights_known"] == 4 and not changed["tight"], changed
    messy(work)
    # A town needs no scipy. Only open country does.
    subprocess.run([sys.executable, "-c", "import sys; sys.modules['scipy'] = None; import tools.streets.build as b; b.build(*sys.argv[1:3], dict(side='right'))", work / "level", work / "none"], cwd=Path(__file__).resolve().parent.parent, check=True)
    # The same quarter a hundred metres up, and one with a yard so large that one can walk about in it for long.
    high = work / "high"
    quarter(high, 12.0, 30.0, 0, school="Invented School")
    (high / "heights.json").write_text(json.dumps(dict(cell=8, x=-240, z=-240, columns=61, rows=61, y=[100.0] * 3721)))
    made = builder.build(high, work / "town_high", dict(side="right"))
    plots = json.loads((work / "town_high/town.json").read_text())["plots"]
    assert made["grounds"] == 1 and [(p["kind"], p["name"], len(p["ring"])) for p in plots] == [("school", "Invented School", 6)], plots
    assert "plots" not in json.loads((work / "town_right/town.json").read_text())
    quarter(work / "large", 12.0, 30.0, 0, yard=45)
    builder.build(work / "large", work / "town_yard", dict(side="right"))
    # A strip to park on where the map is silent, as wide as it is said to be, for the kinds of street that are named.
    laid = builder.build(work / "level", work / "town_laid", dict(side="right", lay_by=["residential"]))
    from tools.finish.land import CODE, Land
    paved = [float((Land(work / t).what == CODE["road"]).sum()) / 16 for t in ("town_right", "town_laid")]
    assert laid["lanes"] and paved[1] - paved[0] > 300, paved
    quarter(work / "close", 12.0, 30.0, 0, close=True)
    builder.build(work / "close", work / "town_close", dict(side="right"))
    print("PASS streets: one owner for every spot, measured widths, both sides of the road, slopes, corrections, messy maps")
