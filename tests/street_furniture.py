"""Tests tools/streets/furniture.py and tools/streets/signs.py on two contrasting invented places:
  1. A dense old quarter on the right side with Vietnam's rules (QCVN 41:2024/BGTVT): tight pavements,
     doors, crossings, wheelchair ramps, minor-to-major junction, one-way street, bus stop, hydrants, lamps.
  2. A wide multi-lane boulevard with driveways on the left side with the United Kingdom's rules (TSRGD 2016):
     wide pavements, multiple service driveways, crossings, ramps, minor side road, bus shelter, hydrants, benches.
Also verifies US MUTCD 11th Edition sign rendering & placement, font=None fallback, determinism,
and injects every key fault by hand to confirm each check catches it.

    python3 tests/street_furniture.py [WORK_DIR]
"""
import copy
import hashlib
import json
import math
import shutil
import sys
import tempfile
import time
from pathlib import Path

import numpy as np
from PIL import Image
from shapely.geometry import LineString, Point, Polygon
from shapely.strtree import STRtree

HERE = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE))

from tools.streets import build as street_build, furniture, signs
from tools.streets.town import Plane


def _write_osm(folder, lat, lon, nodes, ways, half_x=115.0, half_z=100.0):
    plane = Plane(lat, lon)
    say = lambda tags: "".join(f'<tag k="{k}" v="{v}"/>' for k, v in tags.items())
    lines = ['<osm version="0.6">']
    for i, (x, z, tags) in enumerate(nodes, 1):
        nlat = lat - z / plane.north
        nlon = lon + x / plane.east
        lines.append(f'<node id="{i}" version="1" lat="{nlat:.9f}" lon="{nlon:.9f}">{say(tags)}</node>')
    for i, (refs, tags) in enumerate(ways, 1):
        nds = "".join(f'<nd ref="{r}"/>' for r in refs)
        lines.append(f'<way id="{i}" version="1">{nds}{say(tags)}</way>')
    lines.append("</osm>")
    if folder.exists():
        shutil.rmtree(folder)
    folder.mkdir(parents=True)
    (folder / "map.osm").write_text("\n".join(lines))
    (folder / "map.json").write_text(json.dumps({
        "box": [lat - half_z / plane.north, lon - half_x / plane.east, lat + half_z / plane.north, lon + half_x / plane.east],
        "credit": "Invented street furniture test map",
    }))


