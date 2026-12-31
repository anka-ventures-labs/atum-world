# Walls and hedges along two unlike streets, invented and scanned as a laser would: python3 tests/bounds.py WORK
#
#   coast    a road that bends, its yards to the right: a wall that steps up, goes on after a clipped hedge that has grown over it and stops at a drive; a hedge seven metres high; a row of round trees; a garage
#            that no map has; a car behind the wall; a shrub. A photograph says what is green
#   village  a lane on the other half of the earth, its yards on both sides, no photograph: loose bushes that send pulses back twice, and a fence askew
import json
import sys
from pathlib import Path

import numpy as np
import shapely
from PIL import Image
from shapely.geometry import LineString, Polygon

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.houses import massing
from tools.houses.bounds import Along, bounds
from tools.landscape import growth


class Scan:
    """What a laser sends back from a street: s metres along it, u to its right."""

    def __init__(self, line, dice, dense=14):
        self.way, self.dice, self.rows = Along(line), dice, []
        long = self.way.line.length
        n = int(long * 60 * dense)
        self.s, self.u = dice.uniform(0, long, n), dice.uniform(-30, 30, n)
        self.y, self.nth = dice.normal(0, 0.02, n), np.ones(n, int)

    def box(self, s0, s1, u0, u1, high, green=0.0, rough=0.03):
        k = (self.s > s0) & (self.s < s1) & (self.u > u0) & (self.u < u1)
        self.y[k] = np.maximum(self.y[k], high + self.dice.normal(0, rough, k.sum()))
        self.nth[k & (self.dice.random(len(k)) < green)] = 2

    def wall(self, s0, s1, u, high, faces=5):
        """Hit on its top, and on its face from the side."""
        n = int((s1 - s0) * faces)
        self.rows.append((self.dice.uniform(s0, s1, n), u + self.dice.normal(0, 0.05, n), high * self.dice.beta(4, 1, n), np.ones(n, int)))

    def crown(self, s, u, r, high):
        d = np.hypot(self.s - s, self.u - u)
        k = d < r
        self.y[k] = np.maximum(self.y[k], high - (d[k] / r) ** 2 * high * 0.4 + self.dice.normal(0, 0.25, k.sum()))
        self.nth[k & (self.dice.random(len(k)) < 0.45)] = 2

    def points(self):
        s, u, y, nth = (np.concatenate([a, *b]) for a, b in zip((self.s, self.u, self.y, self.nth), zip(*self.rows))) if self.rows else (self.s, self.u, self.y, self.nth)
        p = self.way.place(s, u)
        return p[:, 0], p[:, 1], y, nth > 1


def photograph(path, way, greens, at, size):
    """A metre a pixel: green, grey lanes, and the shade of a wood, for the darkest there is."""
    x, z = np.meshgrid(at[0] + np.arange(size[0]) + 0.5, at[1] + np.arange(size[1]) + 0.5)
    s, u, ok = way.of(np.c_[x.ravel(), z.ravel()], 40)
    out = np.full((size[1] * size[0], 4), (150, 145, 135, 0), "u1")
    out[ok & (np.abs(u) < 10)] = (120, 120, 122, 0)
    for s0, s1, u0, u1, tone in greens: out[ok & (s > s0) & (s < s1) & (u > u0) & (u < u1)] = (*tone, 200)
    out[ok & (np.hypot(s - 10, u - 30) < 14)] = (30, 32, 36, 0)
    Image.fromarray(out.reshape(size[1], size[0], 4)).save(path)


def reach(way, line):
    s, u, _ = way.of(np.array(line, float), 40)
    return s.min(), s.max(), u.mean()


