"""Streets traced over a photograph, in two settings: python3 tests/traced.py [WORK]     WORK keeps the two towns for tests/anka_sheet.gd

An avenue that runs west to east through a town where one drives on the right, with a planted median, a side street and an alley; and a lane that bends south where one drives on the left, with a narrow part, a pavement that ends and a width that the map had wrong. Both are invented. What is built is measured again: from the levels that feet read, from the lanes that cars take, and from the triangles. The photograph is made up as well, with a
car, a crown and a shadow in it that must not come back in the colours.
"""
import json
import math
import shutil
import sys
import tempfile
import zlib
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from tools.streets import build, coloured, cracks, traced  # noqa: E402
from tools.streets.town import Plane  # noqa: E402

failed = []


def check(good, what):
    print("  ok   " if good else "  FAIL ", what)
    if not good: failed.append(what)


def street(folder, lat, lon, ways, trace, side):
    """A map with ways as places in metres, and the trace beside it."""
    plane, nodes, text = Plane(lat, lon), {}, []
    degrees = lambda p: (lon + p[0] / plane.east, lat - p[1] / plane.north)
    for name, (points, tags) in ways.items():
        for p in points: nodes.setdefault(tuple(p), len(nodes) + 1)
        text.append(f'<way id="{name}">' + "".join(f'<nd ref="{nodes[tuple(p)]}"/>' for p in points) + "".join(f'<tag k="{k}" v="{v}"/>' for k, v in tags.items()) + "</way>")
    spots = "".join('<node id="%d" lon="%.9f" lat="%.9f"/>' % (n, *degrees(p)) for p, n in nodes.items())
    folder.mkdir(parents=True)
    (folder / "map.osm").write_text('<osm version="0.6">' + spots + "".join(text) + "</osm>")
    a, b = degrees((-150, 110)), degrees((150, -110))
    (folder / "map.json").write_text(json.dumps(dict(box=[a[1], a[0], b[1], b[0]], credit="invented")))
    for one in trace: one["line"] = [degrees(p) for p in one["line"]]
    (folder / "traced.json").write_text(json.dumps(dict(streets=trace)))
    out = folder.parent / (folder.name + "_town")
    build.build(folder, out, dict(side=side, sheet=True), dict(traced="traced.json"))
    return out, json.loads((out / "town.json").read_text()), json.loads((out / "network.json").read_text())


class Levels:
    def __init__(self, town, plan): self.data, self.plan = (town / "levels.bin").read_bytes(), plan

    def __call__(self, x, z):
        size = self.plan["section"]
        row = next(r for r in self.plan["sections"] if r["at"] == [math.floor(x / size) * size, math.floor(z / size) * size])
        n = round(size / self.plan["cell"])
        grid = np.frombuffer(zlib.decompress(self.data[row["levels"][0]:sum(row["levels"])]), "u1").reshape(n, n)
        return int(grid[int((z - row["at"][1]) / size * n), int((x - row["at"][0]) / size * n)])


def floor(town, plan, x, z):
    """What the ground is made of at a place, paint aside: the name of its finish."""
    for f in sorted(town.glob("s_*.glb.bin")):
        for t, k in zip(*coloured.sheet(f)):
            d = [(t[(i + 1) % 3][0] - t[i][0]) * (z - t[i][1]) - (t[(i + 1) % 3][1] - t[i][1]) * (x - t[i][0]) for i in range(3)]
            if min(d) >= 0 or max(d) <= 0: return plan["sheet"][k]


def edges(levels, places):
    """Where along a row of places it changes from flush (1) to raised (2) or back."""
    seen = [levels(*p) for p in places]
    return [k for k in range(1, len(seen)) if seen[k] != seen[k - 1]]


