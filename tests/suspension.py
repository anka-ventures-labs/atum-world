#!/usr/bin/env python3
"""A hung bridge from a sheet: two invented ones of unlike proportions, and what must hold of any.

    [GODOT=godot] python3 tests/suspension.py
"""
from copy import deepcopy
import json
import os
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.streets.suspension import Hung, build  # noqa: E402

# A footbridge over a gorge: short, narrow, shallow, one strut a tower, no hangers in its side spans, no arch.
GORGE = {
    "finishes": {"steel": "#2f5d50"},
    "deck": {"line": [[-70, 31.0], [0, 32.0], [105, 33.4], [210, 32.0], [280, 31.0]], "ends": [-70, 280], "edge": 2.4, "road": 1.6, "kerb": 0.1, "slab": 0.25, "rail": 1.1,
             "truss": {"half": 2.2, "deep": 1.8, "low": 1.5, "panel": 3.5, "chord": 0.25, "web": 0.12}},
    "cable": {"apart": 5.0, "radius": 0.06, "saddles": [[-70, 30.0], [0, 58.0], [210, 58.0], [280, 30.0]], "sags": [0.8, 21.0, 0.8]},
    "hangers": {"step": 7.0, "radius": 0.012, "bare": [0, 2]},
    "towers": [{"s": 0, "foot": 2.0, "top": 58.0, "stages": [[2.0, 2.2, 1.4], [40.0, 1.6, 1.0]], "struts": [[52.0, 55.0]], "braces": [[4.0, 28.0]]},
               {"s": 210, "foot": 6.0, "top": 58.0, "stages": [[6.0, 2.2, 1.4], [40.0, 1.6, 1.0]], "struts": [[52.0, 55.0]], "braces": [[8.0, 28.0]]}],
    "anchorages": [{"s": [-78, -68], "foot": 24.0, "top": 31.0, "half": 4.0}, {"s": [278, 288], "foot": 24.0, "top": 31.0, "half": 4.0}],
    "near": [-80, 40],
}
# A broad road bridge over a strait, of the proportions of the great ones of the nineteen thirties and with all their parts.
STRAIT = {
    "deck": {"line": [[-900, 52.0], [-300, 60.0], [0, 68.0], [450, 74.0], [900, 68.0], [1200, 60.0]], "ends": [-560, 1200], "edge": 13.0, "road": 9.0, "kerb": 0.25, "slab": 0.5, "rail": 1.2,
             "truss": {"half": 12.5, "deep": 7.0, "low": 6.4, "panel": 7.5, "chord": 0.9, "web": 0.5}},
    "cable": {"apart": 25.0, "radius": 0.4, "saddles": [[-300, 62.0], [0, 196.0], [900, 196.0], [1200, 62.0]], "sags": [8.0, 100.0, 8.0], "tails": [[-520, 40.0], [1420, 44.0]]},
    "hangers": {"step": 15.0, "radius": 0.04, "pair": 0.5},
    "towers": [{"s": s, "foot": 10.0, "top": 198.0, "stages": [[10.0, 12.0, 7.0], [110.0, 10.0, 6.0], [150.0, 8.0, 4.5]], "flare": [8.0, 15.0, 9.0], "notch": 0.6,
                "struts": [[100.0, 110.0], [141.0, 150.0], [186.0, 194.0]], "under": [[60.0, 67.0]], "braces": [[12.0, 36.0], [36.0, 60.0]],
                "pier": {"top": 10.0, "foot": -6.0, "along": 18.0, "across": 36.0, "fender": {"along": 40.0, "across": 80.0, "top": 5.0, "wall": 3.0}},
                **({"cells": {"wide": 1.0, "high": 10.0}} if s == 0 else {})} for s in (0, 900)],
    "pylons": [{"s": [-306, -296], "foot": 0.0, "top": 71.0, "half": 16.0, "gate": 10.0, "steps": [[3.0, 0.8], [1.5, 1.6]]},
               {"s": [-406, -396], "foot": 0.0, "top": 68.0, "half": 16.0, "gate": 10.0}],
    "arches": [{"s": [-396, -306], "spring": 10.0, "crown": 49.0, "deep": [3.0, 5.0], "panels": 12}],
    "bents": [{"s": -440, "foot": 6.0}, {"s": -480, "foot": 14.0}, {"s": -520, "foot": 30.0}],
    "anchorages": [{"s": [-560, -500], "foot": 30.0, "top": 50.0, "half": 24.0, "steps": [[6.0, 3.0], [2.0, 6.0]], "lifts": 3.0, "ribs": 6.0}],
    "lamps": {"step": 45.0, "high": 9.0},
    "near": [-560, -150],
}


