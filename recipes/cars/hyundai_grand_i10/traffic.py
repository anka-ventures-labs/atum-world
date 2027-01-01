"""Keep the radio aerial in both traffic copies of the Grand i10."""
import json
import os
from pathlib import Path

import numpy as np
from vehicles import far


def mast(foot, tip, light):
    """Eight triangles between the roof and the original tip.

    The wrap can miss this 6.4 mm rod altogether. Keep the circumference of
    the close eight-sided section with a triangular one. Turn it 15 degrees
    so the front and side widths agree. Extend it back under the curved
    roof, since the socket too can disappear at a distance.
    """
    vector = tip - foot
    length = np.linalg.norm(vector)
    axis = vector / length
    across = np.array([1., 0., 0.])
    side = np.cross(axis, across)
    angle = np.arange(3) * 2. * np.pi / 3. + np.pi / 12.
    radial = np.cos(angle)[:, None] * across + np.sin(angle)[:, None] * side
    radius = .0032 * 8 * np.sin(np.pi / 8) / (3 * np.sin(np.pi / 3))
    extra = .059
    a, b = foot - extra * axis + radius * radial, tip + radius * radial
    v = np.vstack([a, b, a, b])
    n = np.vstack([radial, radial, np.tile(-axis, (3, 1)), np.tile(axis, (3, 1))])
    f = np.array([[0, 1, 4], [0, 4, 3], [1, 2, 5], [1, 5, 4],
                  [2, 0, 3], [2, 3, 5], [6, 8, 7], [9, 10, 11]], dtype=np.uint32)
    start, end = light
    low = np.clip(start - extra / length * (end - start), 0., 1.)
    shade = np.repeat([low, end, low, end], 3)
    return "trim", v.astype("f4"), n.astype("f4"), f, shade.astype("f4")


def build(path, ends, *, kept=None):
    rows = far.rows(path / "body.glb.bin")
    _, _, v, _, _, openness = next(row for row in rows if row[:2] == ("body", "trim"))
    lights = []
    for point in ends:
        near = np.linalg.norm(v - point, axis=1) < .006
        if not near.any():
            raise ValueError("Lost the aerial in the close mesh")
        lights.append(openness[near].mean())
    far.main(path, kept=kept, match_contact=True, details=[mast(*ends, lights)],
             single_lamps=("turn-fl", "turn-fr", "beam"))


if __name__ == "__main__":
    info = json.loads((Path(os.environ["WORK"]) / "body.json").read_text())
    build(Path(os.environ["ASSET"]), np.asarray(info["aerial"]))