def avenue(work):
    print("An avenue, on the right")
    trace = [dict(name="Long Avenue", line=[(-120, 0), (120, 0)], instead={"way/1": 0.5}, corner=4.0,
                  kerbs=dict(left=[[10, 7.0], [120, 7.0], [140, 5.0], [230, 5.0]], right=[[10, -6.0], [230, -6.0]]), backs=dict(left=[[10, 10.0], [230, 10.0]], right=[[10, -9.0], [230, -9.0]]),
                  islands=[dict(ring=[[30, 1.5], [70, 1.5], [70, -0.5], [30, -0.5]], top="grass")],
                  paint=[dict(finish="line_white", line=[[75, 0.5], [110, 0.5]], dash=3, gap=3, width=0.2), dict(finish="bike_green", ring=[[75, -4], [100, -4], [100, -5.4], [75, -5.4]]), dict(finish="zebra", bars=[[104, 7], [104, -6]], long=3, width=0.6, gap=0.6),
                         dict(finish="line_white", words="STOP", at=[90, -2], to=1), dict(finish="line_white", arrow="left straight", at=[80, -2], to=1)])]
    town, plan, net = street(work / "avenue", 51.0, 7.0, {"1": ([(-140, 0), (-119, 2), (-10, 2), (40, 2), (119, 2), (140, 0)], dict(highway="tertiary", lanes="2", cycleway="lane")), "2": ([(-10, 2), (-10, 100)], dict(highway="residential")), "3": ([(40, 2), (40, -100)], dict(highway="service"))}, trace, "right")
    levels = Levels(town, plan)
    # z points south, so what lies to the left of a way east has a negative z.
    up = edges(levels, [(-70 - 0.0, -z / 20) for z in range(0, 260)])
    check(abs(up[0] / 20 - 1.5) < 0.15 or abs(up[0] / 20) < 0.15, "the island is raised")
    check(any(abs(k / 20 - 7.0) < 0.12 for k in up), "the left kerb lies where it was traced")
    check([levels(20, 0), levels(20, -4.7), levels(20, -5.3), levels(20, 5.8), levels(20, 6.3)] == [1, 1, 2, 1, 2], "and where it comes in, and on the right")
    check(levels(-10, 8) == 1 and levels(-10, 30) == 1, "the side street opens into it")
    check(levels(-10 + 3.6, 6.6) == 1 and levels(-10 + 3.6, 9) == 2, "with a round corner")
    lanes = np.concatenate([np.array(l["points"]).reshape(-1, 3) for l in net["lanes"] if "junction" not in l and l["kind"] == "tertiary"])
    offs = sorted({round(float(-z), 1) for x, _, z in lanes if abs(x) < 100})
    check(offs == [-1.0, 2.0], f"cars go to either side of its own middle, not where the map had it: {offs}")
    tri, kind = np.concatenate([t for t, _ in (coloured.sheet(f) for f in sorted(town.glob("s_*.glb.bin")))]), np.concatenate([k for _, k in (coloured.sheet(f) for f in sorted(town.glob("s_*.glb.bin")))])
    a, b, c = tri[:, 0], tri[:, 1], tri[:, 2]
    area = np.abs((b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])) / 2
    of = {name: float(area[kind == k].sum()) for k, name in enumerate(plan["sheet"])}
    check(floor(town, plan, 50, 3) == "road" and "concrete_road" not in of, "asphalt, where nobody says otherwise")
    check(abs(of["bike_green"] - 35) < 0.5 and 15 < of["zebra"] < 21 and abs(of["grass"] - 80 * 0.85) < 8, f"paint and grass have their sizes: {of}")
    own = tri[kind == plan["sheet"].index("line_centre")]
    check(len(own) and np.abs(own[..., 0]).min() > 109, "the map's own lines begin where the trace ends")
    # The whole ground is there once: neither holes nor two on top of each other.
    west, north, east, south = plan["box"]
    check(abs(sum(of.values()) - (east - west) * (south - north)) < 5, "every square metre has one owner")
    colours(work, town, plan)


