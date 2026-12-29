"""Checks and two small fixtures shared with anka_profile.gd. No network, artwork or real place."""
import hashlib
import json
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.landscape import profile  # noqa: E402


def invented(folder, dry):
    """A high southbound road at a fixed meridian and a wet one east across the date line."""
    folder.mkdir(parents=True, exist_ok=True)
    offsets = [-20, -4, 0, 4, 12] if dry else [-10, 0, 12]
    track = []
    # Independent known metre lengths at the equator: meridional and east-west radii of WGS84.
    for i in range(5):
        if dry:
            degrees = [22.25, -i * 0.005]
            measured = 552.871379 * i
            values, cover = [2311, 2305, 2301, 2299, 2298], "RTGGX"
        else:
            lon = 179.99 + i * 0.005
            degrees = [lon - 360 if lon >= 180 else lon, 0]
            measured = 556.597454 * i
            values, cover = [-2.3, 4, 10.125], "OST"
        track.append([measured, *degrees, values[1] + .25 * i, 180 if dry else 90, 8 + i,
                      values, [0x112233 + k for k in range(len(values))], cover, 4 if dry else 2,
                      12.2 if dry else 7, 0 if dry else 1.2, None if dry else -8.25])
    # Alphabetical order would make this road run backwards.
    index = {"version": 1, "distance_m": track[-1][0], "offsets_m": offsets, "segments": [],
             "landmarks": {"sample": {"distance_m": track[1][0]}}, "sources": ["Invented measurements"]}
    for k, name in enumerate(["west", "east"]):
        rows = track[2 * k:2 * k + 3]
        lots = [] if dry else [[rows[1][1], -.0001, 14, 7, 32.5, 5]]
        part = {"version": 1, "id": name, "offsets_m": offsets, "rows": rows, "buildings": lots}
        path = name + ".json"
        (folder / path).write_text(json.dumps(part))
        index["segments"].append({"id": name, "file": path, "rows": len(rows), "from_m": rows[0][0], "to_m": rows[-1][0]})
    (folder / "index.json").write_text(json.dumps(index))
    return track


def reject(action):
    try: action()
    except ValueError: return
    raise AssertionError("invalid survey accepted")


def verify(home, dry):
    source, destination = home / "source", home / "packed"
    rows = invented(source, dry)
    summary = profile.pack(source, destination)
    assert summary == json.loads((destination / "index.json").read_text())
    assert summary["sources"] == ["Invented measurements"]
    assert summary["landmarks"]["sample"]["distance_m"] == rows[1][0]
    assert [e["id"] for e in summary["segments"]] == ["west", "east"]
    assert profile.pack(source, destination) == summary
    seam = None
    for k, entry in enumerate(summary["segments"]):
        data = (destination / entry["file"]).read_bytes()
        assert hashlib.sha256(data).hexdigest() == entry["sha256"]
        obj = profile.unpack(data)
        assert obj["id"] == entry["id"] and obj["points"].shape == (3, 3)
        assert obj["base_x"] == entry["base_x"] and obj["base_z"] == entry["base_z"]
        xz = obj["points"][:, [0, 2]].astype(float) + [obj["base_x"], obj["base_z"]]
        if seam is not None: assert np.array_equal(xz[0], seam)
        seam = xz[-1]
        for i, row in enumerate(rows[k * 2:k * 2 + 3]):
            assert abs(obj["s"][i] - row[0]) < 1e-8
            assert obj["lon"][i] == row[1] and obj["lat"][i] == row[2]
            assert abs(obj["points"][i, 1] - row[3]) < 1e-4
            assert np.max(np.abs(xz[i] - ([0, row[0]] if dry else [row[0], 0]))) < .001
            assert np.max(abs(obj["heights"][i] - row[6])) < 1e-5
            assert obj["colors"][i].tolist() == row[7] and bytes(obj["cover"][i]).decode() == row[8]
            assert obj["lanes"][i] == row[9] and obj["flags"][i] == row[5]
            assert abs(obj["width"][i] - row[10]) < 1e-5 and abs(obj["shoulder"][i] - row[11]) < 1e-5
            assert np.isnan(obj["shore"][i]) if dry else obj["shore"][i] == -8.25
        if dry:
            assert not obj["buildings"].size
        else:
            assert abs(obj["buildings"][0, 0] - obj["points"][1, 0]) < .002
            assert abs(obj["buildings"][0, 1] + obj["base_z"] - 11.0574) < .001
            assert obj["buildings"][0, 2:].tolist() == [14, 7, 32.5, 5]
        for corrupt in [b"", data[:-1], data[:10] + bytes([data[10] ^ 1]) + data[11:], data + b"x"]:
            reject(lambda: profile.unpack(corrupt))
    # A nearest-vertex lookup would miss this by half a span. Right is west on one road, south on the other.
    p = profile.locate(destination, 22.2499, -.0125) if dry else profile.locate(destination, -179.9975, -.0001)
    assert p["id"] == "east" and p["row"] == 0 and abs(p["t"] - .5) < 1e-7
    assert abs(p["distance_m"] - .5 * (rows[2][0] + rows[3][0])) < 1e-5
    assert abs(p["offset_m"] - (11.13195 if dry else 11.05743)) < .001
    assert abs(p["global_x"] - p["x"] - summary["segments"][1]["base_x"]) < 1e-7
    assert abs(p["global_z"] - p["z"] - summary["segments"][1]["base_z"]) < 1e-7
    assert abs(p["road_x"] - p["x"] - (p["offset_m"] if dry else 0)) < .001
    assert abs(p["road_z"] - p["z"] + (0 if dry else p["offset_m"])) < .001
    assert profile.locate(destination, *rows[-1][1:3])["distance_m"] == rows[-1][0]
    # A local side trip can return behind its entry and on the other side.
    other = profile.locate(destination, 22.2501, -.0025) if dry else profile.locate(destination, 179.9925, .0001)
    assert other["id"] == "west" and other["offset_m"] < -11
    assert profile.locate(destination, *rows[2][1:3])["id"] == "west"
    # A bad next section must leave the last usable output alone.
    path = source / "east.json"
    original = path.read_text()
    for index, column, value in [(0, 7, [0] * len(rows[0][7])), (1, 0, 0), (1, 1, 181), (1, 6, []),
                                 (1, 5, 256), (1, 8, "é"), (1, 3, float("nan")), (2, 9, 0)]:
        bad = json.loads(original)
        bad["rows"][index][column] = value
        path.write_text(json.dumps(bad))
        reject(lambda: profile.pack(source, destination))
        assert json.loads((destination / "index.json").read_text()) == summary
    path.write_text(original)
    if not dry:
        # These distinct source offsets collapse onto the same binary32 value used by the mesh.
        for file in source.glob("*.json"):
            survey = json.loads(file.read_text())
            survey["offsets_m"] = [0., 1000., 1000.00001]
            for row in survey.get("rows", []): row[12] = None
            file.write_text(json.dumps(survey))
        reject(lambda: profile.pack(source, destination))


def test(work):
    verify(work / "dry", True)
    verify(work / "wet", False)
    print("PROFILE OK: two surveys, two seams, both sides and corrupt inputs")


if __name__ == "__main__":
    if len(sys.argv) == 2: test(Path(sys.argv[1]))
    else:
        with TemporaryDirectory() as work: test(Path(work))
