"""VF 7 parts fitted to the running gear, sheet boundaries and measured openings."""

import numpy as np
import shapely.geometry as sg
from shapely import affinity

from kit import GEAR, LAYOUT, plate, tube
from vehicles import panels, wheels
from scipy.interpolate import CubicSpline
from vehicles.shapes import displace, face, grid, oval


def platform(heap):
    """A shallow undertray between the sills, returned into the wheel housings.

    Underside and liner sections estimated. The photos constrain the visible
    lower edges, not the hidden structure, suspension travel or battery.
    """
    g = GEAR
    front, rear = g.stations.values()
    half = g.track / 2
    # At 0.54 rad steering input the inside front reaches about 0.625 rad.
    pocket = g.inner_wall(LAYOUT["steer"], .015)
    rear_wall = g.inner_wall(0, .110)
    sill = g.body_width / 2 - .100
    inner = g.arch_radius
    for end, station in g.stations.items():
        # Roll from the arch lip into the wheel well. Close the inside
        # behind the hub. The front liner is deeper to allow for steering.
        theta = np.linspace(-.225, np.pi + .225, 74)
        throat = pocket if end == "f" else rear_wall
        section = [(inner + .002, half + .089), (inner + .010, half + .071),
                   (inner + .019, half - .014), (inner + .024, throat + .060),
                   (inner + .018, throat + .022), (inner - .012, throat),
                   (.13, throat), (.01, throat)]
        rows = [np.c_[np.full_like(theta, x), g.axle_height + r * np.sin(theta),
                      station + r * np.cos(theta)] for r, x in section]
        heap.put("body", "liner", face(grid(np.stack(rows)), (half, g.axle_height, station)))
    lo, hi = front + inner + .01, rear - inner - .01
    xyz = [(sill, lo), (sill, hi), (rear_wall, hi), (rear_wall, 1.81),
           (0, 1.81), (0, -2.19), (.50, -2.10), (.66, -1.98),
           (pocket, front - inner), (pocket, lo)]
    flat = sg.Polygon(xyz)
    # Wrap the centerline in a single piece, so no seam under the car.
    floor = flat.union(affinity.scale(flat, -1, 1, origin=(0, 0)))
    heap.put("body", "liner", plate(floor, lambda p, h: np.c_[p[:, 0], .215 - np.ravel(h), p[:, 1]],
                                    .024, .003, 2), mirror=False)
    tail = sg.Polygon([(0, 1.78), (.60, 1.78), (.79, 1.88), (.70, 1.965), (.45, 2.065), (0, 2.125)])
    heap.put("body", "liner", plate(tail, lambda p, h: np.c_[p[:, 0], .225 + .055 * np.clip(
        (p[:, 1] - 1.78) / .35, 0, 1) - np.ravel(h), p[:, 1]], .025, .003, 2))


