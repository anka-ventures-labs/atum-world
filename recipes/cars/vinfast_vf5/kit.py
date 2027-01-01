"""What every step of this car shares: sizes, the list of finished meshes, mirroring, slabs and tubes."""
import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ATUM = HERE.parent.parent.parent
sys.path[:0] = [str(HERE), str(ATUM / "tools")]
import numpy as np
from shapely import affinity
from vehicles import shapes
from vehicles.cabin import plate
from vehicles.mirrored import Heap
from vehicles.stages import write_sheet as write_json

A = np.array
WORK = Path(os.environ.get("WORK", "."))
AXLE = 2.514 / 2
TYRE = 0.4318 + 2 * 0.205 * 0.55  # 205/55 R17
STANDS = 0.322  # axle height and rolling radius, including Herio


def outward(m):
    """A closed mesh with its outside out, by the sign of its volume."""
    v, n, f = m[:3]
    p = v - v.mean(0)
    if np.einsum("ij,ij->", p[f[:, 0]], np.cross(p[f[:, 1]], p[f[:, 2]])) < 0:
        f = f[:, ::-1]
    g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    if np.einsum("ij,ij->", g, n[f[:, 0]]) < 0:
        n = -n
    return v, n, f


def tube(*a, **k):
    return shapes.tube(*a, outward=True, **k)