def build_old_quarter_right(map_dir, town_dir):
    """Invented dense old quarter (right-hand traffic): narrow alleys, shop doors, crossing, ramp, bus stop, one-way."""
    nodes, ways, spot = [], [], {}

    def node(x, z, **tags):
        key = (round(x, 3), round(z, 3))
        if key not in spot:
            spot[key] = len(nodes) + 1
            nodes.append([x, z, {}])
        nodes[spot[key] - 1][2].update({k.replace("__", ":"): str(v) for k, v in tags.items()})
        return spot[key]

    def way(pts, **tags):
        ways.append(([node(*p) for p in pts], {k.replace("__", ":"): str(v) for k, v in tags.items()}))

    def house(x, z, w, d, **tags):
        way([(x, z), (x + w, z), (x + w, z + d), (x, z + d), (x, z)], building="yes", **tags)

    # Main arterial road running West-East with 3 m sidewalks and 50 km/h speed limit.
    node(-35, 0, highway="crossing", crossing="marked")
    node(-35, 5.2, kerb="lowered", tactile_paving="yes")
    node(45, 0, highway="traffic_signals")
    way(
        [(-140, 0), (-70, 0), (-35, 0), (0, 0), (45, 0), (140, 0)],
        highway="secondary", name="Phố Cổ Nam", lanes="2", width="8.0", maxspeed="50",
        sidewalk="both", sidewalk__both__width="3.0",
    )
    # Minor unsignalled residential side street meeting at (0, 0) -> MUST derive give_way sign!
    way(
        [(0, -85), (0, 0), (0, 55), (0, 85)],
        highway="residential", name="Ngõ Nhỏ", width="5.6", maxspeed="30",
        sidewalk="both", sidewalk__both__width="2.2",
    )
    # Signalised cross street at (45, 0).
    way(
        [(45, -85), (45, 0), (45, 55), (45, 85)],
        highway="tertiary", name="Đường Đông", width="7.0", maxspeed="40",
        sidewalk="both", sidewalk__both__width="2.6",
    )
    # One-way residential loop returning from (45, 55) to (0, 55) -> exit at (0, 55) gets no_entry!
    way(
        [(45, 55), (0, 55)],
        highway="residential", name="Phố Một Chiều", oneway="yes", width="4.4", maxspeed="20",
        sidewalk="both", sidewalk__both__width="2.0",
    )
    # Tight old-quarter alley where houses leave barely 1.1 m of pavement (tests narrow_pavement drop!).
    way(
        [(-70, 0), (-70, 75)],
        highway="residential", name="Ngõ Hẹp", width="4.2", maxspeed="20",
        sidewalk="both", sidewalk__both__width="1.2",
    )

    # Dense old-quarter tube houses close to pavements, with tagged doors (entrance=main).
    house(-96, 8.0, 20, 14, building__levels="4")
    house(-65.5, 8.0, 22, 12, building__levels="3")
    node(-55, 8.0, entrance="main")
    house(-30, 8.0, 22, 12, building__levels="4")
    node(-20, 8.0, entrance="main")
    house(8, 8.0, 28, 12, building__levels="3")
    node(18, 8.0, entrance="shop")
    house(-96, -22, 40, 14, building__levels="3")
    house(-48, -22, 38, 14, building__levels="4")
    house(10, -22, 26, 14, building__levels="3")
    # Tight houses hugging the narrow alley at x=-70 (only ~1.1 m between road edge and wall!).
    house(-66.8, 25, 10, 35, building__levels="3")
    house(-83.2, 25, 10, 35, building__levels="3")

    # Mapped street furniture nodes:
    # Bus stop on main street (south kerb, eastbound) -> should derive stop pole + sign!
    node(24, 5.4, highway="bus_stop", name="Chợ Cũ", shelter="yes", route_ref="01 · 09")
    # Mapped fire hydrant, bench, waste basket, street lamp, bollards, utility poles.
    node(-18, 5.2, emergency="fire_hydrant")
    node(-50, 5.6, amenity="bench")
    node(-47, 5.2, amenity="waste_basket")
    node(-12, -5.2, highway="street_lamp")
    node(14, -5.2, barrier="bollard")
    node(55, 5.5, power="pole")
    node(85, 5.5, power="pole")
    # Intentional conflict candidates that MUST be dropped and counted:
    node(-35, 4.8, amenity="bench")            # inside pedestrian crossing / ramp zone!
    node(-20, 7.2, amenity="waste_basket")     # blocking entrance=main door at (-20, 8.0)!
    node(-50, 5.65, emergency="fire_hydrant")  # overlapping mapped bench at (-50, 5.6)!
    node(-67.2, 38.0, amenity="bench")         # in tight alley with narrow pavement!
    node(-18, 0.0, amenity="bench")            # right in the middle of a driving lane (far from kerb? wait: 4m from kerb, >2.5m snap -> dropped!)

    # Mapped tree so furniture avoids it.
    node(-60, 5.2, natural="tree")

    _write_osm(map_dir, 21.0285, 105.8542, nodes, ways, half_x=110.0, half_z=80.0)
    street_build.build(map_dir, town_dir, {"side": "right"})


def build_wide_road_left(map_dir, town_dir):
    """Invented wide multi-lane road with driveways (left-hand traffic): wide pavements, driveways, ramps, shelter."""
    nodes, ways, spot = [], [], {}

    def node(x, z, **tags):
        key = (round(x, 3), round(z, 3))
        if key not in spot:
            spot[key] = len(nodes) + 1
            nodes.append([x, z, {}])
        nodes[spot[key] - 1][2].update({k.replace("__", ":"): str(v) for k, v in tags.items()})
        return spot[key]

    def way(pts, **tags):
        ways.append(([node(*p) for p in pts], {k.replace("__", ":"): str(v) for k, v in tags.items()}))

    def house(x, z, w, d, **tags):
        way([(x, z), (x + w, z), (x + w, z + d), (x, z + d), (x, z)], building="yes", **tags)

    # Wide 4-lane arterial boulevard running West-East with 4.2 m pavements and 30 mph limit.
    node(-45, 0, highway="crossing", crossing="marked")
    node(-45, -7.8, kerb="lowered", tactile_paving="yes")
    way(
        [(-160, 0), (-75, 0), (-45, 0), (-15, 0), (20, 0), (55, 0), (160, 0)],
        highway="primary", name="Highbury Avenue", lanes="4", width="13.2", maxspeed="30 mph",
        sidewalk="both", sidewalk__both__width="4.2",
    )
    # Minor residential side road joining from north and south at x=20 -> MUST derive GIVE WAY on LEFT side!
    way(
        [(20, -85), (20, 0), (20, 85)],
        highway="residential", name="Oak Close", width="6.4", maxspeed="20 mph",
        sidewalk="both", sidewalk__both__width="2.6",
    )
    # Three driveways (highway=service, service=driveway) crossing both pavements!
    way([(-75, 0), (-75, -36)], highway="service", service="driveway", width="4.0")
    way([(-15, 0), (-15, 36)], highway="service", service="driveway", width="4.0")
    way([(55, 0), (55, -36)], highway="service", service="driveway", width="4.0")

    # Set-back suburban / commercial buildings behind the wide pavements & driveways.
    house(-115, -34, 28, 16, building__levels="2")
    house(-62, -34, 30, 16, building__levels="2")
    house(30, -34, 18, 16, building__levels="2")
    node(39, -18, entrance="main")
    house(68, -34, 32, 16, building__levels="2")
    house(-110, 18, 42, 16, building__levels="2")
    house(-55, 18, 30, 16, building__levels="2")
    house(32, 18, 45, 16, building__levels="2")

    # Mapped furniture on left-hand traffic side (eastbound is north kerb z < 0, westbound is south kerb z > 0!).
    node(-30, -8.5, highway="bus_stop", name="Oak Park", shelter="yes", bin="yes", route_ref="14 · 73")
    node(45, 8.2, emergency="fire_hydrant")
    node(-95, -9.0, amenity="bench")
    node(-88, -8.2, amenity="waste_basket")
    node(80, 8.5, highway="street_lamp")
    # Intentional conflict candidates that MUST be dropped:
    node(-75, -8.2, amenity="bench")           # inside driveway mouth at x=-75!
    node(-15, 8.2, emergency="fire_hydrant")   # inside driveway mouth at x=-15!
    node(-45, -8.0, amenity="waste_basket")    # inside crossing/ramp at x=-45!

    _write_osm(map_dir, 51.5450, -0.1030, nodes, ways, half_x=125.0, half_z=75.0)
    street_build.build(map_dir, town_dir, {"side": "left"})