def glb(path):
    data = Path(path).read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    doc, blob = json.loads(data[20:20 + size]), data[28 + size:]
    out = {}
    for node in doc["nodes"]:
        rows = {}
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            def read(i):
                a = doc["accessors"][i]; v = doc["bufferViews"][a["bufferView"]]
                kind = {5126: "f4", 5125: "u4", 5121: "u1"}[a["componentType"]]; n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
                return np.frombuffer(blob, kind, a["count"] * n, v["byteOffset"]).reshape(a["count"], n)
            rows[doc["materials"][prim["material"]]["name"]] = {k: read(i) for k, i in {**prim["attributes"], "faces": prim["indices"]}.items()}
        out[node["name"]] = rows
    return out


def check(ok, what):
    if not ok:
        print("FAILED:", what); sys.exit(1)


def one(name, sheet, out):
    book = build(sheet, out)
    made = Hung(sheet).make()
    m, towers = book["measures"], sorted(t["s"] for t in sheet["towers"])
    check(m["main_span"] == towers[-1] - towers[0], f"{name}: the main span is the sheet's")
    check(m["cables_apart"] == sheet["cable"]["apart"] and m["tower_top"] == max(t["top"] for t in sheet["towers"]), f"{name}: breadth and height are the sheet's")
    # The cable lies in every saddle, hangs by its sag in the middle of every span and nowhere below the road's truss.
    for (s, y) in sheet["cable"]["saddles"]: check(abs(float(made.cable(s)) - y) < 1e-6, f"{name}: the cable lies in its saddle at {s}")
    for (a, b), sag in zip(zip(sheet["cable"]["saddles"], sheet["cable"]["saddles"][1:]), sheet["cable"]["sags"]):
        mid = (a[0] + b[0]) / 2
        check(abs((a[1] + b[1]) / 2 - float(made.cable(mid)) - sag) < 1e-6, f"{name}: the span from {a[0]} sags {sag}")
    files = glb(Path(out) / "bridge.glb.bin")
    check(set(files) == {"near", "far", "bars", "strands", "bars_far"} and list(files["strands"]) == ["strand"], f"{name}: near, far, bars and strands")
    for node in ("near", "far", "bars"): check(list(files[node]) == ["plain"], f"{name}: the solids of {node} are one painted surface")
    # The bars where somebody stands are there twice: boxes for near, as many strands for far, in the same places.
    twin, boxes = files["bars_far"]["strand"]["POSITION"], files["bars"]["plain"]["POSITION"]
    check(len(twin) // 4 > 10 and len(boxes) == 16 * (len(twin) // 4), f"{name}: a strand for every boxed bar")
    check(np.abs(twin.min(0) - boxes.min(0)).max() < 1.5 and np.abs(twin.max(0) - boxes.max(0)).max() < 1.5 and book["reach"] > np.linalg.norm(twin.max(0) - twin.min(0)) / 2, f"{name}: in the same places")
    st = files["strands"]["strand"]
    p, axis, uv, uv2 = st["POSITION"], st["NORMAL"], st["TEXCOORD_0"], st["TEXCOORD_1"]
    check(len(p) == 4 * book["strands"] and np.isfinite(p).all(), f"{name}: four points a strand")
    check(np.allclose(np.linalg.norm(axis, axis=1), 1, atol=1e-4), f"{name}: every strand knows which way it runs")
    check(set(np.unique(uv[:, 0])) == {-1.0, 1.0} and (uv2[:, 0] > 0).all(), f"{name}: a side and a thickness for each point")
    # Hangers: upright strands of the hangers' thickness. Each starts on the cable and ends on the truss, at the step, never at a tower.
    r = sheet["hangers"]["radius"]
    a, b = p[0::4], p[2::4]
    hang = np.isclose(uv2[0::4, 0], r, atol=1e-6) & (np.abs(axis[0::4, 1]) > 0.999)
    check(hang.sum() == book["measures"]["hangers"] * 2 * (2 if sheet["hangers"].get("pair") else 1), f"{name}: {hang.sum()} ropes for {book['measures']['hangers']} hangers")
    half = sheet["hangers"].get("pair", 0) / 2
    for top, low in zip(a[hang], b[hang]):
        s = -top[2]
        near = min((s - half, s + half), key=lambda v: abs((v - towers[0]) / sheet["hangers"]["step"] - round((v - towers[0]) / sheet["hangers"]["step"])))
        check(abs(top[1] - float(made.cable(near))) < 2e-3, f"{name}: a hanger at {s:.1f} starts on the cable")
        check(abs(abs(top[0]) - sheet["cable"]["apart"] / 2) < 1e-4, f"{name}: under a cable")
        check(min(abs(near - t) for t in towers) > sheet["hangers"]["step"] / 2, f"{name}: no hanger in a tower")
        check(float(made.road(near)) - 0.01 < low[1] < float(made.road(near)) + 1.5, f"{name}: a hanger at {s:.1f} ends on the truss")
    bare = sheet["hangers"].get("bare", [])
    for k in bare:
        s0, s1 = sheet["cable"]["saddles"][k][0], sheet["cable"]["saddles"][k + 1][0]
        check(not ((-a[hang][:, 2] > s0 + 1) & (-a[hang][:, 2] < s1 - 1)).any(), f"{name}: no hangers in span {k}")
    # Where somebody stands the truss is of boxes: no strand of a bar's thickness there. Far off no box of the truss.
    n0, n1 = sheet["near"]
    web = sheet["deck"]["truss"]["web"]
    bars = np.isclose(uv2[0::4, 0], web / 2 * 0.9, atol=1e-6)
    mid = -(a[:, 2] + b[:, 2]) / 2
    check(bars.sum() > 10 and not (bars & (mid > n0 + 1) & (mid < n1 - 1)).any(), f"{name}: strands for the far truss only")
    # Seams of riveted cells only on the legs of a tower that asks for them, and a little before its plates.
    seams = np.isclose(uv2[0::4, 0], 0.035, atol=1e-6)
    asks = [t for t in sheet["towers"] if t.get("cells")]
    check(seams.sum() == 0 if not asks else seams.sum() > 100, f"{name}: seams where a tower asks for them")
    for t in asks:
        widest = max(st[1] for st in t["stages"]) / 2 + 0.05
        check((np.abs(mid[seams] - t["s"]) < widest).all() and (np.abs(a[seams][:, 0]).max() < sheet["cable"]["apart"] / 2 + max(st[2] for st in t["stages"]) / 2 + 0.05), f"{name}: seams on the legs alone")
    solid = np.concatenate([files[k]["plain"]["POSITION"] for k in ("near", "far")])
    check(abs(solid[:, 1].max() - (m["tower_top"] + 1.2)) < 1e-3, f"{name}: nothing solid above the towers' saddles")
    check(abs(np.abs(solid[:, 0]).max() - max(sheet["deck"]["edge"], *(v["half"] for v in sheet.get("pylons", []) + sheet.get("anchorages", [])), *(t.get("pier", {}).get("fender", {}).get("across", 0) / 2 for t in sheet["towers"]))) < 0.05, f"{name}: as broad as its broadest part")
    # An anchorage that steps in is narrower at its top than at its foot by twice its last step, and its strips reach as far out as told.
    for an in sheet.get("anchorages", []):
        if not an.get("steps"): continue
        s0, s1 = an["s"]
        own = solid[(-solid[:, 2] > s0 - 0.01) & (-solid[:, 2] < s1 + 0.01) & (np.abs(solid[:, 0]) > sheet["deck"]["edge"] + 0.5)]
        inn = max(i for _, i in an["steps"])
        proud = 0.4 if an.get("ribs") else 0.0
        check(abs(np.abs(own[:, 0]).max() - an["half"]) < 1e-3, f"{name}: an anchorage as wide as told")
        check(abs(np.abs(solid[np.isclose(solid[:, 1], an["top"]) & (-solid[:, 2] > s0) & (-solid[:, 2] < s1), 0]).max() - (an["half"] - proud - inn)) < 1e-3, f"{name}: an anchorage steps in to its top")
    for node in ("near", "far", "bars"):
        q, nrm, f = (files[node]["plain"][k] for k in ("POSITION", "NORMAL", "faces"))
        tri = q[f.reshape(-1, 3)]
        face = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        check((np.einsum("ij,ij->i", face, nrm[f.reshape(-1, 3)[:, 0]]) > -1e-6).all(), f"{name}: every face of {node} looks where its normal does")
    return book


def curved(source, end, plan, dest):
    """One end turns beyond the cable. Check the file, including the tiny lamp and strand geometry."""
    sheet = deepcopy(source)
    deck = sheet["deck"]
    deck["ends"][end] = plan[end][0]
    deck["approach_offsets"] = plan
    sheet["lamps"] = {"step": 9.5, "high": 4}
    if end == 0:
        sheet["near"][0] = deck["ends"][0]
    book = build(sheet, dest)
    files = glb(dest / book["file"])
    s, t = plan[end]
    solid = np.concatenate([files[k]["plain"]["POSITION"] for k in ("near", "far")])
    # There must be an edge-to-edge pair centred on the measured end, even
    # when its section no longer runs parallel to the original x axis.
    centre = np.array([t, -s])
    delta = solid[:, [0, 2]] - centre
    outer = delta[np.isclose(np.linalg.norm(delta, axis=1), deck["edge"], atol=.001)]
    check(len(outer) >= 2 and np.min(np.linalg.norm(outer + outer[0], axis=1)) < .001, "deck reaches the offset at full width")
    check(abs(outer[0, 1]) > .1, "end section turns with the survey")
    for name in ("strands", "bars_far"):
        rows = files[name]["strand"]
        pos = rows["POSITION"]
        chords = pos[2::4] - pos[::4]
        unit = chords / np.linalg.norm(chords, axis=1, keepdims=True)
        check(np.max(abs(rows["NORMAL"] - unit.repeat(4, axis=0))) < .002, "strand directions follow the bent endpoints")
    lamps = files["strands"]["strand"]
    lit = lamps["TEXCOORD_1"][::4, 1] > .5
    dots = ((lamps["POSITION"][::4] + lamps["POSITION"][2::4]) * .5)[lit]
    for at in book["lamps"]:
        check(np.linalg.norm(dots - at, axis=1).min() < .01, "reported lamp is on its strand")
    check(max(abs(v[0]) for v in book["lamps"]) > abs(t) - deck["edge"], "the lamps follow the approach")
    all_points = np.concatenate([row["POSITION"] for node in files.values() for row in node.values()])
    check(np.allclose(book["box"], [all_points.min(0), all_points.max(0)], atol=.006), "bounds match every transformed mesh")
    for k in ("near", "far", "bars"):
        q, normals, faces = (files[k]["plain"][part] for part in ("POSITION", "NORMAL", "faces"))
        tri = q[faces.reshape(-1, 3)]
        cross = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        check(np.allclose(np.linalg.norm(normals, axis=1), 1, atol=1e-4), "finite unit surface normals")
        check(np.all(np.einsum("ij,ij->i", cross, normals[faces.reshape(-1, 3)[:, 0]]) >= -1e-5), "surface still faces out")
    check(book["beacons"] == Hung(source).make().beacons, "aircraft beacons remain on the original towers")
    return sheet


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        gorge = one("gorge", GORGE, Path(tmp) / "gorge")
        strait = one("strait", STRAIT, Path(tmp) / "strait")
        check(gorge["measures"]["hangers"] == 29 and gorge["lamps"] == [] and len(strait["lamps"]) > 30, "29 hangers over the gorge, lamps over the strait only")
        check(strait["measures"]["hangers"] == 59 + 2 * 19, "59 hangers in the strait's main span and 19 in each side span")
        check(strait["triangles"] < 60000 and strait["bytes"] < 2_500_000, f"light: {strait['triangles']} triangles, {strait['bytes']} bytes")
        ramp = curved(GORGE, -1, [[-70, 0], [285, 0], [310, 3], [344, 19]], Path(tmp) / "ramp")
        curved(STRAIT, 0, [[-810, -64], [-710, -18], [-600, 0], [1200, 0]], Path(tmp) / "turn")
        for invalid in ([[0, 1], [344, 3]], [[-70, 0], [100, 3], [344, 8]],
                        [[-70, 0], [300, 0], [300, 8]], [[-70, 0], [280, 0], [344, np.nan]]):
            ramp["deck"]["approach_offsets"] = invalid
            try:
                build(ramp, Path(tmp) / "invalid")
            except ValueError:
                continue
            check(False, "reject ambiguous, non-finite or suspended bends")
        # The same bridge as a game reads it, where there is a Godot to read it with.
        if os.environ.get("GODOT"):
            root = Path(__file__).resolve().parents[1]
            for case in ("strait", "turn"):
                ran = subprocess.run([os.environ["GODOT"], "--headless", "--path", str(root), "--script", "tests/anka_suspension.gd", "--", str(Path(tmp) / case)], capture_output=True, text=True, timeout=300)
                check(ran.returncode == 0 and "ANKA SUSPENSION OK" in ran.stdout and "ERROR:" not in ran.stderr,
                      f"the game reads {case}: " + (ran.stdout + ran.stderr)[-600:])
        print("SUSPENSION OK", json.dumps({k: [b["triangles"], b["strands"], b["bytes"]] for k, b in (("gorge", gorge), ("strait", strait))}))
