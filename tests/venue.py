"""Two invented stops for the shore tools and the Godot player, one with a pier, one inland."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.shore.venue import Ground, bake
from tools.landscape.heights import unpack


def sample(path, waterfront):
    path.mkdir(parents=True, exist_ok=True)
    water = 0.5 if waterfront else None
    cm = [int(200 + x * 1.0) if z <= 0 or not waterfront else int(max(0, 200 - z * 25)) for z in range(-20, 21, 2) for x in range(-20, 21, 2)]
    terrain = dict(step=2, rows=21, cols=21, at=[-20, -20], cm=cm)
    features = dict(
        buildings=[dict(id="a", ring=[[-12, -13], [-5, -13], [-5, -6], [-12, -6]], height_m=4.1, kind="shop")],
        roads=[dict(id="r", points=[[-18, -3], [18, -3]], width_m=4.25, kind="service")],
        lots=[dict(id="b", ring=[[5, -7], [16, -7], [16, -1], [5, -1]], kind="parking")],
        trails=[], ground=[], barriers=[], trees=[], points=[], shore=[])
    data = dict(id="pier" if waterfront else "garden", terrain=terrain, features=features, water_m=water,
                extent=[-20, -20, 20, 20], anchors={}, walk=[])
    options = dict(seats={"one": dict(at=[0, 11 if waterfront else 8], face=[1, 0], table=True, cup=[.2,.47,.08], food=[-.01,.52,.04])})
    if waterfront:
        # Some surveys report a flat water surface, even above the selected tide.
        for j in range(14, 21):
            cm[21*j:21*(j+1)] = [52]*21
        cm[4*21+10] = 52  # isolated low area, away from the water
        options["flat_water_m"] = .52
        data["pier"] = dict(id="d", ring=[[-4, -1], [4, -1], [4, 16], [-4, 16]], axis=[[0, -1], [0, 16]], y=2.)
        options["pier"] = dict(open_edges=[0], landings=[0], lamp_every=7.)
        options["viewers"] = [dict(at=[-2.5, 14.], face=[0,1])]
        options["lifesavers"] = [dict(at=[-3.9,7.5],face=[1,0])]
        options["street_lamps"] = [dict(at=[15.,1.],face=[0,-1])]
        options["buildings"] = dict(details={"a":dict(gable=1.25)})
    else:
        options["tree"] = "missing"
        features["trees"] = [dict(at=[-15, -14])]
        options["buildings"] = dict(details={"a":dict(door=dict(at=[-9.,-6.],width=1.7))})
        data["steps"] = dict(top=[6, 3.3, 2], bottom=[6, 2.1, 5], width_m=2., count=8)
    # A skewed apron inland and a narrow threshold beside the pier. Neither
    # falls on grid nodes. The ground under the entire footprint must be level.
    pad = (dict(ring=[[8, -12], [9.25, -12.3], [10.4, -11.3], [9.3, -10.8]], height=2.21)
           if waterfront else dict(ring=[[6.8, -16.2], [12.8, -15.7], [12.6, -11.6], [6.4, -12]], height=2.26))
    pad.update(blend=3., limit=.4)
    raw_ground = Ground(data, options)
    options["level_areas"] = [pad]
    before = json.dumps(data)
    graded = Ground(data, options)
    assert json.dumps(data) == before, "Never change the survey"
    for corner in pad["ring"]:
        assert abs(graded.level(corner)-pad["height"]) < .005, "An edge of the plinth is in mid-air"
    assert abs(raw_ground.level([-17., -18.]) - graded.level([-17., -18.])) < .004
    try:
        Ground(data, dict(options, level_areas=[pad, pad]))
    except ValueError:
        pass
    else:
        raise AssertionError("Two pads cannot claim the same ground")
    occupied = [[1, 1], [2, 1], [2, 2]] if waterfront else [[6, 1], [7, 1], [7, 2]]
    for bad in [dict(ring=occupied, limit=3.), dict(limit=.015), dict(blend=-1.), dict(height=float("nan")),
                dict(ring=[[0, 0], [3, 3], [1, 1]]), dict(ring=[[1, 0], [3, 1], [1, 6], [3, 4]]),
                dict(ring=[[17, 0], [24, 2], [17, 4]])]:
        try:
            Ground(data, dict(options, level_areas=[dict(pad, **bad)]))
        except ValueError:
            pass
        else:
            raise AssertionError("Bad grading instruction accepted " + str(bad))
    plan = bake(data, options, path)
    raw = (path / "venue.bin").read_bytes()
    assert json.loads((path / "venue.json").read_text())["version"] == 1
    a, n = plan["land"]["range"]
    y, _ = unpack(plan["land"], raw[a:a+n])
    assert y.shape == (21, 21)
    assert bool(y[19, 10] < 0.5) == waterfront, "A water-filled survey became a sheet of dry land"
    if waterfront:
        assert y[19, 10] < -1.0 and y[14, 10] > y[19, 10], "No shoreward grade on the inferred bed"
        assert abs(y[4, 10] - .52) < .01, "A disconnected inland patch became open water"
    assert plan["triangles"] > 100 and plan["seats"]["one"]["table"]
    assert plan["walls"] and plan["buildings"] == 1
    if not waterfront:
        assert "missing" in plan["trunks"] and len(plan["trunks"]["missing"]) == 1
        assert plan["trunks"]["missing"][0] not in plan["posts"]
    assert len(raw) < 400000
    return len(raw)


def landing_limits():
    # A flat approach is still reserved when no grading was needed.
    data = dict(extent=[-4,-4,4,4], features={}, terrain=dict(
        step=1, rows=9, cols=9, at=[-4,-4], cm=[200]*81))
    pad = dict(ring=[[-.5,-.8], [.5,-.8], [.5,-.2], [-.5,-.2]], height=2.3, blend=.5, limit=.4)
    pier = dict(ring=[[-1,0], [1,0], [1,2], [-1,2]], y=2.)
    stair = dict(top=[0,2,0], bottom=[0,1.5,2], width_m=2., count=5)
    wet = dict(data, water_m=.5, terrain=dict(data["terrain"], cm=[0]*9+[200]*72))
    other = [[1.1, 1.1], [1.9, 1.1], [1.9, 1.9]]
    failures = []
    for label, survey, level in [
            ("pier", dict(data, pier=pier), pad), ("stairs", dict(data, steps=stair), pad),
            ("pier approach", dict(data, pier=pier), dict(pad, ring=[[-.4,-2.7],[.2,-2.7],[.3,-2.5]])),
            ("wet blend", wet, dict(pad, blend=3.3)),
            ("waterline", dict(wet, terrain=dict(data["terrain"], cm=[50]*81)), dict(pad, height=.8)),
            ("water", dict(data, water_m=.5), dict(pad, height=.501, limit=2.))]:
        try:
            Ground(survey, dict(level_areas=[level], pier=dict(landings=[0])))
        except ValueError:
            continue
        failures.append(label)
    try:
        Ground(data, dict(level_areas=[pad, dict(pad, ring=other, blend=1.1)]))
    except ValueError:
        pass
    else:
        failures.append("overlapping blends")
    both = Ground(data, dict(level_areas=[pad, dict(pad, ring=other, height=1.9)]))
    assert abs(both.level([1.5, 1.5])-1.9) < .005
    try:
        flat = Ground(data, dict(level_areas=[dict(pad, height=2.1, limit=.1)]))
        assert abs(flat.level([0.,-.5])-2.1) < .005
    except ValueError:
        failures.append("exact limit")
    assert not failures, "Grading conflict checks failed: " + str(failures)


if __name__ == "__main__":
    landing_limits()
    out = Path(sys.argv[1])
    print("VENUE TOOLS OK", sample(out / "pier", True), sample(out / "garden", False))
