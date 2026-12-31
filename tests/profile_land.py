"""Terrain behind the road. A dry hairpin and an estuary crossing in unrelated frames."""
import json
import math
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.landscape import profile, profile_land
from tools.streets.town import Plane


def survey(folder, wet, pieces=2):
    source = folder / "source"
    source.mkdir(parents=True, exist_ok=True)
    plane = Plane(53 if wet else -21, 0)
    rows = []
    offsets = [-432, -240, -128, -80, -48, -24, -16, -10, -6, -3, 0, 3, 6, 10, 16, 24, 48, 80, 128, 240, 432]
    buildings = []
    for i in range(121):
        if wet:
            x, z, bearing, hw = 5 * i, 0, 90, 7.2
            grade = 9 + i / 100
            flags = 1 if 40 <= i <= 77 else 0
            shore = -34 if not flags else -5
        else:
            # Radius is much smaller than the reach of the cross sections.
            bend = np.clip(i - 38, 0, 44) * math.pi / 44
            x = 35 * (1 - math.cos(bend))
            z = -35 * math.sin(bend) + max(38 - i, i - 82, 0) * 2.5
            bearing, hw = math.degrees(bend), 14
            grade = 1250 + .025 * x - .07 * z
            flags = 2 if 12 <= i <= 21 else 0
            shore = None
        right = np.array([math.cos(math.radians(bearing)), math.sin(math.radians(bearing))])
        heights, colours, surface = [], [], []
        for off in offsets:
            u, v = np.array([x, z]) + off * right
            water = wet and (v < -34 or (200 <= u <= 385 and v < 24))
            y = (grade - 12 if water else grade + .04 * v) if wet else 1250 + .025 * u - .07 * v
            heights.append(y)
            colours.append(0x11475b if water else 0x99a962)
            surface.append("O" if water else "T" if off > 15 else "G")
        s = 0 if i == 0 else rows[-1][0] + math.hypot(x - before[0], z - before[1])
        before = x, z
        lanes = (2 if wet else 4) + int(24 <= i <= 28 and pieces == 2)
        rows.append([s, x / plane.east, plane.lat - z / plane.north, grade, bearing, flags, heights, colours,
                     "".join(surface), lanes, hw, 1.2, shore])
        if i == 15:
            u, v = np.array([x, z]) + 20 * right
            buildings.append([u / plane.east, plane.lat - v / plane.north, 12, 9, bearing, 7])
    index = dict(version=1, distance_m=s, offsets_m=offsets, segments=[])
    span = 120 // pieces
    for i, name in enumerate("abcd"[:pieces]):
        entry = dict(version=1, id=name, offsets_m=offsets, rows=rows[span*i:span*(i+1)+1], buildings=[] if i else buildings)
        path = name + ".json"
        (source / path).write_text(json.dumps(entry))
        index["segments"].append(dict(id=name, file=path))
    (source / "index.json").write_text(json.dumps(index))
    profile.pack(source, folder)


def inspect(folder, wet):
    survey(folder, wet)
    profile_land.prepare(folder)
    entries = json.loads((folder / "index.json").read_text())["segments"]
    tiles = []
    for entry in entries:
        tile = profile_land.unpack((folder / entry["land"]).read_bytes())
        vertices, faces = tile["points"], tile["triangles"]
        assert len(vertices) > 60 and len(faces) > len(vertices)
        assert np.isfinite(vertices).all()
        assert np.min(faces) >= 0 and np.max(faces) < len(vertices)
        # Godot's clockwise winding seen from above.
        a, b, c = vertices[faces].transpose(1, 0, 2)
        assert np.all(np.cross(c - a, b - a)[:, 1] > 0), "overturned terrain"
        assert np.all(tile["normals"][:, 1] > 0)
        assert np.allclose(np.linalg.norm(tile["normals"],axis=1), 1, atol=.001)
        assert len(tile["colors"]) == len(tile["cover"]) == len(vertices)
        assert np.any(tile["cover"] == ord("O")) == wet
        world = vertices.astype("f8") + [entry["base_x"], 0, entry["base_z"]]
        keys = [tuple(p) for p in world]
        edges = set()
        for i, j, k in faces:
            for a,b in ((i,j),(j,k),(k,i)):
                edge = (keys[a],keys[b])
                if edge[::-1] in edges: edges.remove(edge[::-1])
                else:
                    assert edge not in edges
                    edges.add(edge)
        tiles.append(edges)
        try: profile_land.unpack((folder / entry["land"]).read_bytes()[:-1])
        except ValueError: pass
        else: raise AssertionError("truncated terrain accepted")
    assert len(tiles[0].intersection({e[::-1] for e in tiles[1]})) >= 4
    assert not tiles[0].intersection(tiles[1]), "overlapping ground at the seam"


