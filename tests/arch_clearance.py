"""A whole turn against a face whose corners are all outside the wheel."""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from vehicles import arches


def clearance(points):
    # A cylinder with an empty centre. No points on spokes or axles.
    corners = np.array([[x, y, z] for x in [-.10, .10] for y, z in
                        [(.3, 0), (0, .3), (-.3, 0), (0, -.3), (.27, 0), (0, .27)]])
    planes, limits = arches.profile(corners.reshape(-1, 3, 3))
    # A separate .2 m inner radius tests a caliper sitting inside the rim.
    assert limits[-1] >= 0.
    return arches.separation(planes, (*limits[:3], .20), np.array(points, float),
                             np.array([[0, 1, 2]], np.int32), .025)


def bridge(h):
    return [[-.28, h, -.25], [.28, h, -.25], [0, h, .25]]


assert clearance(bridge(.304))[0] > .0038
hit = clearance(bridge(.295))
assert -.0052 < hit[0] < -.0049 and hit[1] == 0 and abs(hit[3] - .295) < 1e-7, hit
assert clearance([[0., .10, 0.], [.07, .14, .02], [-.08, .14, 0.]])[0] > .02
# A triangle that only intersects the wheel in the middle of an edge.
assert clearance([[0, -.1, -.45], [0, -.1, .45], [0, -.55, 0.]])[0] < -.04
assert clearance([[.11, -.1, -.45], [.11, -.1, .45], [.11, -.55, 0.]])[0] > .0098
w = np.array([[-.7,.34,-1.4], [.7,.34,-1.4], [-.7,.34,1.4], [.7,.34,1.4]])
poses = [(0.,.001,.002,0.), (.62, .074, -.095, .0028)]
turns, shifts = arches.motion(w, .055, poses)
for rot, shift, y in zip(turns, shifts, [0., .0028]):
    np.testing.assert_allclose(rot.T @ rot, np.eye(3), atol=1e-9)
    np.testing.assert_allclose(rot @ [0, .34, 0] + shift, [0, .34 + y, 0], atol=1e-9)
    assert np.abs((w @ rot.T + shift - w)[:, 1]).max() < .060
assert .04 < np.abs((w @ turns[1].T + shifts[1] - w)[:, 1]).max()
# Degrees or missing motion data must be rejected before computing a pose.
for lock in [-.2, np.inf, 2.]:
    try:
        arches.sweep(lock)
    except ValueError:
        continue
    raise AssertionError(f"Accepted lock {lock}")
# Degenerate sources can come from a failed repair or LOD. No malformed buffer reaches C.
buffers = [[[1., 0., .1]], (-.1, .1, .30, .15), bridge(.29), [[0, 1, 2]], .025]
for i, bad in ((0, [[1., .2]]), (0, [[1., .2, np.nan]]), (1, (1., 2., 3.)),
               (2, [[1., 0.]]), (2, [[1., 0., np.inf]]*3),
               (3, [[1, 2]]), (3, [[1, 2, -1]]), (3, [[0., 1., 2.]]),
               (3, [[0, 1, 3]]), (3, [[0, 1, 2**32 + 1]]), (4, np.nan)):
    args = buffers.copy()
    args[i] = bad
    try:
        arches.separation(*args)
    except ValueError:
        continue
    raise AssertionError(f"Accepted malformed buffer {i}")
print("PASS swept tyre against broad faces, the rim, both end caps and a loaded suspension")
