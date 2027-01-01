"""Ground rules for two kinds of dwelling and an open shop. No plot data."""
import copy
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.grounds.frontages import spans, plan, install, plant
from tools.finish.dress import Dress
from tools.finish.land import CODE


def houses(width=12., height=8.):
    return [{"id":"home", "height":height, "fronts":[[-width / 2, 0, width / 2, 0, "Vale Road"]]}]


def lanes(at=8.):
    return [{"name":"Vale Road", "width":3., "points":[-70., 0., at, 70., 0., at]}]


rules = dict(height=[4, 12], walk=2, post=.4, gate=2.8, margin=.25, bay=2.8, depth=[1.5, 4.2],
             look="bars", tree=dict(kind="shade", size=.8, apart=3.6), plants=dict(kind="low", size=1., step=.85),
             streets=[dict(prefixes=["Vale "], types=[
                 dict(name="cottage", width=[6, 9], order="one"), dict(name="semis", width=[9, 16], order="sides"),
                 dict(name="shops", width=[16, 40])])])


def tests():
    for form in ("middle", "one", "sides"):
        gaps, bays, piers = spans(13., 2.8, .4, form, .2 if form == "middle" else 0., 2.8)
        assert len(gaps) == (1 if form == "one" else 2)
        assert len(set(piers)) == len(piers)
        assert abs(sum(length for _, length in bays) + len(gaps) * 3.2 + .4 - 13.) < 1e-6
    assert len(spans(12, [2.36, 3.19], .42, "sides", 0, 3.)[0]) == 2
    adjacent, runs, _ = spans(15., 2.94, .42, "middle", 0, 3.)
    assert len(adjacent) == 2 and all(abs(c) > 3.4 for c, _ in runs), "Spurious bay between touching piers"
    assert spans(4, 2.8, .4, "sides", 0, 3) is None
    assert not plan(houses(21), lanes(), rules)[0], "Walled a shop"
    assert not plan(houses(height=16), lanes(), rules)[0], "Walled a tower"
    assert not plan(houses(), lanes(4.), rules)[0], "Took the pavement"
    assert not plan(houses(), lanes(), rules, clear=lambda p: False)[0], "Planned on unsuitable ground"
    assert not plan(houses(), lanes(), rules, walks=[[[-3., 0.], [-3., 7.]]])[0], "Blocked a footpath"
    assert not plan(houses(), lanes() + [dict(name="Bridge", width=4., points=[1, 0, -5, 1, 0, 8])], rules)[0], "Blocked a cross street"
    assert not plan(houses(), lanes(), rules, obstacles=[(0., 2.5, 2.)])[0], "Swallowed a tree"
    shifted, _ = plan(houses(8), lanes(), rules, obstacles=[(1., 4., .4)])
    assert 1.5 <= shifted[0]["depth"] < 3.4 and len(shifted[0]["gates"]) == 1
    rows, counts = plan(houses() * 2, lanes(), rules)
    assert len(rows) == 1 and counts["blocked"] == 1, "Double wall"
    other, _ = plan(houses(), lanes(-8.), rules)
    assert len(other[0]["gates"]) == 2 and np.allclose(other[0]["at"], [0., -4.2])
    return rows


class Ground:
    def height(self, x, z): return .1
    def at(self, x, z): return CODE["grass"]
    off_road = True
    def off(self, field, x, z): return 2.


def booked(rows, folder):
    d = Dress.__new__(Dress)
    look = {"high":1.9, "pier":.4, "gate":{"deep":.4}}
    d.out, d.plots, d.taken, d.things, d.land = Path(folder), [], {}, {}, Ground()
    d.how = {"grounds": {"looks": {"bars": look}}}
    d.trunks, d.plants, d.dice = [], {}, np.random.default_rng(7)
    install(d, rules, rows)
    book = json.loads((d.out / "grounds.json").read_text())
    assert len(book["gates"]) == 2 and all(g["repeat"] for g in book["gates"])
    assert len(book["walls"]) == len(d.things["edge bars"])
    for row, (x, z, u, w, top, base) in zip(d.things["edge bars"], book["walls"], strict=True):
        assert np.allclose([row[0], row[2], row[5] * 3.], [(x + u) / 2, (z + w) / 2, np.hypot(u - x, w - z)], atol=.002)
    sheet = {"shade": {"variants":[dict(height=6., reach=2.)]}}
    before = copy.deepcopy(d.dice.bit_generator.state)
    result = plant(d, sheet, rules, rows)
    assert result.get("crowns", 0) == 1 and d.plants["shade"][0][1] == .1
    assert d.dice.bit_generator.state == before
    return result


with TemporaryDirectory() as temp:
    print("FRONTAGES OK", booked(tests(), temp))
