#!/usr/bin/env python3
"""The edge of a country road: an invented pass where they drive on the left, and what must hold of any.

    [GODOT=godot] python3 tests/roadside.py

A road winds along a hillside that falls to the east and was cut into the bank to the west, crosses a gully on a bridge, takes a side road from
the west and runs out straight over a plain.
"""
import json
import math
import os
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.streets.roadside import beside  # noqa: E402
from tools.streets.verge_tone import linear, tints  # noqa: E402


def shown(v): return np.where(v <= 0.0031308, v * 12.92, 1.055 * np.maximum(v, 0) ** (1 / 2.4) - 0.055)

failed = []


def check(ok, what):
    if not ok:
        failed.append(what)
        print("FAILED", what)


def middle(z):
    """Where the road's middle is: curves of 40 m radius up to z = 300, straight from there."""
    z = np.asarray(z, float)
    return np.where(z < 300.0, 40.0 * np.sin(z / 40.0), 40.0 * math.sin(7.5) + (z - 300.0) * math.cos(7.5))


def ground(x, z):
    """Level with the road for 5 m to either side, then down by 0.7 a metre to the east and up by 0.9 to the west. A gully from z = 200 to 240, a plain from z = 420."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    off = x - middle(z)
    hill = np.where(off > 5.0, -0.7 * (off - 5.0), np.where(off < -5.0, 0.9 * (-off - 5.0), 0.0))
    hill = np.where(z > 420.0, 0.0, hill)
    return 100.0 + np.where((z > 200.0) & (z < 240.0), -20.0, hill)


def pass_road(side):
    z = np.arange(0.0, 700.5, 2.0)
    x = middle(z)
    way = np.gradient(np.stack([x, z], axis=1), axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    left = np.stack([way[:, 1], -way[:, 0]], axis=1) * (1.0 if side == "left" else -1.0)
    lanes = []
    for k, sign in enumerate((1.0, -1.0)):
        line = np.column_stack([x + left[:, 0] * 1.5 * sign, np.full(len(z), 100.0), z + left[:, 1] * 1.5 * sign])
        lanes.append({"id": k, "kind": "primary", "width": 3.0, "points": (line if sign > 0 else line[::-1]).reshape(-1).round(3).tolist()})
    # A side road from the west that ends at the main road's edge.
    at = float(middle(350.0))
    lanes.append({"id": 2, "kind": "unclassified", "width": 5.0, "points": [at - 60.0, 100.0, 350.0, at - 3.0, 100.0, 350.0]})
    return {"version": 1, "side": side, "lanes": lanes}


def one(side):
    sheet = beside(pass_road(side), ground, {})
    check(sheet == beside(pass_road(side), ground, {}), f"{side}: the same twice")
    rails = [np.array(r["points"]).reshape(-1, 3) for r in sheet["rails"]]
    check(len(rails) >= 2, f"{side}: rails stand, {len(rails)}")
    for rail in rails:
        check((rail[:, 0] > middle(rail[:, 2])).all(), f"{side}: a rail only over the drop to the east")
        check(not ((rail[:, 2] > 203.0) & (rail[:, 2] < 237.0)).any(), f"{side}: none on the bridge")
        check((rail[:, 2] < 432.0).all(), f"{side}: none on the plain")
        step = np.linalg.norm(np.diff(rail[:, [0, 2]], axis=0), axis=1)
        check(abs(np.median(step) - 1.905) < 0.02, f"{side}: a post every 1.905 m, {np.median(step):.3f}")
        # The road is to the left of the way its points run.
        way = np.diff(rail[:, [0, 2]], axis=0)
        to_road = np.stack([middle(rail[:-1, 2]) - rail[:-1, 0], np.zeros(len(way))], axis=1)
        check((way[:, 1] * to_road[:, 0] - way[:, 0] * to_road[:, 1] > 0).all(), f"{side}: a rail faces the road")
    for edge in sheet["edges"]:
        p = np.array(edge["points"]).reshape(-1, 4)
        way = np.diff(p[:, [0, 2]], axis=0)
        beyond = np.stack([-way[:, 1], way[:, 0]], axis=1)
        from_road = np.stack([p[:-1, 0] - middle(p[:-1, 2]), np.zeros(len(way))], axis=1)
        check((np.einsum("ij,ij->i", beyond, from_road) > 0).all(), f"{side}: beyond an edge is away from the road")
        check(not ((p[:, 2] > 203.0) & (p[:, 2] < 237.0)).any(), f"{side}: no verge on the bridge")
        check((p[:, 3] >= 0.4).all() and (p[:, 3] <= 2.2).all(), f"{side}: a verge is 0.4 to 2.2 m broad")
    west = np.concatenate([np.array(e["points"]).reshape(-1, 4) for e in sheet["edges"]])
    west = west[west[:, 0] < middle(west[:, 2])]
    check(not (np.abs(west[:, 2] - 350.0) < 2.0).any() and (np.abs(west[:, 2] - 356.0) < 2.0).any(), f"{side}: the side road's mouth has no verge, and beside it there is one")
    posts = np.array(sheet["posts"]).reshape(-1, 4)
    for rail in rails:
        near = np.linalg.norm(posts[:, None, [0, 2]] - rail[None, 2:-2, [0, 2]], axis=2).min(axis=1)
        check((near > 1.0).all(), f"{side}: no delineator where a rail stands")
    # On the west side nothing interrupts them: close together in the curves of 40 m, 160 m apart on the straight.
    bank = posts[posts[:, 0] < middle(posts[:, 2])]
    bank = bank[np.argsort(bank[:, 2])]
    gaps = np.linalg.norm(np.diff(bank[:, [0, 2]], axis=0), axis=1)
    curved = gaps[(bank[:-1, 2] > 20.0) & (bank[1:, 2] < 190.0)]
    check(len(curved) > 10 and 6.0 <= np.median(curved) <= 14.0, f"{side}: in a curve of 40 m they stand 8 m apart: {np.median(curved) if len(curved) else 0:.1f}")
    straight = gaps[bank[:-1, 2] > 420.0]
    check(len(straight) >= 1 and (np.abs(straight - 160.0) < 3.0).all(), f"{side}: on the straight 160 m: {straight}")
    # They face who comes: on the side where traffic runs towards +z they look towards -z.
    coming = 1.0 if side == "left" else -1.0
    for row in posts:
        runs_south = (row[0] > middle(row[2])) == (side == "left")
        check((math.cos(row[3]) < 0) == runs_south, f"{side}: a delineator faces who comes")
        if failed: break
    stones = np.array(sheet["stones"])
    check(len(stones) > 20 and (stones[:, 0] < middle(stones[:, 1])).all() and (stones[:, 1] < 421.0).all(), f"{side}: stones at the foot of the cut bank only, {len(stones)}")
    check(((stones[:, 2] >= 0.15) & (stones[:, 2] <= 0.55)).all(), f"{side}: of the sizes asked for")
    return sheet


if __name__ == "__main__":
    left, right = one("left"), one("right")
    check(len(left["rails"]) == len(right["rails"]), "as many rails whichever side they drive on")
    # Rules are the region's: another country's rail is lower over a smaller drop, and it sets no delineators.
    other = beside(pass_road("left"), ground, {"rail": {"drop": 2.0, "within": 9.0, "post": 4.0}, "posts": None, "debris": None})
    check(other["posts"] == [] and other["stones"] == [] and abs(np.median(np.linalg.norm(np.diff(np.array(other["rails"][0]["points"]).reshape(-1, 3)[:, [0, 2]], axis=0), axis=1)) - 4.0) < 0.05,
          "another region's rules: posts 4 m apart, no delineators, no stones")
    # The verge's colour place by place, out of an invented photograph: red earth beside the road up to z = 350 and pale gravel from there, leaves over it from
    # z = 100 to 220, all of it photographed twice as bright as the ground's picture has it.
    zs, xs = np.meshgrid(np.arange(-10, 710) + 0.5, np.arange(-150, 150) + 0.5, indexing="ij")
    off = np.abs(xs - middle(zs))
    photo = np.zeros(zs.shape + (4,), "u1")
    photo[...] = (150, 160, 110, 120)
    photo[(off < 8.0) & (zs < 350.0)] = (200, 110, 70, 100)
    photo[(off < 8.0) & (zs >= 350.0)] = (215, 210, 195, 110)
    photo[off < 3.0] = (120, 120, 120, 60)
    photo[(zs > 100.0) & (zs < 220.0)] = (60, 110, 50, 250)
    made = (shown(linear(photo[..., :3] / 255) * 0.5) * 255).round().astype("u1")
    plan = {"area": {"at": [-150, -10]}, "step": 1, "beyond": [0.5, 2.0], "each": 100, "least": 20, "looks": [150, 130, 100], "bounds": [0.2, 3.0]}
    found, gain, lost = tints(left, photo, plan, made)
    rows = np.array(found).reshape(-1, 5)
    check(abs(gain - 0.5) < 0.03, f"the ground is half as bright as its photograph: {gain:.2f}")
    south, north = rows[rows[:, 1] < 300.0], rows[rows[:, 1] > 400.0]
    want = lambda c: linear(np.array(c) / 255) * 0.5 / linear(np.array([150, 130, 100]) / 255)
    check(len(south) >= 2 and len(north) >= 4 and lost >= 1 and np.abs(south[:, 2:] - want((200, 110, 70))).max() < 0.03 and np.abs(north[:, 2:] - want((215, 210, 195))).max() < 0.03,
          f"red earth in the south and pale gravel in the north: {south[:, 2:].mean(0).round(2) if len(south) else south}, {north[:, 2:].mean(0).round(2) if len(north) else north}")
    leafy = np.array(tints(left, photo, {**plan, "green": [2.0, 2.0]}, made)[0]).reshape(-1, 5)
    check(leafy[:, 2].min() < south[:, 2].min() * 0.5, "leaves over the road give no tone, unless they are let in")
    capped, _, _ = tints(left, photo, {**plan, "bounds": [0.5, 1.0]}, made)
    capped = np.array(capped).reshape(-1, 5)
    bright = (capped[:, 2:] * linear(np.array([150, 130, 100]) / 255)) @ np.array([0.2126, 0.7152, 0.0722])
    last = int(np.where(rows[:, 1] > 400.0)[0][-1])
    check(bright.max() < linear(np.array([150, 130, 100]) / 255) @ np.array([0.2126, 0.7152, 0.0722]) * 1.01 and abs(capped[last, 2] / capped[last, 4] - rows[last, 2] / rows[last, 4]) < 0.02,
          "no verge brighter than its bounds, in its own hue")
    left = {**left, "tints": {"looks": plan["looks"], "at": found}}
    if os.environ.get("GODOT") and not failed:
        root = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "roadside.json").write_text(json.dumps(left))
            ran = subprocess.run([os.environ["GODOT"], "--headless", "--path", str(root), "--script", "tests/anka_roadside.gd", "--", str(Path(tmp) / "roadside.json")], capture_output=True, text=True, timeout=300)
            check(ran.returncode == 0 and "ANKA ROADSIDE OK" in ran.stdout, "the game lays it: " + (ran.stdout + ran.stderr)[-900:])
    if failed: sys.exit(1)
    print("ROADSIDE OK", json.dumps({k: [len(s["edges"]), len(s["rails"]), len(s["posts"]) // 4, len(s["stones"])] for k, s in (("left", left), ("right", right))}))