def colours(work, town, plan):
    size, photos = plan["section"], work / "photos"
    photos.mkdir()
    rng = np.random.default_rng(3)
    for row in plan["sections"]:
        i, j = (round(v / size) for v in row["at"])
        x, z = np.meshgrid(row["at"][0] + (np.arange(128) + 0.5) / 2, row["at"][1] + (np.arange(128) + 0.5) / 2)
        shot = np.full((128, 128, 3), (168, 150, 118), float)
        shot[(z > -7) & (z < 6)] = (98, 97, 95)
        shot[(z > -7) & (z < 6) & (x > 0)] = (128, 126, 122)
        # A red car, a crown over the kerb and the shade that it throws.
        shot[(np.abs(x - 60) < 2.5) & (np.abs(z - 2) < 1)] = (190, 20, 20)
        shot[np.hypot(x - 90, z + 7) < 4] = (52, 88, 34)
        shot[np.hypot(x - 94, z + 3) < 3] = (28, 32, 44)
        Image.fromarray(np.clip(shot + rng.normal(0, 2, shot.shape), 0, 255).astype("u1")).save(photos / f"{i}_{j}.webp", quality=95)
    told = coloured.coloured(town, photos, pixels=128)
    index, blob = json.loads((town / "colours.json").read_text()), (town / "colours.bin").read_bytes()
    check(told["sections"] == len(plan["sections"]) and sum(r[1] for r in index["sections"].values()) == len(blob), f"every section has its colours, {len(blob) / len(plan['sections']) / 1000:.1f} kB each")
    def at(x, z):
        i, j = math.floor(x / size), math.floor(z / size)
        a, n, _ = index["sections"][f"s_{i}_{j}"]
        import io
        return np.asarray(Image.open(io.BytesIO(blob[a:a + n])).convert("RGB"), float)[int((z / size - j) * 128), int((x / size - i) * 128)]
    check(np.abs(at(60, 2) - (128, 126, 122)).max() < 14, f"the car has gone: {at(60, 2)}")
    check(np.abs(at(94, -2) - (128, 126, 122)).max() < 14, f"and the shade: {at(94, -2)}")
    check(at(-60, 3).mean() + 15 < at(60, 4).mean(), "new asphalt stays darker than old")
    told = coloured.coloured(town, photos, pixels=128, known=dict(road=0.12, ground=0.3))
    index, blob = json.loads((town / "colours.json").read_text()), (town / "colours.bin").read_bytes()
    light = lambda kind, *p: index["light"][kind] * float(((at(*p) / 255) ** 2.2).mean())
    check(light("road", -60, 4) * 1.4 < light("road", 60, 4) and 0.1 < light("road", 60, 4) < 0.14 and abs(light("ground", -60, 60) - 0.3) < 0.03, f"brought to a known light: asphalt {light('road', -60, 4):.3f} to {light('road', 60, 4):.3f}, ground {light('ground', -60, 60):.3f}")
    # A photograph of a late hour is yellow. Who knows that asphalt is grey gets it grey, and everything else by as much bluer.
    before = at(60, 4)
    def off(x, z):
        i, j = math.floor(x / size), math.floor(z / size)
        a, n, _ = index["sections"][f"s_{i}_{j}"]
        import io
        return np.asarray(Image.open(io.BytesIO(blob[a:a + n])).convert("RGBA"), float)[int((z / size - j) * 128), int((x / size - i) * 128), 3] / 255 * coloured.RUT
    check(max(off(x, z) for x in (45, 55, 65) for z in (1, -2)) < 0.4 and min(off(x, z) for x in (45, 55, 65) for z in (2.6, -3.6)) > 1.2 and off(50, 20) == coloured.RUT, f"each place of a road knows how far the middle of its lane is: {[round(off(55, z), 2) for z in (1, 1.8, 2.6, -2, -3.6, 20)]}")
    told = coloured.coloured(town, photos, pixels=128, known=dict(road=[0.115, 0.12, 0.125], ground=[0.3, 0.2, 0.1]))
    much = told["light"]
    check(np.size(much["road"]) == 1 and np.size(much["ground"]) == 3 and much["ground"][0] > much["ground"][1] > much["ground"][2], f"a second colour that is known belongs to its own kind: {much}")
    coloured.coloured(town, photos, pixels=128, known=dict(road=[0.115, 0.12, 0.125]))
    index, blob = json.loads((town / "colours.json").read_text()), (town / "colours.bin").read_bytes()
    was, now = ((c / 255) ** 2.2 for c in (before, at(60, 4)))
    check(abs(now[0] / now[2] / 0.92 - 1) < 0.08 and was[0] / was[2] > 1.02 and abs(index["light"]["road"] * now.mean() - 0.12) < 0.03, f"and to a known colour: red to blue {was[0] / was[2]:.2f}, then {now[0] / now[2]:.2f}")
    turn = index["sections"]["s_0_0"][2]
    check(min(turn, 90 - turn) < 3, f"the streets run east there: {turn}")
    carried(work, "avenue_town", index["sections"], blob)


