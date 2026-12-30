"""Check stationary tyre support, including assemblies of a base and variants.

Run the synthetic checks alone or add paths of vehicles built with --match-contact.
"""
from pathlib import Path
import sys

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from vehicles import traffic_contact


def tread(part, pivot, radius, steps, *, phase=0., finish="rubber"):
    theta = 2 * np.pi * np.arange(steps) / steps + phase
    normals = np.column_stack([theta * 0., -np.cos(theta), np.sin(theta)]).repeat(2, axis=0)
    v = np.asarray(pivot) + radius * normals
    v[:, 0] += np.tile([-.084, .084], steps)
    f = (np.arange(0, 2 * steps, 2)[:, None] + [0, 1, 2, 2, 1, 3]) % len(v)
    return part, finish, v, normals, f.reshape(-1, 3), None, np.full(len(v), .6), None


def priorities():
    hubs = [np.array([-.76, .32, -1.4]), np.array([.8, .68, 1.25])]
    sheet = {"parts": {"a": {"pivot": hubs[0], "role": "wheel"},
                       "b": {"pivot": hubs[1], "role": "wheel"}}}
    source = [tread("a", hubs[0], .33, 24), tread("b", hubs[1], .45, 24, finish="groove")]
    # Leave an unused outlying point. The contact height comes from the faces.
    source[0] = (*source[0][:2], np.vstack((source[0][2], [0., -4., 0.])), *source[0][3:])
    names = ["paint", "rubber", "groove"]
    # The two road planes are at -10 and +230 mm. Do not promote nearby
    # bumper paint or rubber on a mud flap, or the crown of either tyre.
    points = np.array([[-.76, -.01, -1.4], [-.76, .08405, -1.4], [-.76, .16, -1.4],
                       [.80, .23, 1.25], [.8, .68, 1.25], [-.76, -.01, -1.4],
                       [-.43, -.01, -1.4], [.8, -.1, 1.25]])
    kind = np.array([1, 1, 1, 2, 2, 0, 1, 2])
    weight = np.array([.06, .5, 1., .6, .5, .8, .9, .3])
    traffic_contact.tread_priority(weight, points, kind, names, source, sheet)
    assert np.allclose(weight, [.65, 1.5, 1., 3., .5, .8, .9, .3])
    with np.testing.assert_raises_regex(ValueError, "height"):
        sheet["parts"]["b"]["pivot"] = [0., 0., 0.]
        traffic_contact.tread_priority(weight, points, kind, names, source, sheet)


def low(rows, name):
    return min(v[np.unique(t), 1].min() for p, m, v, _, t, *_ in rows
               if p == name and m in ("rubber", "groove"))


def wheel_lights():
    # A sparse vote used to place a headlamp finish on the tread. The
    # headlamp itself was still intact, so checking for loss missed this.
    import tempfile
    from vehicles import build, far, pack

    centre = [.83, .34, -1.31]
    sheet = dict(id="cart", parts={"axle": dict(role="wheel", pivot=centre)},
                 finishes={"rubber": {}, "beam": {"kind": "lamp"}, "marker": {"kind": "lamp"}})
    tyre = tread("axle", centre, .34, 12)
    marker = tread("axle", centre, .2, 6, finish="marker")
    light = tread("body", [.41, .69, -2.1], .06, 6, finish="beam")
    whole = [tyre, marker, light]
    fault = ("axle", "beam", *tyre[2:])
    assert not far.missing_lamps(whole, [*whole, fault], sheet)
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp) / sheet["id"]
        folder.mkdir()
        for extras, expected in (([], []), ([fault], ["axle_beam"])):
            pack.glb([*whole, *extras], folder / "mid.glb.bin")
            report = build.audit(folder, {"mid": 100}, assembled=(whole, sheet, set()))
            assert report["mid"]["stray_lamps"] == expected, report


def paired_stops():
    from vehicles import far

    def rear(name, centres, *, part="far"):
        # Two 20 mm triangles form each lamp. A centre stop spans both
        # halves and can pass the old check without either outer light.
        v = np.array([(x + a, y + b, 1.75) for x, y in centres for a, b in
                      ((-.010, -.010), (.010, -.010), (.010, .010), (-.010, .010))])
        f = np.arange(len(centres))[:, None] * 4 + [0, 1, 2, 2, 3, 0]
        n = np.tile([0., 0., 1.], (len(v), 1))
        return part, name, v, n, f.reshape(-1, 3), None, np.linspace(.1, .8, len(v)), None

    def faces(rows):
        return sorted((v[t].tobytes(), n[t].tobytes(), shade[t].tobytes())
                      for _, _, v, n, f, _, shade, _ in rows for t in f)

    sheet = {"finishes": {name: {"kind": "lamp"} for name in ("tail", "brake")}}
    lamps = [(0., 1.34), (-.62, .95), (.62, .95)]
    whole = [rear("brake", lamps, part="body")]
    donor = [(x, y) for x in (-.62, .62) for y in (.95, .88, .84, .80)]
    for count in (1, 2):
        body = [rear("brake", lamps[:count]), rear("tail", donor)]
        assert not far.missing_lamps(whole, body, sheet)
        fixed = far.pair_stop_lamps(body, whole)
        assert faces(body) == faces(fixed)
        stop = next(r for r in fixed if r[1] == "brake")
        assert len(stop[4]) == 6 and np.ptp(stop[2][:, 0]) > 1.25
        assert far.pair_stop_lamps(fixed, whole) is fixed
    for tail in ([(x, y - .2) for x, y in donor], [donor[0], donor[4]]):
        try:
            far.pair_stop_lamps([body[0], rear("tail", tail)], whole)
        except ValueError as error:
            assert "No matching" in str(error)
        else:
            raise AssertionError("Took a distant face or too much of a running light")


