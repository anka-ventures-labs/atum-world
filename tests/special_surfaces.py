"""Read the exported cars directly. No photographs, renderer or light bake needed.

    python3 tests/special_surfaces.py [assets/cars/model_y assets/cars/vinfast_vinbus]
"""
import argparse
import json
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from vehicles import common_cars, far, wheels
from vehicles.vf_series_mirror import driver_view
from vehicles.visibility import depth, reflected


def bend(rays, region, limit):
    """Peak deviation of a reflection from the mean direction of its neighbours."""
    assert np.isfinite(rays).all(), f"Uncovered point on {region}"
    mean = rays[:-2] + rays[2:]
    mean /= np.linalg.norm(mean, axis=-1, keepdims=True)
    error = np.degrees(np.arccos(np.clip((mean * rays[1:-1]).sum(axis=2), -1, 1)))
    peak = error.max()
    print(region, f"peak bend {peak:.4f} degrees")
    assert peak < limit, f"Reflection kinks on {region}"


def patch(mesh, across, along, axis=1, sign=1):
    v, n, f = mesh
    return reflected(v, f, n, across, along, axis=axis, sign=sign)


def exterior(body, finishes):
    """Use only the outside panels. The cabin could hide a gap in the skin."""
    points, faces, offset = [], [], 0
    for g, m, v, _, f, _ in body:
        if (g == "body" or g.startswith("door-")) and m in finishes:
            points.append(v)
            faces.append(f + offset)
            offset += len(v)
    return np.vstack(points), np.vstack(faces)


def sight_lines(name, v, f, axis, sign, across, along, least):
    # An inner face turned towards the driver, or a panel on the other
    # side of the cabin, would otherwise register as a hit through a slit.
    near = f[(v[:, axis] * sign >= least)[f].any(axis=1)]
    a, b, c = v[near].transpose(1, 0, 2)
    front = np.cross(b-a, c-a)[:, axis] * sign > 0
    skin = depth(v, near[front], across, along, axis=axis, sign=sign)
    misses = np.sum(skin < least)
    print(f"{name}, {misses} of {skin.size} sight lines missed the skin")
    assert not misses, f"Gap round the {name}"


def model_y(body, sheet):
    panes = ["windscreen", "pane-l", "pane-r", "tint", "tint", "roof", "rearscreen"]
    observed = [opening[0] for opening in sheet["cabin"]["openings"]]
    expected = [sheet["finishes"][m]["passes"] for m in panes]
    assert observed == expected, "Daylight through the cabin openings differs from the glass"

    meshes = {(g, m): (v, n, f) for g, m, v, n, f, _ in body}
    paint = meshes["body", "paint"]
    z = np.linspace(-1.96, -1.37, 296)
    # A 2 mm pitch catches slivers near the outside of the bonnet and the
    # upper windscreen, where an isolated face can throw light sideways.
    centre = patch(paint, np.linspace(-.379, .379, 380), z)
    bend(centre, "Bonnet centre", .01)
    bend(centre.transpose(1, 0, 2), "Bonnet across", .01)
    for side, sign in (("l", -1), ("r", 1)):
        edge = np.sort(sign * np.linspace(.411, .525, 58))
        bend(patch(paint, edge, z), f"Bonnet wing {side}", .015)
        # Travel along the doors below the shoulder and the handle cut-outs.
        heights = np.arange(.575, .841, .002)
        front = patch(meshes["door-f"+side, "paint"], heights, np.linspace(-.69, .16, 426), 0, sign)
        rear = patch(paint, heights, np.linspace(.39, .94, 276), 0, sign)
        bend(front, f"Front door {side}", .022)
        bend(rear, f"Rear door {side}", .070)

    for material, x, z, limit in (
        ("windscreen", np.linspace(-.575, .575, 576), np.linspace(-.935, -.405, 266), .075),
        ("roof", np.linspace(-.10, .10, 101), np.linspace(-.11, 1.08, 596), .070),
    ):
        rays = patch(meshes["body", material], x, z)
        bend(rays, material, limit)
        bend(rays.transpose(1, 0, 2), f"{material} across", limit)

    wheel_housings(meshes["body", "trim"], sheet["parts"])
    glazing(body)
    wheel_space(body, sheet["parts"], lock=.62)