def canopy(heap, roof, hatch, channel, seam, boundary, probes, glass_limits, cut, back, cap):
    """Split the channel, hatch and center before making the panoramic opening."""
    seam = np.asarray(seam)
    rail = panels.crossing(channel, seam, reach=.05)
    zones = panels.regions([boundary.exterior.coords, rail, seam], probes)
    side, center = zones["side"], zones["center"]
    lid = panels.big(zones["lid"].intersection(hatch))
    # Round the corners on the whole car. Insetting a half leaves a strip
    # of paint in the middle. Glass extent from the Vietnamese brochure.
    left = affinity.scale(center, -1, 1, origin=(0, 0))
    z0, z1 = glass_limits
    aperture = center.union(left).intersection(sg.box(-2, z0, 2, z1))
    full = aperture.buffer(-.020).buffer(-.030).buffer(.030)
    pane = full.intersection(boundary)
    if pane.geom_type != "Polygon" or pane.is_empty or pane.bounds[0] > .0001:
        raise ValueError("The sunroof must span the center plane")
    frame = center.difference(pane)
    for section in (side, frame, lid):
        if section.intersection(pane).area > 1e-9:
            raise ValueError("Opaque roof covers glass")
    cut(roof, "body", "paint", lid, **cap)
    cut(roof, "body", "paint", side, gap=.0035)
    cut(roof, "body", "paint", frame, gap=.0035)
    cut(roof, "body", "roof", pane, gap=.0035, inset=.001, radius=.0015, depth=.005)
    # Interior black ceramic border masks the seal and the edge of the liner.
    # back() adds another 4 mm. Leave 19 mm in total after the return,
    # including where the new front rail curves into the daylight opening.
    back(roof, "body", center.difference(full.buffer(-.015)), inset=.010)
    back(roof, "body", lid.buffer(-.01), inset=.012)
    back(roof, "body", side, inset=.016)
    # A flush dark seal follows the cut. No tube across the center plane.
    # Remove only the edge on the mirror plane. Keep both endpoints
    # and sample even the straight portions before mapping to curved metal.
    edge = np.asarray(pane.exterior.coords)[:-1]
    mid = np.abs(edge[:, 0]) < 1e-6
    breaks = np.flatnonzero(mid & np.roll(mid, -1))
    if len(breaks) != 1:
        raise ValueError("Expected one center-plane edge on the half pane")
    run = np.roll(edge, -int(breaks[0]) - 1, axis=0)
    path = sg.LineString(run).segmentize(.015)
    heap.put("body", "trim", tube(roof.at(np.asarray(path.coords), -.002),
                                  oval(.0018, .0018, 8), up=(0, 1, 0), caps=False))


def projector(heap, place):
    """Black surround, metallized bezel, reflector and convex optic.

    Face and location from g4, g5 and far. All internal depths estimated.
    Positive local depth points toward the observer.
    """
    def rounded(x, y, radius):
        return sg.box(-x + radius, -y + radius, x - radius, y - radius).buffer(radius, quad_segs=10)

    def layer(material, shape, offset, thick=.004, roll=.0008):
        heap.put("body", material, plate(shape, lambda p, h: place(p, h + offset), thick, roll, 2))

    outer = rounded(.054, .0385, .025)
    lip = rounded(.049, .034, .022)
    inner = rounded(.043, .029, .019)
    layer("piano", outer.buffer(.003), -.003, .013)
    layer("chrome", outer.difference(lip), .0125, .016, .0013)
    layer("alloy", lip.difference(inner), .0095, .012)
    layer("black", inner, .0025)
    lens = sg.Point(0, 0).buffer(.024, quad_segs=16)
    layer("chrome", lens.buffer(.0023).difference(lens), .009, .006, .0005)
    heap.put("body", "beam", plate(lens, lambda p, h: place(
        p, h + .012 - 10 * np.square(p).sum(1)), .004, .001, 2, h=.003))


def fasteners(put, pockets):
    """Five recessed fasteners inside the g7 wheel casting. Sizes estimated."""
    for pocket in pockets:
        x, y = pocket.centroid.coords[0]
        nut = sg.Polygon([(x + .0095*np.cos(a), y + .0095*np.sin(a))
                          for a in np.arange(6) * np.pi / 3])
        put("metal", wheels.relief(nut, lambda p: np.full(len(p), -.014), wall=.014, step=.005))
        washer = sg.Point(x, y).buffer(.012, quad_segs=5)
        put("aero", wheels.relief(washer, lambda p: np.full(len(p), -.025), wall=.006, step=.005))


def blend(value, start, end):
    t = np.clip((value - start) / (end - start), 0, 1)
    return t*t*t*(10 + t*(6*t - 15))


# g7 tail and bumper, fitted in mm. Balance the trace residual with the
# vertical change of reflected elevation on the paint inside the lamp.
shape = CubicSpline(
    [.43, .51, .59, .66, .72, .77, .81, .84, .87, .90, .93, .96, .99, 1.02, 1.055, 1.10, 1.18, 1.26],
    np.array([0, -4, -26, -4.8, 6.9, 11.8, 13.9, 12.6, 7.2, -2.4, -15.3, -30.6, -48.4, -61.7, -45.6, -23, -2, 0]) / 1000,
    bc_type="clamped")


