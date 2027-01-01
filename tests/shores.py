"""A real shelf calculation on invented lakes, and a rising queue rail away from any water."""
import math
import sys
from pathlib import Path

import numpy as np
from shapely.geometry import LineString, Point, box

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.grounds.rails import rail
from tools.lagoon import strand


def verify(path, ground, pitch, height=.9, radius=.06):
    row, boxes = rail(path, ground, every=pitch, high=height, radius=radius)
    n = max(1, round(path.length / pitch))
    assert len(row["posts"]) == n + 1 and len(boxes) == n
    for i, (x, y, z) in enumerate(row["posts"]):
        assert path.interpolate(i / n, normalized=True).distance(Point(x, z)) < 1e-4
        assert abs(y - ground(x, z)) < 1e-4
    for a, b, (x, z, u, v, angle, tall) in zip(row["posts"], row["posts"][1:], boxes):
        assert tall == height and v == radius
        for end in (a, b):
            dx, dz = end[0] - x, end[2] - z
            assert abs(abs(dx * math.cos(angle) - dz * math.sin(angle)) - (u - radius)) < .0002
            assert abs(dx * math.sin(angle) + dz * math.cos(angle)) < .0002
    return row


rim = box(-50, -80, 50, 60)
profile = {"level": -.25, "shelf": [[0, .5], [5, -.5], [10, -1]]}
ring = rim.buffer(-3.5).exterior
# Across the start of a closed outline, in both directions.
for s, t in [(4, -3), (-3, 4), (20, 24)]:
    start, end = ring.interpolate(s), ring.interpolate(t)
    section, y = strand(rim, profile, start, end, .05)
    assert math.isclose(y, -.2) and math.isclose(section.length, abs(s - t))
    assert Point(section.coords[0]).distance(start) < 1e-6
    verify(section, lambda x, z: y, 1.35)
# The same rail must work on a slope with a bend, even if the two ends have different heights.
row = verify(LineString([(1, 4), (4, 8), (8, 5)]), lambda x, z: x*.1 + z*.05, 1.25, 1.1, .045)
assert row["posts"][0][1] != row["posts"][-1][1]
# A ditch squeezes the shelf just as the water mesh does.
ditch = box(-5, -50, 5, 50)
narrow, y = strand(ditch, profile, [4, 3], [4, -15], .05)
assert 3.5 < narrow.coords[0][0] < 4
split = box(-40, -30, -10, 30).union(box(10, -30, 40, 30)).union(box(-11, -1, 11, 1))
for f in (lambda: strand(rim, profile, [4, 5], [1, 2], 1),
          lambda: strand(rim, profile, [4, 5], [1, 2], .05),
          lambda: strand(split, profile, [-13.5, 2], [13.5, 2], .05),
          lambda: verify(LineString([(1, 1), (2, 2)]), lambda x, z: 0, 0),
          lambda: verify(LineString([(1, 1), (2, 2)]), lambda x, z: np.nan, 1)):
    try: f()
    except ValueError: continue
    raise AssertionError("Bad height, path or spacing accepted")
print("PASS curved and shrinking banks, broken contour, uphill positions and bearing of every box")