def face_groups(v, f):
    """Group adjacent triangles even when several objects share one finish."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components

    a, b, c = f.T
    i, j = np.r_[a, b, c], np.r_[b, c, a]
    graph = coo_matrix((np.ones(len(i)), (i, j)), shape=(len(v), len(v)))
    _, labels = connected_components(graph, directed=False)
    return labels[a]


def steering_rim(cabin):
    """The driver's handwheel used to expose the inside of its leather ring."""
    v, n, f = next((v, n, f) for g, m, v, n, f, _ in cabin if (g, m) == ("steer", "in-rimhide"))
    # Separate the large closed grip from the padded spokes in this finish.
    labels = face_groups(v, f)
    rim = f[labels == np.argmax(np.bincount(labels))]
    p = v[rim].astype(float)
    p -= p.mean((0, 1))
    a, b, c = p.transpose(1, 0, 2)
    faces = np.cross(b-a, c-a)
    cm3 = np.sum(a * faces) * 1e6 / 6
    print(f"Model Y steering rim signed volume {cm3:.1f} cm³")
    assert 600 < cm3 < 850, "Open or inward-facing steering rim"
    assert np.mean((faces*n[rim].mean(1)).sum(1) > 0) > .999, "Inward-facing leather normals"


def glazing(body):
    """Follow the joints over the scuttle, panoramic roof and side windows."""
    finishes = {"paint", "black", "trim", "tint", "roof", "windscreen", "rearscreen", "pane-l", "pane-r"}
    v, f = exterior(body, finishes)
    sight_lines("Model Y roof and screens", v, f, 1, 1, np.linspace(-.53, .53, 40),
                np.arange(-1.25, 1.8002, .00065), .94)
    height = np.r_[np.arange(1.135, 1.427, .0015), 1.427]
    for sign in (-1, 1):
        sight_lines(f"Model Y side {sign}", v, f, 0, sign, height,
                    np.arange(-.45, .95, .00055), .60)


def wheel_housings(trim, parts):
    """There should be dark trim behind the opening, including the rear shoulder."""
    v, _, f = trim
    a, b, c = v[f].transpose(1, 0, 2)
    facing = np.cross(b-a, c-a)[:, 0]
    height = np.arange(.306, .8001, .002)
    for tag in ("fl", "fr", "rl", "rr"):
        part = parts["wheel-" + tag]
        x, y, z = part["pivot"]
        along = z + np.arange(-.43, .4301, .002)
        radius = np.hypot(height-y, along[:, None]-z)
        band = (radius > part["radius"] + .01) & (radius < .43)
        # The other side of the car, a back face of the trim or the wheel
        # itself cannot count as a liner viewed from this side.
        skin = depth(v, f[facing*x > 0], height, along, axis=0, sign=np.sign(x))
        missed = np.sum((skin < .40) & band)
        print(f"Housing {tag}, {missed} of {band.sum()} rays missed the lining")
        assert band.sum() > 18000 and not missed, f"Daylight over wheel {tag}"


def vinbus(body, sheet):
    assert sheet.get("built_in_wheel") is True and sheet["chairs"] == 0
    screen = next((v, n, f) for g, m, v, n, f, _ in body if (g, m) == ("body", "windscreen"))
    # At 4 mm intervals include the two turns into the pillars.
    glass = patch(screen, np.linspace(-1.06, 1.06, 531), np.linspace(1.30, 2.212, 229), 2, -1)
    bend(glass, "Bus windscreen", .12)
    bend(glass.transpose(1, 0, 2), "Bus windscreen across", .26)

    apertures(body)
    open_doors(body, sheet["parts"])
    wheel_space(body, sheet["parts"], lock=.60)
    seat_tops(body)
    bus_grips(body, sheet)
    mirror_backs(body)
    mirror_sight(body, sheet, sheet["driver"])
    running_lights(body)


def mirror_sight(body, sheet, eye):
    """A dark side panel can look like a window from outside."""
    clear = [m for m, spec in sheet["finishes"].items() if spec.get("kind") == "glass"]
    for side in (-1, 1):
        fraction, blocked = driver_view(body, eye, side, clear)
        print(f"{sheet['id']} driver sees {fraction:.2%} of mirror {side:+d}")
        assert fraction >= .95, f"Blocked view of the driver's mirror {side:+d} by {blocked}"