def verify_output(map_dir, town_dir, furn_dir, std):
    """Independent geometric & standards verifier for a built furniture folder. Raises AssertionError on any fault."""
    data = json.loads((furn_dir / "furniture.json").read_text())
    town = json.loads((town_dir / "town.json").read_text())
    net = json.loads((town_dir / "network.json").read_text())
    side = net["side"]
    out_sign = -1.0 if side == "left" else 1.0

    # Rebuild geometry indices independently from network.json and walls.bin.
    lanes = []
    turns = []
    for l in net["lanes"]:
        pts = np.asarray(l["points"], float).reshape(-1, 3)
        if len(pts) < 2:
            continue
        ls = LineString(pts[:, [0, 2]])
        if "junction" in l:
            turns.append((l, ls))
        else:
            lanes.append((l, ls))
    lane_polys = [ls.buffer(float(l["width"]) * 0.5, cap_style="flat") for l, ls in lanes + turns]
    lane_tree = STRtree(lane_polys)

    walls_arr = np.fromfile(town_dir / "walls.bin", "<f4").reshape(-1, 5)
    wall_lines = [LineString([(float(w[0]), float(w[1])), (float(w[2]), float(w[3]))]) for w in walls_arr if math.hypot(w[2] - w[0], w[3] - w[1]) > 1e-4]
    wall_tree = STRtree(wall_lines) if wall_lines else None

    # Exclusions from planner (independent re-read of map.osm).
    planner = furniture.Planner(map_dir, town_dir, std)
    styles = data["styles"]

    # 1. Verify every upright item: not on a lane, not in a crossing/ramp, not in a driveway, not in a door, not in a wall, no overlaps!
    placed_polys = []
    for kind, rows in data["set"].items():
        st = styles[kind]
        if st.get("flat", False):
            continue
        for idx, row in enumerate(rows):
            x, y, z = row["at"]
            t = row["turn"]
            assert row["source"] in ("map", "derived"), f"{kind}[{idx}] missing valid source: {row}"
            assert row.get("why"), f"{kind}[{idx}] missing why"
            poly, _ = planner._footprint(kind, x, z, t)
            # Not on vehicle lane
            assert not len(lane_tree.query(poly.buffer(0.05), predicate="intersects")), f"{kind}[{idx}] at ({x},{z}) encroaches on a vehicle lane"
            # Not in crossing or wheelchair ramp
            if planner.crossing_tree is not None:
                assert not len(planner.crossing_tree.query(poly, predicate="intersects")), f"{kind}[{idx}] at ({x},{z}) blocks a crossing or ramp"
            # Not in driveway
            if planner.driveway_tree is not None:
                assert not len(planner.driveway_tree.query(poly, predicate="intersects")), f"{kind}[{idx}] at ({x},{z}) blocks a driveway"
            # Not in door
            if planner.door_tree is not None:
                assert not len(planner.door_tree.query(poly, predicate="intersects")), f"{kind}[{idx}] at ({x},{z}) blocks a door"
            # Not clipping building wall
            if wall_tree is not None:
                nw = wall_tree.nearest(poly)
                if nw is not None:
                    d_wall = poly.distance(wall_lines[int(nw)])
                    assert d_wall >= 0.20, f"{kind}[{idx}] at ({x},{z}) clips wall ({d_wall:.2f}m)"
            # Check pairwise overlap with already checked items
            for okind, opoly, ox, oz in placed_polys:
                assert not poly.intersects(opoly), f"{kind}[{idx}] at ({x},{z}) overlaps {okind} at ({ox},{oz})"
            placed_polys.append((kind, poly, x, z))

    # 2. Verify every directional traffic sign: outer side of lane, facing oncoming driver, unobstructed sightline, height matches standard!
    directed_kinds = {"stop", "give_way", "speed_limit", "crossing"}
    lane_ls_tree = STRtree([ls for _, ls in lanes])
    for sidx, sign in enumerate(data["signs"]):
        sk = sign["kind"]
        assert 0 <= sign["cell_id"] < len(data["cells"]), f"sign[{sidx}] invalid cell_id"
        spec = std["signs"][sk]
        assert abs(sign["size"][0] - spec["width_m"]) < 0.01, f"sign[{sidx}] width mismatch"
        assert abs(sign["size"][1] - spec["height_m"]) < 0.01, f"sign[{sidx}] height mismatch"
        if sk not in directed_kinds:
            continue
        sx, sy, sz = sign["at"]
        sn = np.array([math.sin(sign["turn"]), math.cos(sign["turn"])])
        # Find the approaching lane it serves.
        best_match = None
        for k in lane_ls_tree.query(Point(sx, sz).buffer(10.0)):
            lane, ls = lanes[int(k)]
            s = ls.project(Point(sx, sz))
            a, b = ls.interpolate(max(s - 0.5, 0.0)), ls.interpolate(min(s + 0.5, ls.length))
            way = np.array([b.x - a.x, b.y - a.y])
            nrm = np.linalg.norm(way)
            if nrm < 1e-6:
                continue
            way /= nrm
            dot = float(sn @ (-way))
            if dot > 0.7:
                p = ls.interpolate(s)
                outer = np.array([-way[1] * out_sign, way[0] * out_sign])
                lat = float(np.array([sx - p.x, sz - p.y]) @ outer)
                if lat > float(lane["width"]) * 0.45:
                    if best_match is None or lat < best_match[0]:
                        best_match = (lat, lane, ls, s, way, dot)
        assert best_match is not None, f"sign[{sidx}] ({sk}) at ({sx},{sz}) is not facing traffic on the {side} kerb side"
        lat, lane, ls, s, way, dot = best_match
        # Distance from lane edge (kerb) must respect minimum kerb offset (within rounding tolerance).
        kerb_dist = lat - float(lane["width"]) * 0.5
        assert kerb_dist >= float(std["clearances"]["kerb_offset_m"]) - 0.20, f"sign[{sidx}] too close to carriageway ({kerb_dist:.2f}m)"
        # Driver sightline unobstructed by building walls.
        eye_s = max(0.0, s - min(float(std["clearances"]["sign_sight_m"]), max(4.0, ls.length * 0.6)))
        if s - eye_s >= 1.5 and wall_tree is not None:
            eye = ls.interpolate(eye_s)
            ray = LineString([(eye.x, eye.y), (sx, sz)])
            assert not len(wall_tree.query(ray, predicate="intersects")), f"sign[{sidx}] ({sk}) sightline blocked by building wall"

    # 3. Verify solids count matches upright drawn items 1:1.
    upright_count = sum(len(rows) for k, rows in data["set"].items() if not styles[k].get("flat", False))
    solid_count = len(data["solids"]["boxes"]) + len(data["solids"]["rounds"])
    assert solid_count == upright_count, f"solids ({solid_count}) != upright drawn items ({upright_count})"

    # 4. Verify sign atlas WebP is readable and every cell has opaque pixels.
    atlas = Image.open(furn_dir / "signs.bin").convert("RGBA")
    arr = np.asarray(atlas)
    aw, ah = atlas.size
    for name, uv in zip(data["names"], data["cells"]):
        x0, y0 = int(uv[0] * aw), int(uv[1] * ah)
        x1, y1 = max(x0 + 1, int((uv[0] + uv[2]) * aw)), max(y0 + 1, int((uv[1] + uv[3]) * ah))
        patch = arr[y0:y1, x0:x1]
        assert (patch[:, :, 3] > 200).sum() > 20, f"atlas cell {name!r} is blank"