def fixture():
    # Different road heights, a loaded tyre and a tall off-road truck.
    # A ground-plane clamp would lose all three.
    left = np.array([-.72, .318, -1.34])
    right = np.array([.72, .346, -1.34])
    rear = np.array([.76, .71, 1.43])
    sheet = {"parts": {part: dict(role="wheel", pivot=hub.tolist()) for part, hub in
                       (("front-l", left), ("front-r", right), ("rear", rear))}}
    source = [tread("front-l", left, .325, 128), tread("front-r", right, .318, 128),
              tread("rear", rear, .49, 128, finish="groove")]
    rolled = [tread("front-l", left, .335, 6, phase=.5),
              tread("front-r", right, .341, 16), tread("rear", rear, .455, 12, finish="groove")]

    # Join a rim along one edge. Duplicate positions must move together.
    v = rolled[0][2]
    wall = np.vstack([v[0], v[1], v[0] + [0, .006, -.007]])
    f = np.array([[0, 1, 2]])
    rolled.append(("front-l", "rim", wall, np.tile([0., .6, .8], (3, 1)), f, None, None, None))
    rolled.append(("body", "trim", wall + [.0001, 0., 0.], rolled[-1][3], f, None, None, None))
    rolled.append(("body", "rubber", wall + [0., -.15, .011], rolled[-1][3], f, None, None, None))

    original = [r[2].copy() for r in rolled]
    gaps = traffic_contact.gaps(source, rolled, sheet)
    assert np.isclose(gaps["front-l"], 1000. * (.325 - .335 * np.cos(.5)))
    assert np.isclose(gaps["front-r"], -23.) and np.isclose(gaps["rear"], 35.)
    for missing, partial in ((source[:-1], rolled), (source, rolled[1:])):
        with np.testing.assert_raises_regex(ValueError, "tread on"):
            traffic_contact.gaps(missing, partial, sheet)
    with np.testing.assert_raises_regex(ValueError, "No wheels"):
        traffic_contact.gaps(source, rolled, {})
    out = traffic_contact.match(rolled, source, sheet)
    assert max(map(abs, traffic_contact.gaps(source, out, sheet).values())) < 1.e-5
    for part in sheet["parts"]:
        assert abs(low(out, part) - low(source, part)) < 1.e-8, part
    assert np.array_equal(out[0][2][:2], out[3][2][:2]), "Torn rim seam"
    assert out[3][2][2, 1] < wall[2, 1], "Disconnected lower sidewall"
    assert abs(out[0][2][0, 2] - left[2]) < abs(v[0, 2] - left[2]), "Flattened tread"
    assert all(out[i] is rolled[i] for i in (4, 5)), "Moved a separate object near the tyre"
    for i, (a, b) in enumerate(zip(rolled, out)):
        assert np.array_equal(original[i], a[2]), "Changed the original mesh"
        assert a[:2] == b[:2] and all(x is y for x, y in zip(a[4:], b[4:]))
        assert np.array_equal(a[2][:, 0], b[2][:, 0]), "Moved across the axle"
        assert np.allclose(np.linalg.norm(b[3], axis=1), 1.), "Normal lost its length"
        if a[1] in ("rubber", "groove") and i < 3:
            high = a[2][:, 1] >= sheet["parts"][a[0]]["pivot"][1]
            assert np.array_equal(a[2][high], b[2][high]), "Changed upper tyre"
            assert np.array_equal(a[3][high], b[3][high])
            first, second, third = b[2][b[4]].transpose(1, 0, 2)
            face = np.cross(second - first, third - first)
            assert ((face * b[3][b[4]].mean(1)).sum(1) > 0.).all(), "Inverted tread"
    assert not np.array_equal(out[0][3], rolled[0][3]), "Normals did not follow the tyre"

    # Small errors are already acceptable and applying the step twice is safe.
    again = traffic_contact.match(out, source, sheet)
    assert all(a is b for a, b in zip(out, again)), "Changed a matched mesh"
    small = [tread("front-l", left, .324, 24)]
    assert traffic_contact.match(small, source, sheet)[0] is small[0]
    with np.testing.assert_raises(ValueError):
        traffic_contact.match([tread("front-l", left, .09, 8)], source, sheet)


def packed(path):
    from vehicles import far

    whole, sheet, _ = far.folder(path)
    wheels = [name for name, item in sheet["parts"].items() if item.get("role") == "wheel"]
    assert wheels, f"No wheels in {path}"
    for level in ("mid", "far"):
        rows = list(far.rows(path / (level + ".glb.bin")))
        errors = {w: abs(low(whole, w) - low(rows, w)) * 1000 for w in wheels}
        peak = max(errors.values())
        assert peak <= 1.501, (path.name, level, errors)
        print(f"{path.name} {level} contact within {peak:.3f} mm")


if __name__ == "__main__":
    fixture()
    priorities()
    wheel_lights()
    paired_stops()
    print("Checked traffic contact, independent heights, tread priority, seams, nearby objects, stray lights and paired stop ribbons")
    for folder in sys.argv[1:]:
        packed(Path(folder))