def furnished_view(body, sheet, cabin):
    """Use the two front seat placements and the parked wiper rule in Car._furnish."""
    scene = [row for row in body if row[0] != "wiper"]
    for g, m, v, n, f, shade in cabin:
        if g == "seat":
            for position in sheet["cabin"]["seats"]:
                scene.append((g, m, v + position, n, f, shade))
        else:
            scene.append((g, m, v, n, f, shade))
    mirror_sight(scene, sheet, sheet["cabin"]["eye"])


def mirror_backs(body):
    """Check the glass across each rear opening from its own reflection axis."""
    cases, triangles = exterior(body, {"lip"})
    lenses, faces = exterior(body, {"mirror"})
    for hand in (-1, 1):
        side = faces[(hand * lenses[faces, 0] > 1.).all(1)]
        a, b, c = lenses[side].astype(float).transpose(1, 0, 2)
        back = np.cross(b-a, c-a).sum(0)
        back /= np.linalg.norm(back)
        assert back[2] > .89 and hand * back[0] < -.3, "Mirror faces away from its driver"
        right = np.cross([0., 1., 0.], back)
        right /= np.linalg.norm(right)
        frame = np.column_stack((right, np.cross(back, right), back))
        # Probe the middle of the panel. The rim and the radiused corners
        # sit outside this rectangle. No other trim should touch the glass.
        middle = .5 * (lenses[side].min((0, 1)) + lenses[side].max((0, 1)))
        x, y = np.arange(-.070, .072, .004), np.arange(-.19, .191, .004)

        def surface(v, f):
            local = (v-middle) @ frame
            near = (np.abs(local) < [.14, .32, .03]).all(1)
            t = f[near[f].all(1)]
            a, b, c = local[t].transpose(1, 0, 2)
            outward = np.cross(b-a, c-a)[:, 2] > 0.
            assert outward.any(), "No backing behind the wing mirror"
            return depth(local, t[outward], x, y, axis=2)

        offset = surface(lenses, side) - surface(cases, triangles)
        assert np.all((offset > .002) & (offset < .004)), "Missing or obstructed wing mirror"


def running_lights(body):
    """Small running-light rings need their faces and corner normals to agree."""
    v, n, f = next((v, n, f) for g, m, v, n, f, _ in body if (g, m) == ("body", "drl"))
    a, b, c = v[f].astype(float).transpose(1, 0, 2)
    normal = np.cross(b-a, c-a)
    corners = n[f].sum(1)
    facing = (normal * corners).sum(1)
    magnitude = np.linalg.norm(normal, axis=1) * np.linalg.norm(corners, axis=1)
    assert np.all(facing > -.1 * magnitude), "Inverted reflection on a running light"


def bus_grips(body, sheet):
    """A single built-in rim should pass through both hands of the traffic driver."""
    spec = json.loads((ROOT / "recipes/cars/vinfast_vinbus/recipe.json").read_text())["steering"]
    hands = np.array(spec["grip"]) * [[-1, 1, 1], [1, 1, 1]]
    poses = sorted((ROOT / "recipes/people/rocketbox").glob("*/recipe.json"))
    assert poses, "Missing seated-driver poses"
    for path in poses:
        ring = json.loads(path.read_text())["pose"]["wheel"]
        tilt = np.radians(ring["tilt"])
        top = np.array([0., np.cos(tilt), -np.sin(tilt)])
        a = np.radians(ring["hands"])
        aim = np.sin(a)[:, None]*[1., 0., 0.] + np.cos(a)[:, None]*top
        np.testing.assert_allclose(hands, ring["at"] + ring["radius"]*aim, atol=.00015)

    v, f = exterior(body, {"lip"})
    angle = np.radians(spec["inclination"])
    up = np.array([0., np.sin(angle), -np.cos(angle)])
    side = np.array([1., 0., 0.])
    frame = np.stack([side, up, np.cross(side, up)])
    for grip in hands + sheet["driver"]:
        local = (v - grip) @ frame.T
        near = f[(np.linalg.norm(local, axis=1)[f] < .065).all(1)]
        for sign in (-1, 1):
            skin = depth(local, near, [-.002, .002], [-.002, .002], axis=2, sign=sign)
            assert (skin > .010).all() and (skin < .019).all(), "Grip misses the built-in steering wheel"