def verify_fault_caught(map_dir, town_dir, furn_dir, std, label, mutate):
    """Inject a hand-crafted fault into a copy of furniture.json and assert verify_output() catches it."""
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        shutil.copy2(furn_dir / "signs.bin", tmp_dir / "signs.bin")
        data = json.loads((furn_dir / "furniture.json").read_text())
        mutate(data)
        (tmp_dir / "furniture.json").write_text(json.dumps(data))
        try:
            verify_output(map_dir, town_dir, tmp_dir, std)
        except AssertionError:
            return
        raise AssertionError(f"Fault was NOT caught: {label}")


def check_country_sign_visuals(work):
    """Verify VN, US, GB standards produce genuinely distinct sign shapes/colours and font=None fallback works."""
    vn = signs.load_standard("vn")
    us = signs.load_standard("us")
    gb = signs.load_standard("gb")

    def sample_center_and_edge(std, key, val=None):
        sh = signs.Sheet(std)
        cell = signs.draw_sign(sh, key, val)
        im = sh.cells[cell].convert("RGBA")
        arr = np.asarray(im)
        h, w = arr.shape[:2]
        return arr, w, h

    # Give Way: VN has yellow fill; GB has white fill; US has white fill + red text.
    vn_gw, w, h = sample_center_and_edge(vn, "give_way")
    gb_gw, gw, gh = sample_center_and_edge(gb, "give_way")
    vn_yellow = ((vn_gw[:, :, 0] > 200) & (vn_gw[:, :, 1] > 160) & (vn_gw[:, :, 2] < 80) & (vn_gw[:, :, 3] > 200)).sum()
    gb_white = ((gb_gw[:, :, 0] > 200) & (gb_gw[:, :, 1] > 200) & (gb_gw[:, :, 2] > 200) & (gb_gw[:, :, 3] > 200)).sum()
    gb_yellow = ((gb_gw[:, :, 0] > 200) & (gb_gw[:, :, 1] > 160) & (gb_gw[:, :, 2] < 80) & (gb_gw[:, :, 3] > 200)).sum()
    assert vn_yellow > 3000, f"VN give_way should have yellow fill, got {vn_yellow} px"
    assert gb_white > 2500 and gb_yellow < 50, f"GB give_way should have white fill (not yellow), got white={gb_white}, yellow={gb_yellow}"

    # Speed limit: VN is circular (transparent corners), US R2-1 is rectangular (opaque white corners, taller than wide).
    vn_sp, vw, vh = sample_center_and_edge(vn, "speed_limit", 50)
    us_sp, uw, uh = sample_center_and_edge(us, "speed_limit", 35)
    assert vn_sp[2, 2, 3] == 0, "VN speed limit must be circular (transparent corner)"
    assert us_sp[8, 8, 3] > 200 and uh > uw, f"US speed limit must be vertical rectangle, got {(uw, uh)}"

    # Crossing: VN is blue square, US is yellow diamond (transparent corners), GB is white/red triangle.
    us_cr, cw, ch = sample_center_and_edge(us, "crossing")
    assert us_cr[2, 2, 3] == 0, "US W11-2 crossing must be a diamond (transparent corners)"
    assert us_cr[ch // 2, int(cw * 0.22), 0] > 200 and us_cr[ch // 2, int(cw * 0.22), 2] < 80, "US W11-2 must be yellow"

    # Street nameplates: VN blue, US green, GB white.
    for std, expect in ((vn, "blue"), (us, "green"), (gb, "white")):
        sh = signs.Sheet(std)
        cell = signs.draw_street_name(sh, "Đường Lê Lợi" if expect == "blue" else "Main Street")
        arr = np.asarray(sh.cells[cell].convert("RGBA"))
        px = arr[arr.shape[0] // 2, 16, :3]
        if expect == "blue":
            assert px[2] > px[0] + 60, f"VN street plate not blue: {px}"
        elif expect == "green":
            assert px[1] > px[0] + 40 and px[1] > px[2] + 20, f"US street plate not green: {px}"
        else:
            assert px[0] > 200 and px[1] > 200 and px[2] > 200, f"GB street plate not white: {px}"

    # Verify multi-subset font picker never falls back to .notdef tofu glyphs for ASCII or Vietnamese.
    for family in ("oswald", "be-vietnam-pro"):
        fp = signs.FontPack(family)
        fonts_map = fp._fonts(48)
        notdef_s = fp._notdef.get(("vietnamese", 48))
        for ch in "STOP35ĐƯỜNG":
            picked = fp._pick(ch, fonts_map, 48)
            m = picked.getmask(ch)
            assert m.getbbox() is not None and (m.size, bytes(m)) != notdef_s, f"{family} produced tofu glyph for {ch!r}"

    # Font=None stroke fallback must still draw readable opaque strokes without errors.
    no_font = copy.deepcopy(us)
    no_font["font"] = None
    sh = signs.Sheet(no_font)
    for k, v in (("stop", None), ("speed_limit", 45)):
        c = signs.draw_sign(sh, k, v)
        arr = np.asarray(sh.cells[c].convert("RGBA"))
        assert (arr[:, :, 3] > 200).sum() > 500, f"stroke fallback failed for {k}"

    # Also run full US placement on the right-hand town to prove all three country standards run end-to-end.
    us_out = work / "furn_us"
    rep_us = furniture.build(work / "map_vn", work / "town_vn", "us", us_out)
    verify_output(work / "map_vn", work / "town_vn", us_out, us)
    us_data = json.loads((us_out / "furniture.json").read_text())
    us_sign_kinds = {s["kind"] for s in us_data["signs"]}
    assert "stop" in us_sign_kinds and "speed_limit" in us_sign_kinds, f"US signs missing expected kinds: {us_sign_kinds}"


def benchmark_invented_town(work):
    """Build time measurement for a larger invented 4x4 block town (~360m x 360m)."""
    map_dir, town_dir, furn_dir = work / "map_bench", work / "town_bench", work / "furn_bench"
    nodes, ways, spot = [], [], {}

    def node(x, z, **tags):
        key = (round(x, 2), round(z, 2))
        if key not in spot:
            spot[key] = len(nodes) + 1
            nodes.append([x, z, {}])
        nodes[spot[key] - 1][2].update({k.replace("__", ":"): str(v) for k, v in tags.items()})
        return spot[key]

    def way(pts, **tags):
        ways.append(([node(*p) for p in pts], {k.replace("__", ":"): str(v) for k, v in tags.items()}))

    coords = [-150, -75, 0, 75, 150]
    for z in coords:
        kind = "secondary" if z == 0 else "residential"
        w = "9.0" if z == 0 else "6.0"
        way([(x, z) for x in coords], highway=kind, name=f"Ave {z}", width=w, maxspeed="50" if z == 0 else "30", sidewalk="both", sidewalk__both__width="2.8")
    for x in coords:
        kind = "tertiary" if x == 0 else "residential"
        w = "7.5" if x == 0 else "6.0"
        way([(x, z) for z in coords], highway=kind, name=f"St {x}", width=w, maxspeed="40" if x == 0 else "30", sidewalk="both", sidewalk__both__width="2.6")
    for bx in coords[:-1]:
        for bz in coords[:-1]:
            hx, hz = bx + 12, bz + 12
            way([(hx, hz), (hx + 50, hz), (hx + 50, hz + 50), (hx, hz + 50), (hx, hz)], building="yes", building__levels="3")
    node(-40, 0, highway="crossing", crossing="marked")
    node(40, 6.0, highway="bus_stop", name="Central", shelter="yes", route_ref="10")
    _write_osm(map_dir, 21.0285, 105.8542, nodes, ways, half_x=175.0, half_z=175.0)
    street_build.build(map_dir, town_dir, {"side": "right"})

    times = []
    rep = None
    for _ in range(3):
        t0 = time.perf_counter()
        rep = furniture.build(map_dir, town_dir, "vn", furn_dir)
        times.append((time.perf_counter() - t0) * 1000.0)
    return min(times), max(times), rep


def check_signs_on_the_centreline(work):
    """A map puts STOP, GIVE WAY and speed on the line of the road: they must face those whom they are for."""
    nodes, ways, spot = [], [], {}

    def node(x, z, **tags):
        if (x, z) not in spot:
            spot[x, z] = len(nodes) + 1
            nodes.append([x, z, {}])
        nodes[spot[x, z] - 1][2].update(tags)
        return spot[x, z]

    def way(pts, **tags): ways.append(([node(*p) for p in pts], {k.replace("__", ":"): v for k, v in tags.items()}))

    walk = {"sidewalk": "both", "sidewalk__both__width": "3.0"}
    way([(-110, 0), (-50, 0), (0, 0), (60, 0), (110, 0)], highway="secondary", name="High Road", width="8.0", **walk)
    way([(0, -90), (0, -12), (0, 0), (0, 14), (0, 90)], highway="residential", name="Cross Road", width="6.0", **walk)
    node(0, -12, highway="stop")
    node(0, 14, highway="give_way")
    node(60, 0, traffic_sign="maxspeed", maxspeed="40", direction="backward")
    node(-50, 0, traffic_sign="maxspeed", maxspeed="40", direction="forward")
    # (kind, near x, near z) -> which way the plate looks: against those who come.
    want = {("stop", 0, -12): (0, -1), ("give_way", 0, 14): (0, 1), ("speed_limit", 60, 0): (1, 0), ("speed_limit", -50, 0): (-1, 0)}
    for country, side in (("vn", "right"), ("gb", "left")):
        map_dir, town_dir = work / f"line_{country}_map", work / f"line_{country}_town"
        _write_osm(map_dir, 20.0, 105.0, nodes, ways)
        street_build.build(map_dir, town_dir, {"side": side})
        furniture.build(map_dir, town_dir, country, work / f"line_{country}")
        made = json.loads((work / f"line_{country}" / "furniture.json").read_text())
        mapped = [r for r in made["signs"] if r["source"] == "map"]
        for (kind, x, z), look in want.items():
            near = [r for r in mapped if r["kind"] == kind and math.hypot(r["at"][0] - x, r["at"][2] - z) < 9]
            assert len(near) == 1, f"{country}: {len(near)} plates for the {kind} at {x}, {z}"
            turn = near[0]["turn"]
            assert math.sin(turn) * look[0] + math.cos(turn) * look[1] > 0.9, f"{country}: the {kind} at {x}, {z} looks the wrong way ({turn:.2f})"
        twice = [r for r in made["signs"] if r["why"] == "minor_junction"]
        assert not twice, f"{country}: {len(twice)} derived plates at a junction that the map has signed"
        again = [r for r in made["signs"] if r["why"] == "speed_after_junction" and any(math.hypot(r["at"][0] - m["at"][0], r["at"][2] - m["at"][2]) < 100 and math.cos(r["turn"] - m["turn"]) > 0.7 for m in mapped if m["kind"] == "speed_limit")]
        assert not again, f"{country}: a derived limit beside a mapped one"
        # What stands after a second try was not dropped: a bollard takes the place of a name plate, which moves on.
        name = next(r for r in made["set"]["post"] if r["why"] == "street_name")
        more = [*nodes, [name["at"][0], name["at"][2], {"barrier": "bollard"}]]
        _write_osm(map_dir, 20.0, 105.0, more, ways)
        street_build.build(map_dir, town_dir, {"side": side})
        furniture.build(map_dir, town_dir, country, work / f"line_{country}")
        then = json.loads((work / f"line_{country}" / "furniture.json").read_text())
        plates = lambda m: sum(r["why"] == "street_name" for r in m["set"]["post"])
        lost = lambda m: sum(d["why"] == "street_name" for d in m["dropped"])
        assert name["at"] not in [r["at"] for r in then["set"]["post"]], f"{country}: the bollard is not in the way of the plate"
        assert plates(then) == plates(made) and lost(then) == lost(made), f"{country}: {plates(made)} plates and {lost(made)} dropped became {plates(then)} and {lost(then)}"
        assert sum(then["dropped_counts"].values()) == len(then["dropped"]), f"{country}: the counts are not the list"
    print("PASS signs on the line of a road: each faces those it is for, none twice")


def main():
    keep = len(sys.argv) > 1
    work = Path(sys.argv[1]) if keep else Path(tempfile.mkdtemp(prefix="street_furn_"))
    work.mkdir(parents=True, exist_ok=True)
    try:
        # 1. Context A: Dense old quarter on the RIGHT side with Vietnam QCVN 41:2024 rules.
        build_old_quarter_right(work / "map_vn", work / "town_vn")
        rep_vn = furniture.build(work / "map_vn", work / "town_vn", "vn", work / "furn_vn")
        # Determinism check.
        h1 = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in (work / "furn_vn").iterdir()}
        furniture.build(work / "map_vn", work / "town_vn", "vn", work / "furn_vn")
        h2 = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in (work / "furn_vn").iterdir()}
        assert h1 == h2, "VN build is not deterministic"

        vn_std = signs.load_standard("vn")
        verify_output(work / "map_vn", work / "town_vn", work / "furn_vn", vn_std)
        vn_data = json.loads((work / "furn_vn/furniture.json").read_text())
        vn_sign_kinds = {s["kind"] for s in vn_data["signs"]}
        assert "give_way" in vn_sign_kinds, f"VN missing derived give_way at minor junction: {vn_sign_kinds}"
        assert "speed_limit" in vn_sign_kinds, f"VN missing derived speed_limit after junction: {vn_sign_kinds}"
        assert "no_entry" in vn_sign_kinds, f"VN missing derived no_entry at one-way exit: {vn_sign_kinds}"
        assert "bus_stop" in vn_sign_kinds and "bus_plate" in vn_sign_kinds, f"VN missing derived bus stop pole: {vn_sign_kinds}"
        assert "crossing" in vn_sign_kinds, f"VN missing derived crossing sign: {vn_sign_kinds}"
        assert "street_name" in vn_sign_kinds, f"VN missing derived street nameplates: {vn_sign_kinds}"
        assert rep_vn["by_source"].get("map", 0) >= 5, f"VN too few mapped items: {rep_vn['by_source']}"
        assert rep_vn["by_source"].get("derived", 0) >= 15, f"VN too few derived items: {rep_vn['by_source']}"
        # Confirm intentional conflicts were caught & counted!
        dc = rep_vn["dropped_counts"]
        for reason in ("crossing_or_ramp", "door", "overlap", "narrow_pavement", "on_lane"):
            assert dc.get(reason, 0) >= 1, f"VN did not record expected drop reason {reason!r}: {dc}"

        # 2. Context B: Wide road with driveways on the LEFT side with UK TSRGD 2016 rules.
        build_wide_road_left(work / "map_gb", work / "town_gb")
        rep_gb = furniture.build(work / "map_gb", work / "town_gb", "gb", work / "furn_gb")
        gb_std = signs.load_standard("gb")
        verify_output(work / "map_gb", work / "town_gb", work / "furn_gb", gb_std)
        gb_data = json.loads((work / "furn_gb/furniture.json").read_text())
        gb_sign_kinds = {s["kind"] for s in gb_data["signs"]}
        assert "give_way" in gb_sign_kinds, f"GB missing derived give_way on left side: {gb_sign_kinds}"
        assert "speed_limit" in gb_sign_kinds, f"GB missing derived speed_limit on left side: {gb_sign_kinds}"
        assert "bus_stop" in gb_sign_kinds, f"GB missing derived bus stop pole: {gb_sign_kinds}"
        assert "shelter" in gb_data["set"], "GB missing mapped bus shelter"
        assert rep_gb["dropped_counts"].get("driveway", 0) >= 2, f"GB did not drop driveway-blocking items: {rep_gb['dropped_counts']}"
        assert rep_gb["dropped_counts"].get("crossing_or_ramp", 0) >= 1, f"GB did not drop crossing item: {rep_gb['dropped_counts']}"

        # 3. Verify distinct sign standards (VN vs US vs GB) + font=None fallback.
        check_country_sign_visuals(work)
        check_signs_on_the_centreline(work)

        # 4. Hand-injected fault suite: confirm every check actually fails on a real fault!
        faults_caught = 0

        def inject_on_lane(d):
            d["set"].setdefault("bench", []).append({"at": [10.0, 0.0, 2.0], "turn": 0.0, "source": "map", "why": "fault"})
        verify_fault_caught(work / "map_vn", work / "town_vn", work / "furn_vn", vn_std, "bench on driving lane", inject_on_lane)
        faults_caught += 1

        def inject_on_crossing(d):
            d["set"].setdefault("bin", []).append({"at": [-35.0, 0.13, 5.1], "turn": 0.0, "source": "map", "why": "fault"})
        verify_fault_caught(work / "map_vn", work / "town_vn", work / "furn_vn", vn_std, "bin on crossing/ramp", inject_on_crossing)
        faults_caught += 1

        def inject_on_driveway(d):
            d["set"].setdefault("hydrant", []).append({"at": [-75.0, 0.13, -8.5], "turn": 0.0, "source": "map", "why": "fault"})
        verify_fault_caught(work / "map_gb", work / "town_gb", work / "furn_gb", gb_std, "hydrant on driveway", inject_on_driveway)
        faults_caught += 1

        def inject_on_door(d):
            d["set"].setdefault("bin", []).append({"at": [-20.0, 0.13, 7.3], "turn": 0.0, "source": "map", "why": "fault"})
        verify_fault_caught(work / "map_vn", work / "town_vn", work / "furn_vn", vn_std, "bin blocking door", inject_on_door)
        faults_caught += 1

        def inject_overlap(d):
            first = copy.deepcopy(d["set"]["hydrant"][0])
            d["set"]["hydrant"].append(first)
        verify_fault_caught(work / "map_vn", work / "town_vn", work / "furn_vn", vn_std, "two overlapping hydrants", inject_overlap)
        faults_caught += 1

        def inject_flipped_sign(d):
            for s in d["signs"]:
                if s["kind"] == "give_way":
                    s["turn"] = round(s["turn"] + math.pi, 3)
                    break
        verify_fault_caught(work / "map_vn", work / "town_vn", work / "furn_vn", vn_std, "sign facing away from driver", inject_flipped_sign)
        faults_caught += 1

        def inject_occluded_sign(d):
            # Move a speed_limit sign behind a house wall so driver sightline crosses the building!
            for s in d["signs"]:
                if s["kind"] == "speed_limit":
                    s["at"] = [-18.0, 2.35, 16.0]
                    break
        verify_fault_caught(work / "map_vn", work / "town_vn", work / "furn_vn", vn_std, "sign occluded behind building wall", inject_occluded_sign)
        faults_caught += 1

        def inject_wrong_side(d):
            # Move a left-hand GB give_way sign to the opposite (right) side of Oak Close.
            for s in d["signs"]:
                if s["kind"] == "give_way":
                    s["at"][0] = 20.0 + (20.0 - s["at"][0])
                    break
        verify_fault_caught(work / "map_gb", work / "town_gb", work / "furn_gb", gb_std, "left-hand sign placed on wrong kerb side", inject_wrong_side)
        faults_caught += 1

        def inject_missing_solid(d):
            d["solids"]["rounds"].pop()
        verify_fault_caught(work / "map_vn", work / "town_vn", work / "furn_vn", vn_std, "drawn item missing solid collision", inject_missing_solid)
        faults_caught += 1

        # 5. Build time benchmark on 4x4 block invented town.
        t_min, t_max, rep_bench = benchmark_invented_town(work)
        print(
            f"PASS street furniture: VN ({sum(rep_vn['counts'].values())} items, {rep_vn['signs']} signs, dropped {rep_vn['dropped_total']}: {rep_vn['dropped_counts']}); "
            f"GB ({sum(rep_gb['counts'].values())} items, {rep_gb['signs']} signs, dropped {rep_gb['dropped_total']}: {rep_gb['dropped_counts']}); "
            f"{faults_caught} hand-injected faults caught; "
            f"4x4 town build {t_min:.0f}-{t_max:.0f} ms ({sum(rep_bench['counts'].values())} items, {rep_bench['signs']} signs)"
        )
    finally:
        if not keep:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