def crossing():
    # The same track passes over itself. Nearest in the map is the bridge. Bare earth
    # measured off the verge must never plug the road below it.
    lines = np.array([[-20,0,13,4,1,0], [0,0,13,4,1,0], [20,0,13,4,1,0],
                      [50,-30,8,4,0,0], [0,-20,5,4,0,0], [0,0,5,4,0,0], [0,20,5,4,0,0]], float)
    samples = np.array([[2,0,7,0,65,0], [18,0,3,0,65,0]], float)
    _, kept = profile_land._ground(lines, samples)
    assert len(kept) == 1 and kept[0,0] == 18 and kept[0,2] == 3, "filled in underpass"


def bridge_boundaries():
    # A flag at x=0 starts a bridge that ends at x=8. The high approach
    # just before it and the bed just below its far end are different ground.
    lines = np.array([[x,0,12,4,int(x == 0),0,0,1] for x in (-8,0,8,16)],float)
    samples = np.array([[-2,0,16,0,65,0], [6,0,2,0,65,0]],float)
    _, kept = profile_land._ground(lines,samples)
    assert np.array_equal(kept[:,:3],[[6,0,2]]), "a bridge flag belongs to the following span"

    # A face above the last ground span must sit below the deck even
    # where its next station starts the bridge.
    bank = np.array([[-6,-1,15],[-6,1,15],[-2,0,15]],float)
    tri = profile_land.Delaunay(bank[:,:2])
    profile_land._clear(lines,bank,tri,np.zeros(2))
    assert np.max(bank[:,2]) < 12, "high face on the approach to a bridge"


def shoreline():
    # A neighbouring tile can contain an ocean far outside this inland frame.
    lines = np.array([[8.,0.],[24.,0.]])
    points = np.array([[8.,10.,8.], [8.,-6.,4000.]])
    cover = np.array([ord("G"),ord("O")])
    sheet, _ = profile_land._bed(lines,points,cover,ord("O"),.9)
    assert not sheet.size, "distant water clamped onto a dry section"
    # The observed beach may lie much closer to the road than the nearest
    # underwater sample. Keep a shallow cell at that datum on either side.
    for side in (-1,1):
        points[1,2] = 232.*side
        cut = np.array([[8.,56.*side]])
        sheet, frame = profile_land._bed(lines,points,cover,ord("O"),.9,cut)
        x,z = np.floor((cut[0]-frame[:2])/profile_land.BED).astype(int)
        assert 0. <= .9 - sheet[z,x] < .5
        x,z = np.floor((points[1,[0,2]]-frame[:2])/profile_land.BED).astype(int)
        assert sheet[z,x] == -6., "lost surveyed shoal"


def shared_grid():
    # Repeated squares two hundred kilometres from the origin. A Delaunay tie can
    # legitimately resolve either way. Both windows must choose the same diagonal.
    def patch(first):
        i = np.arange(first,first+100)
        x = -210000 + i * 8
        z = np.full_like(x, 130000)
        lines = np.column_stack((x,z,i*.01,0*i+5,0*i,0*i,0*i,0*i+1))
        samples = np.vstack([np.column_stack((x,z+8*j,i*.01-.1,0*i,0*i+65,0*i+1)) for j in range(-4,5)])
        points,faces,_,_ = profile_land._surface(lines,samples)
        seen = points[faces,:2]
        zone = seen[:,:,0].mean(axis=1)+210000
        return {tuple(sorted(map(tuple, f))) for f in seen[(zone>400)&(zone<600)]}
    left,right = patch(0),patch(30)
    assert left == right and len(left)>300, "inconsistent choices of diagonal"