def seat_tops(body):
    """All 28 backrests should have their broad end faces pointing up."""
    v, n, f = next((v, n, f) for g, m, v, n, f, _ in body if (g, m) == ("body", "seat"))
    for height, seats in ((1.30, 10), (1.73, 17), (1.65, 1)):
        top = f[(np.abs(v[f, 1]-height) < .008).all(1)]
        a, b, c = v[top].transpose(1, 0, 2)
        area = np.cross(b-a, c-a)[:, 1] / 2
        assert (area > 0).all() and (n[top, 1] > .9).all(), "Inward-facing seat end"
        # A 410 × 44 mm rounded end projects to about 162 cm² before
        # simplification. Check each cap independently after packing.
        areas = np.bincount(face_groups(v, top), weights=area)
        caps = areas[areas > 0]
        assert len(caps) == seats, f"Missing seat tops at {height} m"
        assert (caps > .013).all() and (caps < .017).all(), "Collapsed seat end"


def apertures(body):
    """Check the entrance, both exit leaves, the step, and all four bands of glazing."""
    wall = {"tint", "windscreen", "gap", "black", "skirt", "paint", "frame", "rubber", "lip", "matrix", "stripe"}
    v, f = exterior(body, wall)
    for name, axis, sign, across, along, least in (
        ("front", 2, -1, np.linspace(-1.11, 1.11, 25), np.arange(1.16, 2.41, .0005), 4.30),
        ("rear", 2, 1, np.linspace(-1.05, 1.05, 25), np.arange(1.13, 2.43, .0005), 5.03),
        ("left", 0, -1, np.linspace(1.22, 2.25, 22), np.arange(-4.41, 5.11, .0006), 1.14),
        ("right", 0, 1, np.linspace(1.22, 2.25, 22), np.arange(-4.41, 5.11, .0006), 1.14),
        ("step", 0, 1, np.linspace(.56, 1.22, 14), np.arange(-.67, .80, .0006), 1.14),
    ):
        sight_lines(f"bus {name} opening", v, f, axis, sign, across, along, least)

    # A flat decal over a recessed door could pass the side view. Shear
    # the wall about its outer face for two views looking along the bus.
    for slope in (-2, 2):
        points = v.copy()
        points[:, 2] -= slope * (v[:, 0] - 1.22)
        sight_lines(f"bus exit at slope {slope}", points, f, 0, 1, np.linspace(.56, 2.18, 23),
                    np.arange(-.69, .81, .0006), 1.14)


def open_doors(body, parts):
    """The backing moves with the door and leaves the centre of each opening clear."""
    posed = []
    for g, m, v, n, f, shade in body:
        if g.startswith("door-"):
            hinge = parts[g]
            centre = np.array(hinge["pivot"])
            c, s = np.cos(hinge["angle"]), np.sin(hinge["angle"])
            turn = np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]])
            v = (v-centre) @ turn + centre
        posed.append((g, m, v, n, f, shade))
    v, f = exterior(posed, {row[1] for row in posed})
    outer = f[(v[:, 0] > 1.12)[f].any(axis=1)]
    for name, low, high in (("entrance", -4.15, -3.75), ("exit", -.42, .43)):
        skin = depth(v, outer, np.linspace(.56, 2.07, 30), np.linspace(low, high, 110), axis=0)
        assert not (skin > 1.12).any(), f"Obstruction at the open {name}"


def enters_wheel(triangle, lo, hi, radius):
    """Cut a triangle between the two sidewalls, then test its projection on the tyre plane."""
    path = list(triangle)
    for x, sign in ((lo, 1), (hi, -1)):
        keep = []
        for a, b in zip(path, path[1:] + path[:1]):
            if (a[0]-x)*sign >= 0:
                keep.append(a)
            if (a[0]-x)*(b[0]-x) < 0:
                keep.append(a + (b-a) * ((x-a[0])/(b[0]-a[0])))
        path = keep
    if not path:
        return False

    p = np.asarray(path)[:, 1:]
    d = np.roll(p, -1, axis=0) - p
    cross = p[:, 0]*d[:, 1] - p[:, 1]*d[:, 0]
    if ((cross >= 0).all() and (cross > 0).any()) or ((cross <= 0).all() and (cross < 0).any()):
        return True  # The axle is inside the projected polygon.
    along = -(p*d).sum(1) / np.maximum((d*d).sum(1), 1e-15)
    nearest = p + np.clip(along, 0, 1)[:, None]*d
    return (np.linalg.norm(nearest, axis=1) < radius).any()


