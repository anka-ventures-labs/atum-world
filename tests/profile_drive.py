"""The connected lane ends needed for travel, for two surveyed four-section worlds."""
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import numpy as np

from profile_land import survey
from tools.landscape import profile, profile_land, profile_links


def inspect(folder, wet):
    survey(folder, wet, pieces=4)
    profile_land.prepare(folder, sea_level=.9)
    seam = json.loads((folder / "index.json").read_text())["segments"][0]["to_m"]
    lateral = -5.25 if wet else 9.0
    barrier = {"id":"far", "line":[[seam-22,lateral],[seam+22,lateral]]}
    index = profile_links.prepare(folder, reach=75, rails=[barrier])
    a,b,c,d = index["segments"]
    assert a["rails"][0]["line"][-1] == [seam,lateral]
    assert b["rails"][0]["line"][0] == [seam,lateral]
    assert a["rails"][0].get("continues_after") and not a["rails"][0].get("continues_before")
    assert b["rails"][0].get("continues_before") and not b["rails"][0].get("continues_after")
    tiny = [dict(from_m=0.,to_m=.5),dict(from_m=.5,to_m=2.),dict(from_m=2.,to_m=5.)]
    profile_links._rails(tiny,[dict(line=[[0.,-2],[5.,-3]])])
    assert all(tiny[1]["rails"][0][k] for k in ["continues_after","continues_before"])
    assert tiny[1]["rails"][0]["line"] == [[.5,-2.1],[2.,-2.4]]
    assert not c.get("rails") and not d.get("rails")
    try: profile_links.prepare(folder, reach=75, rails=[{"id":"broken","line":[[25,-8],[5,-8]]}])
    except ValueError: pass
    else: raise AssertionError("backwards rail accepted")
    data = (folder / index["links"]).read_bytes()
    links = profile_links.unpack(data)
    assert len(index["stamp"]) == 64
    entries = index["segments"]
    assert len(entries) == 4
    for i, row in enumerate(entries):
        assert row["at"] == [row["base_x"], row["base_z"]]
        assert row["shift"] == [a-b for a,b in zip(entries[max(0,i-1)]["at"], row["at"])]
        for step, key in ((-1,"before"), (1,"after")):
            start, count = row[key]
            points = links[start:start+count]
            if not 0 <= i+step < len(entries):
                assert not count
                continue
            assert count > 3 and len(points) == count
            assert np.all(np.diff(points[:,6]) > 0)
            assert np.all(np.sign(points[:,6]) == step)
            assert np.max(abs(points[:,6])) <= 75.01
            other = entries[i+step]
            raw = profile.unpack((folder / other["file"]).read_bytes())
            start = row["from_m" if step<0 else "to_m"]
            pick = np.searchsorted(raw["s"], points[:,6]+start-0.001)
            expected = raw["points"][pick] + [other["base_x"] - row["base_x"], 0., other["base_z"] - row["base_z"]]
            assert np.allclose(expected, points[:,:3], atol=.0001)
            assert np.allclose(raw["bearing"][pick], points[:,3])
            assert np.all(points[:,4] > 1.8)
            assert np.all(points[:,5] == raw["lanes"][pick])
    try: profile_links.unpack(data[:-1])
    except ValueError: pass
    else: raise AssertionError("truncated links accepted")
    assert index == profile_links.prepare(folder, reach=75)
    assert index == json.loads((folder / "index.json").read_text())
    b["shift"][0] += 50
    (folder / "jump.json").write_text(json.dumps(index))
    b["shift"][0] -= 50
    b["rails"] = {}
    (folder / "bad_edges.json").write_text(json.dumps(index))


def test(path):
    inspect(path / "hairpin", False)
    inspect(path / "estuary", True)
    print("PROFILE DRIVE OK")


if __name__ == "__main__":
    if len(sys.argv) == 2: test(Path(sys.argv[1]))
    else:
        with TemporaryDirectory() as tmp: test(Path(tmp))
