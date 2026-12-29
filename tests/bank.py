"""A bank beside a street in two towns that share nothing: python3 tests/bank.py WORK
WORK holds the towns of tests/streets.py. In one, flat, the ground climbs 18 m behind a wall and the survey counts in centimetres; in the other, on hills, a hollow falls away from the edge of a road, in metres and with the colours of a photograph.
Leaves WORK/bank_NAME for tests/anka_bank.gd."""
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.kerbside import street
from tools.streets import bank


def read(file):
    blob = file.read_bytes()
    size = int.from_bytes(blob[12:16], "little")
    doc, data = json.loads(blob[20:20 + size]), blob[28 + size:]

    def column(k):
        a = doc["accessors"][k]
        v = doc["bufferViews"][a["bufferView"]]
        kind, wide = {5126: "<f4", 5125: "<u4", 5121: "u1"}[a["componentType"]], {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.frombuffer(data, kind, a["count"] * wide, v["byteOffset"]).reshape(-1, wide)

    for mesh in doc["meshes"]:
        for part in mesh["primitives"]:
            at = part["attributes"]
            yield doc["materials"][part["material"]]["name"], column(at["POSITION"]), column(at["NORMAL"]), column(at["COLOR_0"]), column(part["indices"]).reshape(-1, 3)


def case(work, name, corner, climbs, unit, colour):
    base, kerb = street.ground(work / name)
    x0, z0 = corner
    ring = [[x0, z0], [x0 + 60, z0], [x0 + 60, z0 + 30], [x0, z0 + 30]]
    top = lambda x, z: np.asarray(base(np.ravel(x), np.ravel(z)), float).reshape(np.shape(x)) + kerb
    gx, gz = np.meshgrid(x0 - 10 + np.arange(81.0), z0 - 10 + np.arange(51.0))
    # It leaves the ground upright at z0 and comes back to it at the far side.
    inside = np.clip(gz - z0, 0, 30)
    high = top(gx, gz) + np.where(gz >= z0 - 1, climbs * (.1 + .9 * np.sin(np.pi * np.clip(inside / 30, 0, 1))), 0)
    kept = np.rint(high / unit).astype("i2") if unit != 1 else high.astype("f4")
    more = {} if unit == 1 else {"unit": unit}
    if colour: more["colour"] = np.full((*high.shape, 3), colour, "u1")
    np.savez(work / f"bank_{name}.npz", height=kept, at=[x0 - 10, z0 - 10], step=1.0, **more)
    plan = {"outline": ring, "sheer": [ring[:2]], "survey": f"bank_{name}.npz", "tones": ["#202020", "#e0e0e0"]}
    out = work / ("bank_" + name)
    said = bank.build(plan, work / name, out, work)
    surface = {}
    for finish, p, n, c, f in read(out / "bank.glb.bin"):
        t = p[f].astype(float)
        cross = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        assert (np.einsum("ij,ij->i", cross, n[f].sum(1)) > -1e-9).all(), f"{name}: {finish} is inside out"
        surface.setdefault(finish, []).append((t, p, c, abs(cross[:, 1]).sum() / 2))
    slope, wall = surface["bank"], np.concatenate([r[1] for r in surface["bank.wall"]])
    assert abs(sum(r[3] for r in slope) - 1800) < 2, f"{name}: the slope covers {sum(r[3] for r in slope):.0f} of 1800 square metres"
    p = np.concatenate([r[1] for r in slope])
    # As high as the survey where nothing pulls at it, whatever that counted in; and on the town's ground along the rim that is no wall.
    deep = (p[:, 0] > x0 + 4) & (p[:, 0] < x0 + 56) & (p[:, 2] > z0 + 1) & (p[:, 2] < z0 + 26)
    want = top(p[:, 0], p[:, 2]) + climbs * (.1 + .9 * np.sin(np.pi * np.clip((p[:, 2] - z0) / 30, 0, 1)))
    assert abs(p[deep, 1] - want[deep]).max() < .25, f"{name}: {abs(p[deep, 1] - want[deep]).max():.2f} m off the survey"
    rim = (abs(p[:, 2] - z0 - 30) < .01) | ((abs(p[:, 0] - x0) < .01) | (abs(p[:, 0] - x0 - 60) < .01)) & (p[:, 2] > z0 + .1)
    assert abs(p[rim, 1] - top(p[rim, 0], p[rim, 2])).max() < .02 and said["rim_off"] < .02, f"{name}: a gap along the rim"
    # The wall closes the gap between both grounds, and nobody walks through it.
    assert abs(wall[:, 2] - z0).max() < .01 and np.ptp(wall[:, 0]) > 55, f"{name}: the wall stands elsewhere"
    told = json.loads((out / "bank.json").read_text())
    assert len(told["walls"]) == said["walls"] and all(w[4] > w[5] + .2 for w in told["walls"]), name
    if colour:
        c = np.concatenate([r[2] for r in slope])[:, :3].astype(float)
        c = c / 255 if c.max() > 1 else c
        assert c.std(0).max() < .01 and c[0].argmax() == np.argmax(colour), f"{name}: the photograph's colour is {c[0]}"
    crossed = {**plan, "outline": [ring[0], ring[2], ring[1], ring[3]]}
    try: bank.build(crossed, work / name, out / "no", work)
    except SystemExit as no: assert "crosses itself" in str(no)
    else: raise AssertionError("an outline that crosses itself is taken")
    # For the test in the engine: places and how high they are.
    at = [[x0 + 30, z0 + 15], [x0 + 12.4, z0 + 9.7], [x0 + 50, z0 + 21]]
    (work / f"bank_{name}.json").write_text(json.dumps([[x, z, float(top(np.array(x), np.array(z)) + climbs * (.1 + .9 * np.sin(np.pi * (z - z0) / 30)))] for x, z in at] + [[x0 - 30, z0 - 30, None]]))
    return said


if __name__ == "__main__":
    work = Path(sys.argv[1])
    print("BANK OK", case(work, "town_left", (-60.0, 30.0), 18.0, .01, None)["triangles"], case(work, "town_high", (0.0, -70.0), -9.0, 1, (90, 140, 60))["triangles"])