def inner_wall(body, rubber, pivot, radius, base, lock):
    """Sample the actual inner wall on both sides of the front spindle."""
    limit = wheels.planted_inboard(rubber, pivot, base, lock)
    v, f = exterior(body, {"trim", "within", "gap"})
    # Stay above the sill and away from the return into the outer arch.
    height = pivot[1] + radius * np.linspace(.10, .45, 20)
    distance = radius * np.linspace(.32, .68, 30)
    z = pivot[2] + np.r_[-distance[::-1], distance]
    wall = depth(v, f, height, z, axis=0, sign=np.sign(pivot[0]))
    assert wall.min() > .30, "Missing inner wall"
    print(f"Front inner wall, {(limit - wall.max())*1000:.2f} mm beyond planted tyre")
    assert wall.max() < limit - .004, "Inner wall cuts the planted steering envelope"


def wheel_space(body, parts, lock):
    """Keep the rolling cylinders clear at rest and through the turn."""
    tyres = {g: v for g, m, v, *_ in body if g.startswith("wheel-") and m == "rubber"}
    required = {name for name, part in parts.items() if part["role"] == "wheel"}
    assert len(required) == 4 and tyres.keys() == required, "Missing wheel"
    base = parts["wheel-rl"]["pivot"][2] - parts["wheel-fl"]["pivot"][2]
    for wheel, rubber in tyres.items():
        pivot = np.array(parts[wheel]["pivot"])
        radius = parts[wheel]["radius"] + .003
        lo, hi = np.array([rubber[:, 0].min(), rubber[:, 0].max()]) - pivot[0]
        extent = np.hypot(radius, max(abs(lo), abs(hi)))
        hits = {}
        for g, m, v, _, f, _ in body:
            # The brake caliper belongs inside the rim.
            if g.startswith(("wheel-", "hub-")) or m == "caliper":
                continue
            faces = (v-pivot)[f]
            keep = (faces.max(1) > -extent).all(1) & (faces.min(1) < extent).all(1)
            if not keep.any():
                continue
            nearby = faces[keep]
            for steer in (0., -lock, -lock/2, lock/2, lock) if pivot[2] < 0 else (0.,):
                # Invert the rotation in Car._place, including the extra
                # angle of the wheel on the inside of the curve.
                t = np.tan(steer)
                yaw = np.arctan2(t, 1 + pivot[0]*t/base)
                c, s = np.cos(yaw), np.sin(yaw)
                local = nearby @ np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
                # A floor can cross the tyre with all its vertices outside.
                near = (local.max(1) > [lo, -radius, -radius]).all(1)
                near &= (local.min(1) < [hi, radius, radius]).all(1)
                count = sum(enters_wheel(tri, lo, hi, radius) for tri in local[near])
                if count:
                    hits[g, m, steer] = int(count)
        print(f"{wheel}, {sum(hits.values())} contacts with fixed faces")
        assert not hits, f"Obstruction at {wheel} from {hits}"
        if pivot[2] < 0:
            inner_wall(body, rubber, pivot, parts[wheel]["radius"], base, lock)


def cylinder_cases():
    # Axle through the face, edge through the tread, and a nearby triangle
    # whose projection covers the axle but only outside the sidewalls.
    floor = np.array([[0., -3, -3], [0, 3, -3], [0, 0, 4]])
    assert enters_wheel(floor, -.1, .1, 1)
    assert enters_wheel(floor[::-1], -.1, .1, 1)
    assert enters_wheel(floor + [0, 0, 3.5], -.1, .1, 1)
    assert not enters_wheel(floor + [0, 0, 4.1], -.1, .1, 1)
    floor[2, 0] = 1
    assert not enters_wheel(floor, -.1, .1, 1)


if __name__ == "__main__":
    cylinder_cases()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folders", type=Path, nargs="*")
    checks = {"model_y": model_y, "vinfast_vinbus": vinbus}
    for folder in parser.parse_args().folders or [ROOT / "assets/cars" / name for name in checks]:
        body, sheet, _ = far.folder(folder)
        checks[sheet["id"]](body, sheet)
        peak, gap = common_cars.plate_fit(body, sheet)
        print(f"Plate peak {peak:.2f} mm, centre gap {gap:.2f} mm")
        assert peak < 1.8 and gap < 8., "An obscured or unsupported plate"
        if sheet["id"] == "model_y":
            cabin = list(far.rows(folder / "cabin.glb.bin"))
            steering_rim(cabin)
            furnished_view(body, sheet, cabin)
