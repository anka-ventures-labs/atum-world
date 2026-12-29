"""Two invented stops for the shore tools and the Godot player, one with a pier, one inland."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.shore.venue import bake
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


if __name__ == "__main__":
    out = Path(sys.argv[1])
    print("VENUE TOOLS OK", sample(out / "pier", True), sample(out / "garden", False))