def rear_depth(points):
    x, y, z = points.T
    corner = blend(abs(x), .24, .60) * blend(z, 1.71, 2.13)
    panel = corner * shape(np.clip(y, shape.x[0], shape.x[-1]))
    blade = blend(abs(x), .305, .575) * blend(z, 1.69, 1.87)
    glass = .036 * blend(y, 1.12, 1.31) * blend(y, 1.51, 1.39)
    toe = .036 * blend(abs(x), .61, .85) * blend(z, 1.70, 1.92) * blend(y, .46, .33)
    return panel - blade * glass - toe


def width(points):
    """Lower front corners from g4 and far, rear from g9. Leave the arch crown alone."""
    x, y, z = points.T
    front = blend(-z, 1.60, 1.81) * blend(abs(x), .802, .918)
    lip = .015 * blend(y, .56, .38) + .016 * blend(y, .414, .295)
    rear = blend(z, 1.60, 1.86) * blend(abs(x), .802, .918)
    return -np.sign(x) * (front * lip * blend(-z, 1.97, 1.84) + .013 * rear * blend(y, .78, .55) * blend(y, .27, .49))


def door_crown(points):
    """Ease the front of the shoulder into the rising g7 handle line.

    Just above the line the two creases pull the reflection in opposite
    directions. Add up to 1.7 mm of crown, dying out before the window rail.
    """
    x, y, z = points.T
    level = y - .053*z
    height = blend(level, .970, 1.080) * blend(level, 1.14, 1.080)
    along = blend(z, -.36, -.15) * blend(z, .024, -.158)
    return .0017 * np.sign(x) * height * along


def fit_body(heap):
    """Move every adjoining piece with the paint. Leave the chassis and running gear fixed."""
    for (part, finish), pieces in heap.items():
        if part in ("door-fl", "door-fr") and finish in ("paint", "black"):
            for i, item in enumerate(pieces):
                pieces[i] = displace(item, 0, door_crown)
        if part != "body" or finish == "liner":
            continue
        for i, item in enumerate(pieces):
            x, y, z = item[0].T
            if z.max() > 1.69 and np.abs(x).max() > .24:
                item = displace(item, 2, rear_depth)
            if np.abs(z).max() > 1.60 and np.abs(x).max() > .802 and y.min() < .78:
                item = displace(item, 0, width)
            pieces[i] = item


