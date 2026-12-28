"""What stands beside the streets of two invented towns that share nothing, one flat and driven on the left, one on hills: python3 tests/kerb_street.py WORK
WORK holds the towns of tests/streets.py. Leaves WORK/things_NAME for tests/anka_standing.gd."""
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.kerbside import street


def case(work, name, at, askew):
    base, kerb = street.ground(work / name)
    x, z = at
    high = float(base(x + 60, z)) + 6.4
    plan = {"poles": [{"at": [x + 30 * k, z + 4 * k], "along": [-.13, .99], "high": 12.0 + k, "arms": [[11.5 + k, 3.0], [9.8, 2.4 if k else 1.2]]} for k in range(3)],
            "wires": [[0, 1], [2, 1]], "lamps": [{"at": [x, z + 9], "to": [x + 2.2, z + 9], "high": 9.0}], "stops": [{"at": [x + 5, z + 9], "to": [0, 1], "all": True}],
            "buses": [{"at": [x + 12, z + 9], "to": [0, -1], "canopy": True, "bench": True, "bin": True}, {"at": [x + 20, z + 9], "to": [1, 0]}], "bins": [{"at": [x, z - 5]}], "hydrants": [{"at": [x, z - 7]}],
            "decks": [{"zero": [x + 60, z], "way": [np.cos(askew), np.sin(askew)], "edge": [-9, 9], "ends": [[-16, 12], [-10, 18]], "deck": [[-20, high], [20, high + .3]], "slab": .2, "beam": [1.0, .35, 2.3], "bents": [.3, .7],
                       "column": [.8, 5.0], "barrier": .8, "middle": 0.0, "walls": [{"line": [[-30, 9], [30, 9]], "top": high + 3}]}]}
    out = work / ("things_" + name)
    said = street.build(plan, work / name, out)
    made = json.loads((out / "street.json").read_text())
    ground = lambda px, pz: float(base(px, pz)) + kerb
    blob = (out / "street.glb.bin").read_bytes()
    size = int.from_bytes(blob[12:16], "little")
    doc, data = json.loads(blob[20:20 + size]), blob[28 + size:]

    def read(k):
        a = doc["accessors"][k]
        v = doc["bufferViews"][a["bufferView"]]
        kind, wide = {5126: "<f4", 5125: "<u4", 5121: "u1"}[a["componentType"]], {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.frombuffer(data, kind, a["count"] * wide, v["byteOffset"]).reshape(-1, wide)

    points, wires = [], []
    for mesh in doc["meshes"]:
        for part in mesh["primitives"]:
            finish, p, n = doc["materials"][part["material"]]["name"], read(part["attributes"]["POSITION"]), read(part["attributes"]["NORMAL"])
            f = read(part["indices"]).reshape(-1, 3)
            t = p[f].astype(float)
            cross = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
            assert f.max() < len(p) and (np.einsum("ij,ij->i", cross, n[f].sum(1)) > -1e-9).all(), f"{name}: {finish} is inside out"
            assert finish in ("plain", "wire", "lamp.glass"), f"{name}: {finish} has no colour"
            (wires if finish == "wire" else points).append(p)
    points, wires = np.concatenate(points), np.concatenate(wires)
    # Seen from the side a wire hangs lower in its middle than where it is held, and all of them end at an arm.
    near = np.hypot(wires[:, 0] - x, wires[:, 2] - z) < 2.0
    assert near.any() and (wires[near][:, 1] - ground(x, z)).max() > 11.4, f"{name}: no wire reaches the upper arm"
    assert wires[:, 1].min() > min(ground(p["at"][0], p["at"][1]) for p in plan["poles"]) + 8.0, f"{name}: a wire hangs into the street"
    # Every post stands on the ground where the plan has it.
    for p in [q for key in ("poles", "lamps", "stops", "buses", "bins", "hydrants") for q in plan[key]]:
        assert any(abs(r[0] - p["at"][0]) < .02 and abs(r[1] - p["at"][1]) < .02 for r in made["posts"]), f"{name}: nothing stops anybody at {p}"
        q = points[np.hypot(points[:, 0] - p["at"][0], points[:, 2] - p["at"][1]) < .3]
        assert abs(q[:, 1].min() - ground(*p["at"])) < .11, f"{name}: {p} stands {q[:, 1].min() - ground(*p['at']):.2f} m over its ground"
    light = made["lamps"][0]
    assert abs(light[0] - x - 2.2) < .4 and abs(light[1] - ground(x, z + 9) - 9.0) < .3, f"{name}: the lamp shines at {light}"
    # The bridge: nothing of it in the way of a truck but its columns, and the wall stands on it.
    d = plan["decks"][0]
    way = np.array(d["way"])
    s, o = ((points[:, [0, 2]] - d["zero"]) @ way, (points[:, [0, 2]] - d["zero"]) @ [-way[1], way[0]])
    under = points[(abs(s) < 3) & (abs(o) < 8.4) & (points[:, 1] > high - 2)]
    # The road over it rises by 0.3 m from end to end, so it is 0.15 higher in the middle.
    hangs = high + .15 - under[:, 1].min()
    assert .95 < hangs < 1.1, f"{name}: its underside hangs {hangs:.2f} m below the road"
    columns = [r for r in made["posts"] if len(r) == 5 and r[2] == .8]
    assert len(columns) >= 6 and all(r[3] < high for r in columns), f"{name}: {len(columns)} columns"
    tops = [w[4] for w in made["walls"]]
    assert abs(max(tops) - high - 3) < .001, f"{name}: the wall on it"
    assert said["triangles"] < 12000, said
    return said


if __name__ == "__main__":
    work = Path(sys.argv[1])
    print("KERB STREET OK", case(work, "town_left", (-40.0, 20.0), 0.0)["triangles"], case(work, "town_high", (10.0, -30.0), 0.7)["triangles"])
