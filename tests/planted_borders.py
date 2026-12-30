"""Check the fitted stem, leaf atlas and the repeatability of the street grove.

    python3 tests/planted_borders.py [assets/plants/street]

Uses only the packed grove and measurements. No source scan download is needed.
"""
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.planting import borders, grow


def packed(path):
    payload = path.read_bytes()
    n = int.from_bytes(payload[12:16], "little")
    plan = json.loads(payload[20:20+n])

    def read(i):
        entry = plan["accessors"][i]
        view = plan["bufferViews"][entry["bufferView"]]
        dtype = {5126: "<f4", 5125: "<u4", 5121: "u1"}[entry["componentType"]]
        data = np.frombuffer(payload, dtype, view["byteLength"] // np.dtype(dtype).itemsize,
                             28+n+view["byteOffset"])
        return data.reshape(entry["count"], -1)

    for mesh in plan["meshes"]:
        for part in mesh["primitives"]:
            surface = plan["materials"][part["material"]]["name"]
            p, normals, uv = [read(part["attributes"][k]) for k in ("POSITION", "NORMAL", "TEXCOORD_0")]
            yield mesh["name"], surface, p, normals, uv, read(part["indices"]).reshape(-1, 3)


def rings(p, normals, uv, level, scans, sheet):
    sides = 14 if level == "near" else 7
    v = p.reshape(-1, sides+1, 3)
    n = normals.reshape(v.shape)
    np.testing.assert_allclose(v[:, 0], v[:, -1], atol=1e-6)
    np.testing.assert_allclose(n[:, 0], n[:, -1], atol=1e-6)
    centres = v[:, :-1].mean(1)
    np.testing.assert_allclose(centres[:2], [[0, -.06, 0], [0, 0, 0]], atol=1e-6)
    delta = v - centres[:, None]
    radius = np.linalg.norm(delta, axis=-1)
    assert np.max(np.ptp(radius, axis=1)) < 1e-5
    assert ((delta * n).sum(-1) / radius).min() > .8
    assert abs(radius[1, 0] - sheet["flare"][0][1]) < .0001
    assert np.max(abs(n[:, :, 1])) > .18
    assert np.diff(centres[:, 1]).min() > .0001
    # Both lips of every ridge follow the row of a dark scar in the
    # repeating bark scan. Mid-distance trunks retain only the flare.
    if level == "near":
        s = uv[::sides+1, 1]
        step = np.diff(s)
        ridges, = np.where(np.isclose(step[1:], sheet["width"], atol=1e-5) &
                           np.isclose(step[:-1], sheet["width"], atol=1e-5))
        ridges += 1
        assert len(ridges) >= 17
        marks = s[ridges] / scans["metres"] % 1 * scans["pixels"]
        assert np.max(np.min(abs(marks[:, None] - scans["rows"]), axis=1)) < .01
        r = radius[:, 0]
        lift = r[ridges] - (r[ridges-1] + r[ridges+1]) * .5
        assert abs(np.median(lift) - sheet["rise"]) < .0001


def check(path, field, specs, number, variant, atlas, recipes, details):
    count = {"near": 0, "mid": 0}
    highest = 0.
    sheets = recipes["plants"]
    palm = specs["form"] == "palm"
    if palm:
        sheet = sheets[specs["source"]]
        bark = {**details["barks"][sheet["bark"]], **sheet["bark_scan"]}
        # The distance atlas and the existing crown are still partners.
        if field == specs["source"]:
            old = grow.palm(sheet, sheet["seeds"][number])
    for level, surface, p, n, uv, faces in packed(path):
        count[level] += len(faces)
        if level == "near": highest = max(highest, p[:, 1].max())
        assert np.isfinite(p).all() and np.isfinite(uv).all()
        np.testing.assert_allclose(np.linalg.norm(n, axis=1), 1., atol=1.e-5)
        a, b, c = p[faces].transpose(1, 0, 2)
        cross = np.cross(b-a, c-a)
        assert np.linalg.norm(cross, axis=1).min() > 1.e-9
        # Fronds deliberately shade double-sided leaflets as a broad sheet.
        if surface == "wood" or not palm:
            assert np.min((cross * n[faces].mean(1)).sum(1)) > 0
        if surface == "wood" and palm:
            trunk = variant.get("trunk_vertices", [len(p), len(p)])[int(level == "mid")]
            rings(p[:trunk], n[:trunk], uv[:trunk], level, bark, specs["scars"])
        if surface == "leaf" and not palm:
            assert np.min(uv) >= 0 and np.max(uv) < 1
            pixels = np.floor(atlas.shape[:2][::-1] * uv).astype(int)
            assert (atlas[pixels[:, 1], pixels[:, 0], 3] > 100).mean() > .97
            assert np.count_nonzero(p[:, 1] < .002) >= specs["stems"] * 3
        if surface == "leaf" and field == specs["source"]:
            prior = getattr(old, level)[surface].arrays()
            for component, packed_part in zip((0, 1, 2, 4), (p, n, uv, faces)):
                np.testing.assert_array_equal(prior[component].astype(packed_part.dtype), packed_part)
    assert list(count.values()) == variant["triangles"]
    assert abs(highest - variant["height"]) < .006
    assert 0 < count["mid"] < count["near"]
    if not palm:
        assert 1.0 < highest < 1.35 and count["mid"] < 850
    elif field != specs["source"]:
        assert count["mid"] < 2600


def main(street):
    folder = ROOT / "recipes/plants/street"
    book = json.loads((street / "planting.json").read_text())
    details = json.loads((folder / "borders.json").read_text())
    recipes = json.loads((folder / "plants.json").read_text())
    before = json.loads(json.dumps(book))
    with TemporaryDirectory() as scratch:
        stage = Path(scratch)
        borders.make(stage, book, recipes, details)
        assert before == book
        for field, specs in details["plants"].items():
            row = book["plants"][field]
            source = before["plants"][specs["source"]]
            for key in ("leaf", "leaf_n", "bark_scan"):
                if key not in row: continue
                assert row[key] == source[key]
                name = row[key][0] if key == "bark_scan" else row[key]
                assert (street / name).is_file()
            atlas = cv2.imread(str(street / row["leaf"]), -1)
            for k, variant in enumerate(row["variants"]):
                name = variant["mesh"]
                assert (stage / name).read_bytes() == (street / name).read_bytes(), name
                check(street / name, field, specs, k, variant, atlas, recipes, details)
                print(name, variant["triangles"])
    palm = recipes["plants"]["coconut"]
    for changed in (dict(width=.12), dict(pixels=0), dict(flare=[[0,.25],[.4,.1],[.2,.1],[1,.2]])):
        bad = {**details["barks"][palm["bark"]], **details["plants"]["coconut"]["scars"], **changed}
        try:
            borders.bole(grow.Plant(palm, 1), np.array([[0.,0,0], [0,1,0]]), [.2, .2], marks=bad)
        except ValueError:
            continue
        raise AssertionError("Invalid trunk accepted")
    try:
        borders.blade(None, None, 0., 0., 0., 0., 0., np.tile([0., 1., 2., 3.], (5, 1)), 0.)
    except ValueError:
        print("PLANTED BORDERS OK")
        return
    raise AssertionError("Invalid leaf accepted")


if __name__ == "__main__":
    main(Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "assets/plants/street")