def carried(work, name, sections=None, blob=b""):
    """The same town with every other section carrying its own pictures: tests/anka_sheet.gd wants both to look alike."""
    import io, shutil, zlib
    from tools.streets import carry
    town, plan = work / name, json.loads((work / name / "town.json").read_text())
    rows, pixels = {}, b""
    for k, row in enumerate(plan["sections"][:-1]):
        out = io.BytesIO()
        Image.fromarray(np.full((64, 64, 3), (k * 7 % 256, 90, 200 - k), "u1")).save(out, "WEBP")
        rows[row["id"]] = [len(pixels), len(out.getvalue())]
        pixels += out.getvalue()
    yards = work / (name + "_yards")
    yards.mkdir()
    (yards / "yards.bin").write_bytes(pixels)
    (yards / "yards.json").write_text(json.dumps(dict(version=1, section=plan["section"], reach=1.0, sections=rows)))
    shutil.copytree(town, work / (name + "_carried")); shutil.copytree(yards, work / (name + "_carried_yards"))
    later = work / (name + "_later")
    later.mkdir()
    for row in plan["sections"][::2]: shutil.move(work / (name + "_carried") / (row["id"] + ".glb.bin"), later)
    took = carry.carry(work / (name + "_carried"), later, work / (name + "_carried_yards"))
    for f in list(later.iterdir()):
        got, id_ = carry.blocks(f.read_bytes()), f.name.split(".")[0]
        for what, of, data in (("COLR", sections or {}, blob), ("YARD", rows, pixels)):
            want = data[of[id_][0]:of[id_][0] + of[id_][1]] if id_ in of else b""
            check(got.get(what, b"").rstrip(b"\0") == want.rstrip(b"\0"), f"{id_} carries its {what}")
        before = zlib.decompress((town / f.name).read_bytes())
        check(zlib.decompress(f.read_bytes())[12:len(before)] == before[12:], f"and the rest of {id_} is as it was")
        shutil.move(f, work / (name + "_carried"))
    left = (work / (name + "_carried_yards") / "yards.bin").stat().st_size + ((work / (name + "_carried") / "colours.bin").stat().st_size if sections else 0)
    check(sum(took.values()) + left == len(blob) + len(pixels) and all(v > 0 for v in took.values()) and len(took) == (2 if sections else 1), f"what one section carries nobody else brings: {took}, {left} stay")


