"""tools/streets/kerbs.py on two invented roads: a bend whose red kerbs are fresh, worn, in the shade or not there at all, beside a red roof and a red car;
and a straight lane below the equator with one blue run, photographed at 5 cm a pixel."""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from invented_road import grain, photographed  # noqa: E402
from tools.streets.kerbs import ends, measured  # noqa: E402

# Along the road, on which side, how much paint is left.
# Beside each other: red and yellow without a gap, two reds with one of 0.95 m, and yellow that somebody took for red.
BESIDE = [(210, 215, 1, "red"), (215, 220, 1, "yellow"), (225, 228, 1, "red"), (228.95, 232, 1, "red"), (240, 246, 1, "yellow")]
RED = [(20, 32, -1, 1.0), (60, 71, -1, 0.5), (100, 109, 1, 1.0), (150, 160, 1, 1.0), (200, 206, -1, 1.0)]



def highway(s, off):
    """`warm` is red against blue. The kerb wanders by up to 0.6 m, and what lies beyond the pavement on the left is a red roof."""
    tone = np.exp(grain(s.shape)) * np.where(np.abs(off) > 12.4, 1.5, 1.0)
    warm, green = np.zeros_like(tone), np.zeros_like(tone)
    kerb = np.abs(np.abs(off) - 12.6 - 0.6 * np.sin(s / 40)) < 0.09
    for a, b, side, share in RED: warm[kerb & (s > a) & (s < b) & (off * side > 0)] = 1.6 * share
    green[warm > 0] = -0.375 * warm[warm > 0]
    for a, b, side, dye in BESIDE:
        on = kerb & (s > a) & (s < b) & (off * side > 0)
        warm[on], green[on] = 1.6, -0.6 if dye == "red" else 0.6
    warm[(off > 15) & (s > 90) & (s < 170)] = 1.6
    warm[(np.abs(s - 230) < 2.3) & (np.abs(off + 11) < 0.95)] = 1.6
    shade = (np.abs(s - 155) < 9) & (off > 8)
    tone[shade] *= 0.25
    return 0.3 * tone, warm, green


def lane(s, off):
    tone, warm = np.exp(grain(s.shape)), np.zeros(s.shape)
    warm[(np.abs(off - 2.55) < 0.08) & (np.abs(s - 40) < 4)] = -1.2
    return 0.25 * tone, warm


def run(plan, folder, *more):
    (folder / "plan.json").write_text(json.dumps(plan))
    done = subprocess.run([sys.executable, "-m", "tools.streets.kerbs", str(folder / "plan.json"), str(folder / "out"), *more], cwd=ROOT, capture_output=True, text=True)
    assert done.returncode == 0, done.stdout + done.stderr
    return done.stdout + done.stderr, json.loads((folder / "out/kerbs.json").read_text())["sides"]


# A mark that reaches over a gap into the next run, on either side, and one with a leaf in its middle.
line = np.zeros(400)
for a, b in ((10, 15), (15.7, 21), (30, 33), (33.6, 36)): line[round(a * 10):round(b * 10)] = 1.0
for mark, real in (((10.2, 15.9), (10, 15)), ((14.8, 20.5), (15.7, 21)), ((30.2, 35.8), (30, 36))):
    got = ends(line, *mark, 0.1)
    assert abs(got[0] - real[0]) < 0.25 and abs(got[1] - real[1]) < 0.25, f"{mark} is read as {got} and not {real}"
# One within another, both given by hand: named, and nothing runs backwards.
sides, lost = measured(np.full((400, 400, 3), 90.0), {"kerb": 12.6, "sides": {"left": {"paint": {"red": [[10, 16.5, 1]], "yellow": [[15, 15.4, 1], [16.3, 18, 1]]}}}}, 0.1, 18)
assert [(run["from"], run["to"]) for run in sides["left"]["paint"]] == [(10, 16.4), (16.4, 18)] and len(lost) == 1 and "within" in lost[0], (sides, lost)

with tempfile.TemporaryDirectory() as spare:
    work = Path(spare)
    bend = [[300 * float(np.sin(t)), -300 * (1 - float(np.cos(t)))] for t in np.linspace(0, 0.9, 60)]
    frame = {"at": [-118.6, 34.0], "is": [0, 0], "metres": [92300, 110900]}
    photographed(work / "bend.tif", bend, frame, 0.08, highway, 19)
    # Marked by eye, up to a metre wrong. On the left at 40 somebody thought to see red, and one run is under trees.
    plan = {"photo": {"photo": str(work / "bend.tif"), "frame": frame}, "line": bend, "span": [5, 265], "wide": 18, "step": 0.08, "first": 1000, "kerb": [12.6, 12.6], "sides": {
        "right": {"at": 12.5, "paint": {"red": [[21, 31.2], [59.2, 71.6], [200.7, 205.5], [240, 250, 0.3]]}, "drops": [[80, 86], [120, 121.5, "domes"]]},
        "left": {"at": 12.7, "runs": [[10, 260]], "paint": {"red": [[40, 48], [99.5, 109.6], [150.6, 159.2], [210.8, 214.5], [225.2, 227.6], [229.2, 231.8], [240.5, 245.5]], "yellow": [[215.6, 219.2]]}, "drops": []}}}
    said, sides = run(plan, work, "--look")
    assert (work / "out/kerbs-0.jpg").exists() and (work / "out/kerbs-1.jpg").exists(), "no sheets"
    assert said.count("Look again") == 2 and "left red 40 to 48" in said and "left red 240.5 to 245.5" in said, said
    assert sides["right"]["drops"] == [[1080, 1086], [1120, 1121.5, "domes"]] and sides["left"]["runs"] == [[1010, 1260]] and sides["left"]["at"] == 12.7, sides
    close = [run for run in sides["left"]["paint"] if run["from"] > 1205]
    assert len(close) == 4, close
    for mine, (a, b, _, dye) in zip(close, BESIDE): assert mine["colour"] == dye and abs(mine["from"] - 1000 - a) < 0.35 and abs(mine["to"] - 1000 - b) < 0.35, f"{mine} is {dye} from {a} to {b}"
    for side, name in ((-1, "right"), (1, "left")):
        got = [run for run in sides[name]["paint"] if run["from"] < (1205 if side > 0 else 1235)]
        real = [run for run in RED if run[2] == side]
        assert len(got) == len(real), (name, got)
        for mine, (a, b, _, share) in zip(got, real):
            assert abs(mine["from"] - 1000 - a) < 0.3 and abs(mine["to"] - 1000 - b) < 0.3, f"{mine} is from {a} to {b}"
            assert abs(mine["left"] - share) < 0.22 and mine["colour"] == "red", f"{mine} has {share} left"
    assert sides["right"]["paint"][-1] == {"from": 1240, "to": 1250, "colour": "red", "left": 0.3}, sides["right"]["paint"][-1]

    south = {"at": [146.8, -41.4], "is": [500, 500], "metres": [83500, 111000]}
    straight = [[400, 520], [480, 485]]
    photographed(work / "lane.tif", straight, south, 0.05, lane, 6)
    said, sides = run({"photo": {"photo": str(work / "lane.tif"), "frame": south}, "line": straight, "wide": 5, "step": 0.05, "kerb": 2.5, "sides": {"left": {"paint": {"blue": [[37, 43]]}}}}, work)
    assert list(sides) == ["left"] and len(sides["left"]["paint"]) == 1, sides
    one = sides["left"]["paint"][0]
    assert abs(one["from"] - 36) < 0.3 and abs(one["to"] - 44) < 0.3 and one["left"] == 1, one
print("kerbs ok")