class Shoulder:
    """One rounded section through the two survey sheets, before panel cuts.

    In the transverse plane x-y increases both going out over the bonnet
    and going down the wing. Fit x+y in these coordinates to avoid the
    near-vertical tangent beside the bonnet shut line.
    """
    def __init__(self, bonnet, wing):
        from scipy.interpolate import LinearNDInterpolator
        # Sample either side of the corner on the original fit. The only
        # traces of the large bonnet ridges are well inboard of this strip.
        z = np.linspace(-1.62, -1.16, 47)
        edge = wing.P.reshape(*wing.shape, 3)[:, -1]
        edge = edge[(edge[:, 0] > .65) & (edge[:, 2] < -.75)]
        x, y, along = edge[np.argsort(edge[:, 2])].T
        fit = lambda values: np.poly1d(np.polyfit(z + 1.4, values, 3))
        self.corner = fit(np.interp(z, along, x-y))

        def limits(sheet, end):
            x, y, along = sheet.P.T
            take = (x > .66) & (along < -.78) & (along > -1.85) & (y > .775)
            model = LinearNDInterpolator(np.c_[x-y, along][take], (x+y)[take])
            at = self.corner(z+1.4) + end
            height = model(at, z)
            slope = (model(at+.004, z) - model(at-.004, z)) / .008
            if not np.isfinite([height, slope]).all():
                raise ValueError("Missing bonnet or wing section")
            return fit(height), fit(slope)

        self.a, self.da = limits(bonnet, -.045)
        self.b, self.db = limits(wing, .055)

    @staticmethod
    def extent(z):
        return blend(z, -1.62, -1.51) * blend(z, -1.17, -1.25)

    def section(self, s, z):
        # Hermite interpolation across 100 mm of diagonal coordinate.
        t = (s + .045) / .100
        r = z + 1.4
        h = ((1-t)**2 * ((1+2*t)*self.a(r) + .100*t*self.da(r))
             + t**2 * ((3-2*t)*self.b(r) + .100*(t-1)*self.db(r)))
        d = s + self.corner(r)
        return np.stack([.5*(h+d), .5*(h-d), z], axis=-1)

    def bridge(self, strip):
        """Keep the return tucked in, but shade it like the adjoining sheets."""
        v, n, f = strip
        x, y, z = v.T
        s = x - y - self.corner(z + 1.4)
        step = .00001
        across = self.section(s+step, z) - self.section(s-step, z)
        along = self.section(s, z+step) - self.section(s, z-step)
        normal = np.cross(along, across)
        normal /= np.linalg.norm(normal, axis=1)[:, None]
        w = self.extent(z)[:, None]
        normal = (1-w)*n + w*normal
        return v, normal / np.linalg.norm(normal, axis=1)[:, None], f

    def fair(self, p):
        x, y, z = p.T
        s = x - y - self.corner(z + 1.4)
        w = self.extent(z) * blend(s, -.045, -.034) * blend(s, .055, .044)
        return p + w[:, None] * (self.section(s, z) - p)


class ShoulderSheet:
    """Adjust the sheet and its tangents together, before adding the rolled rim."""

    def __init__(self, sheet, shoulder):
        self.sheet, self.shoulder = sheet, shoulder

    def eval(self, u, v):
        return self.shoulder.fair(self.sheet.eval(u, v))

    def frame(self, u, v):
        a, b, n = self.sheet.frame(u, v)
        p = self.sheet.eval(u, v)
        corner = (p[:, 2] > -1.62) & (p[:, 2] < -1.17) & (p[:, 0] > .68)
        if corner.any():
            for tangent in (a, b):
                q = p[corner]
                d = tangent[corner] * .00001
                tangent[corner] = (self.shoulder.fair(q+d) - self.shoulder.fair(q-d)) / .00002
            normal = np.cross(a[corner], b[corner])
            normal /= np.linalg.norm(normal, axis=1)[:, None]
            n[corner] = normal * np.sign(np.sum(normal*n[corner], axis=1))[:, None]
        return a, b, n


def aerial(heap, roof, length):
    """Fin crest from the g7 silhouette intersected with the centre plane.

    Height and station near the leading foot are estimated below the visible
    edge. Taper, width, roof penetration and the end radius are estimates.
    """
    from scipy.interpolate import PchipInterpolator

    z = np.linspace(1.365, 1.575, 26)
    t = np.linspace(0, length, 100)
    line = roof.at(np.c_[np.zeros_like(t), t])
    bottom = np.interp(z, line[:, 2], line[:, 1]) - .004
    top = PchipInterpolator(
        [1.365, 1.410, 1.443, 1.460, 1.478, 1.501, 1.531, 1.561, 1.575],
        [1.543, 1.555, 1.568, 1.576, 1.584, 1.591, 1.594, 1.596, 1.596])(z)
    top = np.maximum(top, bottom + .003)
    base = PchipInterpolator([1.365, 1.40, 1.46, 1.52, 1.575],
                             [.006, .026, .033, .024, .006])(z)
    h = np.linspace(0, 1, 9)
    sections = []
    for w, low, high in zip(base, bottom, top):
        side = np.c_[w * (1 - h) + .002 * (1 - h**6), low + (high - low) * h]
        sections.append(np.vstack([side, side[-2::-1] * [-1, 1]]))
    heap.put("body", "paint", tube(np.c_[0*z, 0*z, z], np.array(sections)), mirror=False)
