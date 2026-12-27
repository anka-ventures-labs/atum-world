"""Compare the build or a packed body with the traced outlines, in millimetres.

From the build directory run check.py [path/to/body.glb.bin]. Positive is
outside the photograph. The aggregate excludes roofFar because the top of
that wide-angle frame is poorly constrained. Print every trace regardless.
"""
import json
import os
from pathlib import Path
import pickle
import sys

import numpy as np
from band import K, O, skim
from vehicles import far, inspection


def vertices():
    if len(sys.argv) > 1:
        for part, finish, v, _, f, _ in far.rows(sys.argv[1]):
            if not part.startswith(("wheel", "hub")) and finish != "mirror":
                yield v, f
    else:
        with open("body.pkl", "rb") as src:
            heap = pickle.load(src)
        for (part, finish), pieces in heap.items():
            if not part.startswith(("wheel", "hub")) and finish != "mirror":
                for v, _, f in pieces:
                    yield v, f


here = Path(__file__).parent
quality = here / json.loads((here / "pipeline.json").read_text())["quality"]
plan = json.loads(Path(os.environ.get("ATUM_QUALITY", quality)).read_text())
pieces = list(vertices())
v = np.vstack([v[np.unique(f)] for v, f in pieces]).astype(float)
# Leave the mirrors out of the side contour.
p = v[~((np.abs(v[:, 0]) > .80) & (v[:, 1] > 1.02) & (v[:, 2] > -.72) & (v[:, 2] < -.42))]
report = inspection.inspect(p, K, O, plan)
for key, row in report["traces"].items():
    print(key, "median", round(float(np.median(row["mm"])), 1),
          "worst", round(row["mm"][row["peak"]]), "at", np.round(row["point_m"], 2))
print(f"{report['samples']} samples: median {report['median_mm']:.1f} mm, 90 % {report['p90_mm']:.1f} mm")

# Cross the top seal in both side views, including the roof just behind
# it. Keep these overlapping traces out of the original aggregate.
joint = {}
for view in ("g6", "g7"):
    planes = skim.planes(K[view], O["wsR"]["tr"][view], (1900, 1700), n=30)
    mm, _ = inspection.contour(p, planes)
    joint[view] = float(np.max(abs(mm)))
    if joint[view] > (15 if view == "g6" else 11):
        report["failed"].append(view + "/wsR")
report["header_peak_mm"] = joint
print("Windscreen and roof, maximum mm", joint)

# The original 30 mm search strips can reach across the roof to the aerial.
# Retain that score above. Also measure the sheet and the fin independently.
fin = (abs(p[:, 0]) < .05) & (p[:, 2] > 1.3) & (p[:, 2] < 1.6) & (p[:, 1] > 1.55)
roof = {}
for view, name in (("g7", "roofH"), ("g7", "roofR"), ("g9", "roofC")):
    planes = skim.planes(K[view], O[name]["tr"][view], plan["views"][view]["inside"], n=30)
    mm, _ = inspection.contour(p[~fin], planes)
    roof[name] = float(np.max(abs(mm)))
print("Roof only, maximum mm", roof)
# Upper edge of the bright fin on g7, at the solved 3840 x 2880 scale.
reference = [(2890, 1025), (2905, 1019), (2920, 1013), (2935, 1011),
             (2945, 1010), (2955, 1009), (2965, 1008)]
# Intersect the projected triangle edges. Thinning can remove a station.
edges = []
for v, faces in pieces:
    selected = (abs(v[:, 0]) < .05) & (v[:, 2] > 1.3) & (v[:, 2] < 1.6) & (v[:, 1] > 1.55)
    if selected.any():
        tri = faces[selected[faces].any(axis=1)]
        pixel = K["g7"].project(v)[0][tri]
        edges.append(pixel.reshape(-1, 2))
        edges.append(np.roll(pixel, 1, axis=1).reshape(-1, 2))
if not edges:
    raise ValueError("Missing aerial")
a, b = np.vstack(edges[::2]), np.vstack(edges[1::2])
errors = []
for x, y in reference:
    cross = (a[:, 0] <= x) & (b[:, 0] > x) | (b[:, 0] <= x) & (a[:, 0] > x)
    if not cross.any():
        raise ValueError(f"Missing aerial at g7 column {x}")
    start, delta = a[cross], b[cross] - a[cross]
    top = start[:, 1] + delta[:, 1] * (x - start[:, 0]) / delta[:, 0]
    errors.append(float(top.min() - y))
print("Fin errors in g7 pixels", np.round(errors, 1))
report.update(roof_peak_mm=roof, fin_px=errors)
if max(roof.values()) > 10 or max(map(abs, errors)) > 3:
    report["failed"].append("roof or aerial")
if os.environ.get("ATUM_CONTOURS"):
    Path(os.environ["ATUM_CONTOURS"]).write_text(json.dumps(report, allow_nan=False))
if report["failed"]:
    raise ValueError(f"Outline limits exceeded: {report['failed']}")