def lane(work):
    print("A bending lane, on the left")
    line = [(30 * math.sin(t / 60), t) for t in range(-90, 91, 6)]
    trace = [dict(name="Mill Lane", line=line, instead={"way/1": 0.0}, surface="concrete_road", kerbs=dict(left=[[5, 3.0], [80, 3.0], [90, 2.0], [110, 2.0], [120, 3.0], [185, 3.0]], right=[[5, -3.0], [185, -3.0]]), backs=dict(left=[[5, 4.6], [60, 4.6], [60.1, None]], right=[[5, None]]), islands=[],
                  paint=[dict(finish="line_yellow", line=[[20, 0], [170, 0]], apart=0.1)])]
    town, plan, net = street(work / "lane", -37.0, 145.0, {"1": ([(0, -90), (4, 0), (0, 90)], dict(highway="residential", width="4", sidewalk="none"))}, trace, "left")
    along, levels = traced.Along(line), Levels(town, plan)
    side = lambda s, o: levels(*along.at(s, o))
    check([side(30, 2.8), side(30, -2.8), side(100, 1.8), side(100, 2.6)] == [1, 1, 1, 1] or side(100, 2.6) == 2, "both kerbs follow the bend")
    check(side(30, 3.5) == 2 and side(30, 4.4) == 2, "a pavement on the left while it lasts")
    check(floor(town, plan, *along.at(100, 1.2)) == "concrete_road" and floor(town, plan, 29.9, 89) == "road", "slabs of concrete where the trace says so, asphalt beyond its end")
    lanes = [np.array(l["points"]).reshape(-1, 3)[:, [0, 2]] for l in net["lanes"] if "junction" not in l]
    off = [np.median([along.where(p)[1] for p in l if 10 < along.where(p)[0] < 170]) * (1 if along.where(l[-1])[0] > along.where(l[0])[0] else -1) for l in lanes]
    check(len(off) == 2 and all(0.7 < o < 1.4 for o in off), f"everybody keeps left, along the bend: {np.round(off, 2)}")
    carried(work, "lane_town")
    # A house that goes aside takes no point of the traced lane along, though both get new points.
    beside, plane = work / "lane_and_house", Plane(-37.0, 145.0)
    beside.mkdir()
    for one in ("map.json", "traced.json"): (beside / one).write_text((work / "lane" / one).read_text())
    ring = [(70, 40), (84, 40), (84, 50), (70, 50)]
    spots = "".join('<node id="%d" lon="%.9f" lat="%.9f"/>' % (500 + k, 145.0 + x / plane.east, -37.0 - z / plane.north) for k, (x, z) in enumerate(ring))
    (beside / "map.osm").write_text((work / "lane/map.osm").read_text().replace("</osm>", spots + '<way id="9">' + "".join(f'<nd ref="{500 + k % 4}"/>' for k in range(5)) + '<tag k="building" v="yes"/></way></osm>'))
    build.build(beside, work / "lane_and_house_town", dict(side="left", sheet=True), dict(traced="traced.json", shift={"way/9": [3.0, 1.0]}))
    after = json.loads((work / "lane_and_house_town/network.json").read_text())["lanes"]
    house = json.loads((work / "lane_and_house_town/buildings.json").read_text())[0]["middle"]
    check([l["points"] for l in after] == [l["points"] for l in net["lanes"]] and np.allclose(house, [80, 46], atol=0.05), f"a house beside a traced street goes aside alone: {len(after)} lanes of {len(net['lanes'])}, the house at {house}")
    s, o = along.where(along.at(77.0, 1.5))
    check(abs(s - 77) < 0.3 and abs(o - 1.5) < 0.05, "a place along the line and back")


def slits():
    from shapely.geometry import box
    from tools.streets.ground import unslit
    road = box(0, 0, 40, 20).difference(box(10, 5, 10.3, 12)).difference(box(20, 5, 21.2, 12)).difference(box(30, -1, 30.7, 0.5))
    got = unslit(road)
    check([got.covers(box(10, 5, 10.3, 12)), got.intersects(box(20.1, 6, 21.1, 11)), got.intersects(box(30.1, 0, 30.6, 0.4))] == [True, False, False], "a strip between two traces closes, an island and a notch in the edge stay")


def main():
    slits()
    work = Path(sys.argv[1] if len(sys.argv) > 1 else tempfile.mkdtemp(prefix="traced"))
    try:
        avenue(work)
        lane(work)
        a = cracks.drawn(256, 24, 4)
        check(np.array_equal(a, cracks.drawn(256, 24, 4)) and np.abs(a[0] - a[-1]).max() < 1.01 and a[..., 0].max() > 0.3 and 0.4 < a[..., 2].mean() < 0.6, "the same cracks from the same seed")
    finally:
        if len(sys.argv) < 2: shutil.rmtree(work)
    if failed: raise SystemExit(f"{len(failed)} failed")
    print("traced: all good")


if __name__ == "__main__": main()