def coast(work):
    dice = np.random.default_rng(5)
    line = [[0, 0], [60, 4], [120, 20], [180, 50], [230, 90]]
    scan = Scan(line, dice)
    scan.wall(20, 32, 15.4, 1.2)
    scan.wall(32, 96, 15.4, 1.8)
    scan.box(50, 78, 15.2, 16.9, 3.0, rough=0.1)                       # clipped, and before the wall
    scan.box(100, 126, 15.0, 17.6, 7.0, rough=0.12)                     # as high as a house and level
    for k in range(4): scan.crown(136 + 7 * k, 16.5, 3.0, 5.5 + 0.9 * (k % 2))
    scan.box(168, 175, 15.6, 22, 2.7)                                  # a garage that is on no map, and is not green
    scan.box(84, 88.5, 16.3, 18.2, 1.45)                               # a car behind the wall
    scan.box(182, 185, 15.4, 17.0, 1.1, rough=0.1)                      # a shrub
    scan.box(196, 208, 16.2, 26, 6.0)                                  # a house that the map has, with a wall right before it that is its own face
    greens = [(50, 78, 15, 17, (96, 110, 70)), (100, 126, 15, 18, (70, 82, 52)), (132, 162, 13, 20, (80, 95, 60)), (182, 185, 15, 17.2, (110, 120, 84))]
    photograph(work / "seen.png", scan.way, greens, (-40, -40), (320, 200))
    x, z, y, later = scan.points()
    house = scan.way.place([196, 208, 208, 196], [16.2, 16.2, 26, 26]).tolist()
    said = {"within": [14.4, 19], "high": [0.6, 8.0], "open": [[182, 183]], "colour": "seen.png", "area": {"at": [-40, -40]}, "pixel": 1, "asphalt": 0.12}
    edges, hedges = bounds({k: v for k, v in said.items() if k != "open"}, line, [house], x, z, y, later, work)
    # The wall is one from end to end, and steps up where it does.
    assert len({e["run"] for e in edges}) == 1, edges
    ends = [reach(scan.way, [e["from"], e["to"]]) for e in edges]
    assert abs(min(e[0] for e in ends) - 20) < 1.2 and abs(max(e[1] for e in ends) - 96) < 1.2 and all(abs(e[2] - 15.4) < 0.15 for e in ends), ends
    holes = [(reach(scan.way, [a["to"]])[0], reach(scan.way, [b["from"]])[0]) for a, b in zip(edges, edges[1:])]
    assert sum(b - a > 0.8 for a, b in holes) == 1 and all(b - a < 0.8 or (abs(a - 50) < 1.6 and abs(b - 78) < 1.6) for a, b in holes), ("a wall with a hole, or one that shows through a hedge", holes)
    for e, (a, b, _) in zip(edges, ends):
        if b < 31.5: assert abs(e["high"] - 1.2) < 0.15, e
        if a > 33: assert abs(e["high"] - 1.8) < 0.15, ("as high as before the hedge", e)
    # Both hedges and the shrub. No tree, no garage, no car, no house.
    seen = sorted(reach(scan.way, h["line"]) for h in hedges)
    assert len(seen) == 3, seen
    for (a, b, _), (c, d) in zip(seen, ((50, 78), (100, 126), (182, 185))): assert abs(a - c) < 1.2 and abs(b - d) < 1.2, (seen, c, d)
    long, tall, shrub = sorted(hedges, key=lambda h: reach(scan.way, h["line"])[0])
    assert abs(np.median(long["high"]) - 3.0) < 0.2 and abs(np.median(long["wide"]) - 1.7) < 0.4 and abs(np.median(tall["high"]) - 7.0) < 0.2 and abs(np.median(tall["wide"]) - 2.6) < 0.4, (long, tall)
    assert abs(np.median(shrub["high"]) - 1.1) < 0.2
    # Its colour is as dark as in the light of the lanes, and the darker one stays the darker.
    assert max(long["tone"]) < 0.42 and sum(tall["tone"]) < sum(long["tone"]) and long["tone"][1] == max(long["tone"]), (long["tone"], tall["tone"])
    # `open` keeps it all away.
    edges, hedges = bounds({**said, "open": [[10, 97], [181, 186]]}, line, [house], x, z, y, later, work)
    assert not edges and len(hedges) == 1, (edges, hedges)
    # What stands too near the street is cut back or left out, and nothing stands in what is free.
    street = LineString(line)
    cut = massing.trimmed(long, street, 15.8)
    near = [street.distance(shapely.Point(p)) - w / 2 for p, w in zip(cut["line"], cut["wide"])]
    assert min(near) > 15.7 and np.median(cut["wide"]) < np.median(long["wide"]) and massing.trimmed(long, street, 16.8) is None, near
    # Trees that were found in a hedge are that hedge. A palm that rises out of it is a palm.
    middle = np.array(long["line"])[len(long["line"]) // 2]
    out = growth.hedged([long, tall], *np.array([middle, middle, middle + [0, 9]]).T, np.array([3.4, 9.0, 3.0]))
    assert out.tolist() == [True, False, False], out


def village(work):
    dice = np.random.default_rng(9)
    line = [[500, -900], [420, -860], [330, -850]]
    scan = Scan(line, dice, dense=20)
    scan.wall(10, 40, 6.2, 1.0)
    scan.wall(55, 80, -7.0, 2.2)
    scan.box(20, 32, -7.6, -5.8, 1.6, green=0.6, rough=0.2)
    x, z, y, later = scan.points()
    edges, hedges = bounds({"within": [5, 9]}, line, [], x, z, y, later, work)
    sides = {np.sign(reach(scan.way, [e["from"], e["to"]])[2]) for e in edges}
    assert sides == {1.0, -1.0} and len({e["run"] for e in edges}) == 2, edges
    total = sum(np.hypot(*np.subtract(e["to"], e["from"])) for e in edges)
    assert abs(total - 55) < 4, total
    assert len(hedges) == 1 and "tone" not in hedges[0], hedges
    a, b, u = reach(scan.way, hedges[0]["line"])
    assert abs(a - 20) < 1.3 and abs(b - 32) < 1.3 and abs(u + 6.7) < 0.3, (a, b, u)
    assert bounds({"within": [5, 9]}, line, [], *(v[:0] for v in (x, z, y, later)), work) == ([], []), "something out of nothing"


if __name__ == "__main__":
    work = Path(sys.argv[1]) / "bounds"
    work.mkdir(parents=True, exist_ok=True)
    coast(work)
    village(work)
    print("BOUNDS OK")
