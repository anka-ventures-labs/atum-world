"""Check the actual exported meshes in addition to the construction surfaces."""
import json
from pathlib import Path
import sys

import numpy as np

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root / "tools"))
from vehicles import far, inspection, wheels
from vehicles.visibility import depth, reflected
from vehicles.common_cars import plate_fit
from vehicles.vf_series_mirror import driver_view

folder = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "assets/cars/vinfast_vf7"
sheet = json.loads((folder / "sheet.json").read_text())
panes = ("windscreen", "pane-l", "pane-r", "tint", "tint", "roof", "rearscreen")
transmission = [sheet["finishes"][name]["passes"] for name in panes]
assert [row[0] for row in sheet["cabin"]["openings"]] == transmission, "Cabin light differs from glass"
body, rubber = {}, {}
rows = list(far.rows(folder / "body.glb.bin"))
# Measure from the seat with the door covers and the cabin in place.
# A mirror can have the correct plane and still be inside its housing.
panels = rows + list(far.rows(folder / "cabin.glb.bin"))
panels = [row for row in panels if not row[0].startswith(("wheel", "hub", "seat"))]
transparent = [k for k, v in sheet["finishes"].items() if v["kind"] == "glass"]
for side in (-1, 1):
    share, blocked = driver_view(panels, sheet["driver"], side, transparent)
    print(f"VF 7 mirror from driver {side:+d}: {share:.2%}")
    assert share > .95, (side, share, blocked)

recipe = root / "recipes/cars/vinfast_vf7"
measurement = inspection.axles(sheet, rows, json.loads((recipe / "recipe.json").read_text()),
                               json.loads((recipe / "layout.json").read_text()))
print(f"VF 7 wheelbase {measurement['wheelbase_m']:.3f} m")
assert len(sheet["plates"]) == 2 and {p["front"] for p in sheet["plates"]} == {False, True}
peak, gap = plate_fit(rows, sheet)
print(f"VF 7 number plates, obstruction {peak:.2f} mm, worst median stand-off {gap:.2f} mm")
assert peak < 0 and gap < 6., "Obscured or unsupported number plate"
for part, finish, v, normals, f, shade in rows:
    body[part, finish] = v, f
    if (part, finish) == ("body", "paint"):
        paint_normals = normals
    if (part, finish) == ("body", "roof"):
        centre = (np.abs(v[:, 0]) < .4) & (v[:, 2] >= 0) & (v[:, 2] <= 1.14)
        assert centre.any() and normals[centre, 1].min() > .95, "Sharp normal on roof glass"
    if finish == "rubber":
        rubber[part] = normals

# The mirror leg is a separate swept solid in the door trim. Verify the end discs in the
# packed mesh. The centre and tangent come from the first and last spans in body.py.
for side, door in [(-1, "door-fl"), (1, "door-fr")]:
    vertices, faces = body[door, "trim"]
    tri = vertices[faces] * [side, 1, 1]
    centre = tri.mean(1)
    area = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]) * side
    for end, tangent, least in [([.915, 1.135, -.625], [.015, .025, .030], 19.),
                                ([.836, 1.030, -.758], [-.012, -.015, -.016], 30.)]:
        axis = tangent / np.linalg.norm(tangent)
        projected = area @ axis
        cap = ((np.linalg.norm(centre - end, axis=1) < .055) & (np.abs((centre - end) @ axis) < .004)
               & (np.abs(projected) > .93 * np.linalg.norm(area, axis=1)))
        cm2 = projected[cap].sum() * 5000.
        assert cm2 > least and np.all(projected[cap] > 0.), f"{door} missing or inward mirror end, {cm2:.1f} cm²"

# Stay well within the daylight opening, avoiding the frit, seal and antenna.
x, z = np.linspace(-.42, .42, 85), np.linspace(-.16, 1.17, 134)
glass = depth(*body["body", "roof"], x, z)
assert (glass > 1.4).all(), "Missing roof glass"
blocked = np.zeros_like(glass, dtype=bool)
for (part, name), (points, faces) in body.items():
    if sheet["finishes"][name]["kind"] == "glass" or points[:, 1].max() < 1.4:
        continue
    # Include anything just below the glazing, such as a black backing
    # accidentally mirrored down the middle of a half-pane.
    blocked |= depth(points, faces, x, z) >= glass - .030
