"""Fit the Minio bumpers after adding the lower lips and taxi details.

The measured shell and its trim came to 3.1235 m against 3.090 m in
specs.json. Splitting the surplus across nose and tail follows the four
camera views with end outlines. See README.md for residuals and limitations.
"""

import numpy as np


def profile(z):
    """Station and local length scale. The wheel housings stay where fitted."""
    # Start outside the entire steered tyre envelope. The blend matches
    # position, slope and curvature at each end of the transition.
    t = np.clip((np.abs(z) - 1.350) / .210, 0., 1.)
    trim = np.where(z < 0., .026, .0075)
    shift = trim * t**3 * (10. - 15. * t + 6. * t**2)
    return z - np.sign(z) * shift, 1. - trim * 30. * t**2 * (1. - t)**2 / .210


def station(z):
    return round(float(profile(z)[0]), 4)


def fit(heap):
    for (part, _), meshes in heap.items():
        if part.startswith(("wheel-", "hub-")):
            continue
        for i, mesh in enumerate(meshes):
            v, n = mesh[0].copy(), mesh[1].copy()
            v[:, 2], scale = profile(v[:, 2])
            n[:, 2] /= scale
            n /= np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]
            meshes[i] = (v, n, *mesh[2:])