def infill(folder, wet):
    # A sounding under the estuary bridge and an outcrop beside the hairpin.
    # Use different local origins. Neither survey can move a point of the road.
    survey(folder, wet, pieces=4 if wet else 2)
    before = profile_land.prepare(folder)
    wanted = "c" if wet else "a"
    observed = []

    def detail(section):
        if section["id"] != wanted: return []
        anchor = section["points"][6]
        x, _, z = anchor
        if wet:
            assert section["base_x"] != 0 and section["flags"][6] & 1
            point = [x + 1.25, -7.25, z + 2.5, 0x397181, ord("O")]
        else:
            point = [x - 27.75, 1267.5, z + .25, 0xafa069, ord("R")]
        observed.append(np.array(point[:3]) + [section["base_x"], 0, section["base_z"]])
        # A spurious high return on the approach must be cleared, unlike the
        # measured bed under a raised span.
        approach = section["points"][-6] if wet else anchor
        readings = [point, [approach[0], 9999, approach[2], 0, ord("Q")]]
        if wet:
            # C ends where D begins. Keep a new sounding beside that seam,
            # but never overwrite D's own sample at its first cross section.
            edge = section["points"][-1]
            readings += [[edge[0], 5000, edge[2] - 16, 0, ord("Q")],
                         [edge[0] - 2.5, 1.5, edge[2] + 12, 0x746332, ord("Z")]]
        return readings

    after = profile_land.prepare(folder, infill=detail)
    assert len(observed) == 1
    found = False
    joins = []
    for old, row in zip(before["segments"], after["segments"]):
        assert old["sha256"] == row["sha256"]
        tile = profile_land.unpack((folder / row["land"]).read_bytes())
        world = tile["points"].astype(float) + [row["base_x"], 0, row["base_z"]]
        assert np.max(world[:, 1]) < 2000 and ord("Q") not in tile["cover"]
        if wet and ord("Z") in tile["cover"]:
            joins.append(world[tile["cover"] == ord("Z")][0])
        hits = np.flatnonzero(np.linalg.norm(world - observed[0], axis=1) < .04)
        if len(hits):
            found = True
            assert len(hits) == 1 and tile["cover"][hits[0]] == ord("O" if wet else "R")
    assert found, "the extra observation did not reach the terrain"
    if wet: assert len(joins) == 2 and np.array_equal(*joins)
    assert after == profile_land.prepare(folder, infill=detail)
    assert before == profile_land.prepare(folder, infill=lambda section: None)
    original = (folder / "index.json").read_bytes()
    for wrong in ([0, 1, 2], [0, math.nan, 0, 0, 75], [0, 1, 0, 2**24, 75],
                  [0, 1, 0, 1, 128], [0, 1, 0, 1, 71.5], [2e6, 1, 0, 1, 75],
                  [0, 1, 0, 1, ord("X")], [0, 1, 900, 1, 75], ["0", 1, 0, 1, 75]):
        try: profile_land.prepare(folder, infill=lambda section: [wrong])
        except ValueError: pass
        else: raise AssertionError("invalid survey accepted")
        assert (folder / "index.json").read_bytes() == original
    if wet:
        def wrong_arm(section):
            if section["id"] == "a":
                return [[500 - section["base_x"], 70, 16 - section["base_z"], 0, ord("R")]]
        try: profile_land.prepare(folder, infill=wrong_arm)
        except ValueError as error: assert "non-adjacent" in str(error)
        else: raise AssertionError("infill reached a non-neighbouring road")
    # Leave the detailed version for the native ground reader too.
    profile_land.prepare(folder, infill=detail)


def test(path):
    shoreline()
    crossing()
    bridge_boundaries()
    shared_grid()
    infill(path / "soundings", True)
    infill(path / "outcrop", False)
    inspect(path / "hairpin", False)
    inspect(path / "estuary", True)
    print("PROFILE TERRAIN OK: no reversed triangles or overlapping joins")


if __name__ == "__main__":
    if len(sys.argv) == 2: test(Path(sys.argv[1]))
    else:
        with TemporaryDirectory() as tmp: test(Path(tmp))