# The inner roof lining is assembled separately. Recheck the opening with
# the real cabin installed as well as the ceramic border on the body.
for _, name, points, _, faces, _ in far.rows(folder / "cabin.glb.bin"):
    if points[:, 1].max() >= 1.4:
        blocked |= depth(points, faces, x, z) >= glass - .060
print(f"VF 7 roof blocked at {blocked.sum()} / {glass.size} points")
assert not blocked.any(), "Opaque mesh across the panoramic glass"

for end in "fr":
    for side in "lr":
        part = "wheel-" + end + side
        wheel = sheet["parts"][part]
        pivot = np.array(wheel["pivot"])
        np.testing.assert_allclose(pivot, [.802 if side == "r" else -.802, .358, 1.42 if end == "r" else -1.42])
        points = body[part, "rubber"][0] - pivot
        assert abs(np.linalg.norm(points[:, 1:], axis=1).max() - wheel["radius"]) < .001
        assert np.abs(points[:, 0]).max() <= .125
        outward = 1 if side == "r" else -1
        wall = outward * points[:, 0] > .119
        assert wall.any() and (outward * rubber[part][wall, 0]).mean() > .8, f"Inverted sidewall on {part}"

# The glass must crown gently across the car. Both shoulders should
# sit below its centre. The height is an estimate, checked at 134 stations.
crown = glass[:, len(x) // 2, None] - glass[:, [2, -3]]
print(f"VF 7 roof crown at ±400 mm: {1000*crown.min():.1f} to {1000*crown.max():.1f} mm")
assert (crown > 0).all() and (crown < .015).all(), "Roof dent or excessive crown"

# Across the shallow central bonnet even the two ridges face up.
# A normal pointing sideways here throws an isolated spike in the reflection.
x_body, y_body, z_body = body["body", "paint"][0].T
bonnet = (np.abs(x_body) < .58) & (np.abs(z_body + 1.68) < .34) & (y_body > .82)
assert bonnet.any() and paint_normals[bonnet, 1].min() > .7, "Bonnet normal points sideways"

# Compare the reflected ray at each point with the mean direction of
# the two adjacent rays, one 2 mm step on either side.
def check_bend(rays, region, limit):
    expected = rays[2:] + rays[:-2]
    expected /= np.linalg.norm(expected, axis=-1, keepdims=True)
    cosine = np.sum(expected * rays[1:-1], axis=-1)
    error = np.degrees(np.arccos(np.clip(cosine, -1, 1)))
    print(f"VF 7 {region}: peak bend {error.max():.3f} degrees")
    assert np.isfinite(error).all() and error.max() < limit, f"Kink in {region} reflection"


v, triangles = body["body", "paint"]
along = np.linspace(-1.959, -1.371, 295)
across = np.linspace(-.379, .379, 380)
rays = reflected(v, triangles, paint_normals, across, along)
# At this pitch the fitted centre turns by at most 0.09 degrees.
# Thinning the centre to the same tolerance as the creases facets its highlight.
check_bend(rays, "bonnet centre lengthwise", .12)
check_bend(rays.transpose(1, 0, 2), "bonnet centre crosswise", .12)
# The sharp crosswise changes on the creases themselves are intentional.
for side in (-1, 1):
    across = np.sort(side * np.linspace(.461, .619, 80))
    rays = reflected(v, triangles, paint_normals, across, along)
    check_bend(rays, f"bonnet crease {side:+d}", .30)


# Reflected elevation should flow along the paint beside the vertical lamp.
# Look from behind the saved body at a 2 mm pitch. Test every column on
# both sides, including any abrupt reversal inside a column.
for side in (-1, 1):
    x = np.sort(side * np.linspace(.624, .678, 28))
    rays = reflected(v, triangles, paint_normals, x, np.linspace(.75, .974, 113), axis=2)
    elevation = np.degrees(np.arcsin(np.clip(rays[:, :, 1], -1, 1)))
    travel = np.sum(np.abs(np.diff(elevation, axis=0)), axis=0)
    print(f"VF 7 rear reflection {side:+d}: {travel.max():.2f} degrees")
    assert np.isfinite(travel).all() and travel.max() < 20, "Unfair reflection beside rear lamp"


# Follow each crease in side view. A flat horizontal scan would cross
# the intended sharp fold. Track rays 12 to 70 mm above it every 2 mm.
def check_door(part, side, start, intercept, slope, direction):
    points, faces = body[part, "paint"]
    y = np.linspace(.89, 1.15, 261)
    z = start + .002 * np.arange(201)
    rays = reflected(points, faces, normals_by_part[part, "paint"], y, z, axis=0, sign=side)
    angle = np.degrees(np.arctan2(rays[..., 1], side * rays[..., 0]))
    heights = intercept + slope*z[:, None] + np.arange(12, 72, 2) / 1000
    tracks = np.stack([np.interp(h, y, row) for h, row in zip(heights, angle)])
    step = direction * np.diff(tracks, axis=0)
    backward = np.maximum(-step, 0).sum(axis=0).max()
    bend = np.abs(np.diff(step, axis=0)).max() / 2
    print(f"VF 7 {part} shoulder {side:+d}: reverse {backward:.3f}, bend {bend:.3f} degrees")
    assert step.sum(axis=0).min() > 2, "Missing reflection sweep on door"
    assert backward < .4 and bend < .10, "Door reflection turns back or kinks"

    # Sweeping along the broad door below the handles reveals long facets
    # missed by the scan along the crease. Include the fore/aft component.
    height = np.linspace(.575, .84, 134)
    lower_start = -.69 if direction < 0 else .32
    lower = reflected(points, faces, normals_by_part[part, "paint"], height,
                      lower_start + .002 * np.arange(301), axis=0, sign=side)
    check_bend(lower, f"{part} lower panel {side:+d}", .03)


normals_by_part = {(part, finish): n for part, finish, _, n, _, _ in rows}
for side, door in ((-1, "door-fl"), (1, "door-fr")):
    check_door(door, side, -.62, .965, .053, -1)
    check_door("body", side, .36, 1.008, .068, 1)


# The bow should carry the highlight up the windscreen without flattening
# or turning back near the header. Compare successive 20 mm steps in plan.
glass_key = "body", "windscreen"
rays = reflected(*body[glass_key], normals_by_part[glass_key],
                 np.linspace(-.50, .50, 101), np.linspace(-1.04, -.44, 31))
turn = np.diff(np.degrees(np.arctan2(rays[..., 2], rays[..., 1])), axis=0)
spread = np.ptp(turn, axis=0).max()
print(f"VF 7 glass turn: {turn.min():.3f} to {turn.max():.3f}, spread {spread:.3f} degrees")
assert turn.min() > .10 and turn.max() < 1.05 and spread < .55, "Uneven windscreen curvature"


# Look down through the corners of the screen, header and A-pillars.
# Test the body alone so a headliner cannot hide a gap between panels.
for side in (-1, 1):
    across = np.sort(np.linspace(.50, .66, 161) * side)
    along = np.linspace(-.38, -.21, 86)
    top = np.maximum.reduce([
        depth(v, f, across, along) for (part, finish), (v, f) in body.items()
        if v[:, 1].max() > 1.31
    ])
    print(f"VF 7 header gaps {side:+d}: {(top < 1.31).sum()} / {top.size} points")
    assert (top >= 1.31).all(), "Opening between windscreen, roof and pillar"

# Locate the top of the windscreen separately in each section. Measure up
# from 3 mm before the last glass sample to 12 mm past it, across seal and
# painted lip. The old leading rail climbed 24 mm in this span.
section_x = np.linspace(-.510, .510, 205)
section_z = np.linspace(-.470, -.295, 176)
pane = depth(*body["body", "windscreen"], section_x, section_z)
joint = np.maximum.reduce([pane] + [
    depth(*body["body", key], section_x, section_z) for key in ("black", "paint", "roof")
])
last = len(section_z) - 1 - np.argmax(np.isfinite(pane[::-1]), axis=0)
assert np.all((last >= 3) & (last + 12 < len(section_z))), "Missing upper windscreen edge"
columns = np.arange(len(section_x))
lip = joint[last + np.arange(-3, 13)[:, None], columns]
rise = lip[-1] - pane[last - 3, columns]
assert np.ptp(lip, axis=0).max() < .016, "Raised lip or recessed windscreen seal"
print(f"VF 7 header rise over 15 mm: {1000*rise.min():.1f} to {1000*rise.max():.1f} mm")
assert np.isfinite(joint).all() and rise.min() > -.003 and rise.max() < .016, "Step at roof seal"

# Two leaves triangulated on the bonnet. The side silhouette alone can
# pull a ridge up through those points. Test their mirrored locations too.
for x, y, z in ((.048, .954, -1.992), (.525, .968, -1.880)):
    miss = depth(*body["body", "paint"], [-x, x], [z]) - y
    print(f"VF 7 leaf at {x} m: {1000*np.max(abs(miss)):.1f} mm")
    assert np.max(abs(miss)) < .012, "Bonnet misses measured leaf"

# Test the actual tray and liner against the right and left swept shoulders.
# Ignore the lip around the outside of the arch. That is beyond the tyre
# radius in the YZ plane even at lock.
liner = body["body", "liner"][0]
for side in (-1, 1):
    well = liner[(side * liner[:, 0] > 0) & (np.hypot(liner[:, 1] - .358, liner[:, 2] + 1.42) < .387)]
    assert len(well) > 0, "Missing front liner"
    key = "wheel-fl" if side < 0 else "wheel-fr"
    points, f = body[key, "rubber"]
    close = wheels.planted_inboard(points[np.unique(f)], sheet["parts"][key]["pivot"], 2.84, lock=.62)
    gap = close - (side * well[:, 0]).max()
    print(f"VF 7 sprung steering clearance {side:+d}: {gap * 1000:.1f} mm")
    assert gap >= .010, "Liner intersects tyre at full lock"

# Between the charge flap and the bonnet the two fitted sheets must meet.
# Inspect transverse profiles every 5 mm, across both shoulders. The
# forward tip and the split at the base of the screen are separate cuts.
for side in [-1, 1]:
    across = np.linspace(.655, .97, 316) * side
    across.sort()
    surface = depth(*body["body", "paint"], across, np.linspace(-1.50, -1.25, 51))
    steps = []
    for row in surface:
        above = np.flatnonzero(row > 1.)
        assert len(above) > 100, "Missing upper wing"
        assert np.diff(above).max() == 1, "Gap across upper wing"
        steps.append(np.max(np.abs(np.diff(row[above]))))
    print(f"VF 7 bonnet shoulder {side:+d}: {max(steps) * 1000:.1f} mm")
    assert max(steps) < .0065, "Bonnet and wing diverge"


# View the rounded corner at 45 degrees, moving a quarter millimetre
# per ray. Follow the top join as it sweeps rearward. The bonnet shut
# line farther down the wing is a separate, deliberately sharp cut.
for side in (-1, 1):
    diagonal = np.array([[side, side, 0], [-1, 1, 0], [0, 0, np.sqrt(2)]]) / np.sqrt(2)
    across = np.linspace(-.20, -.136, 257)
    along = np.linspace(-1.50, -1.25, 51)
    points, faces = body["body", "paint"]
    rays = reflected(points @ diagonal, faces, paint_normals @ diagonal, across, along)
    cosine = np.sum(rays[:, :-1] * rays[:, 1:], axis=2)
    middle = (across[1:] + across[:-1]) / 2
    join = -.146 - .145 * (along + 1.50)
    strip = np.abs(middle - join[:, None]) < .006
    turn = np.degrees(np.arccos(np.clip(cosine[strip], -1, 1))).max()
    print(f"VF 7 wing reflection {side:+d}: {turn:.2f} degrees")
    assert turn < 3, "Abrupt reflection across bonnet shoulder"


# Check that the projector is visible through each housing on axis.
y = np.arange(.51, .81, .002)
for side in [-1, 1]:
    x = np.arange(.45, .86, .002) * side
    x.sort()
    lamp = depth(*body["body", "beam"], x, y, 2, -1)
    assert np.isfinite(lamp).sum() > 200, "No beam surface"
    stop = np.full_like(lamp, -np.inf)
    for (part, name), mesh in body.items():
        if part != "body" or name == "beam" or sheet["finishes"][name]["kind"] == "glass":
            continue
        if np.min(mesh[0][:, 2]) < -1.75:
            stop = np.maximum(stop, depth(*mesh, x, y, 2, -1))
    share = np.count_nonzero(lamp > stop) / np.isfinite(lamp).sum()
    print(f"VF 7 visible projector {side:+d}: {share:.1%}")
    assert share > .80, "Blocked beam"
print("VF 7 geometry passed")
