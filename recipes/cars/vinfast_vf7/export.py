"""Finished meshes into the files the game reads: body.glb.bin and the sheet. `kept` reuses the traced shade."""
from kit import *
import pickle
import shutil

from vehicles import pack

GLASS = ["windscreen", "rearscreen", "roof", "tint", "pane-l", "pane-r", "lens", "smoke"]
CURVED = ["rim", "rubber", "metal", "caliper", "beam", "drl", "reflector", "tail", "brake", "turn-fl", "turn-fr", "turn-rl", "turn-rr", "chrome", "alloy", "aero", "piano"]
r4 = lambda q: [round(float(x), 4) for x in q]

# Colours named by VinFast. `measured` in README.md says which were read from a photograph.
PAINTS = json.loads((MEASURED / "paints.json").read_text()) if (MEASURED / "paints.json").exists() else {"Neptune Grey": dict(pigment="#5f6468", metal=0.35, flake=0.5)}


def finishes():
    glass = lambda p, **k: dict(kind="glass", passes=p, **k)
    trim = lambda c, r, m=0.0, **k: dict(kind="trim", pigment=c, rough=r, metal=m, **k)
    lamp = lambda c, g, **k: dict(kind="lamp", pigment=c, glow=g, **k)
    white, red, amber = "#f4f8ff", "#ff1c10", "#ff7a10"
    first = next(iter(PAINTS.values()))
    # Keep the surveyed pigment. The gloss and transmission are estimates
    # from the g4 bonnet highlights and the front/rear contrast in g7.
    F = dict(
        paint=dict(kind="paint", rough=.34, coat_roughness=.17, gap=.22, **first),
        windscreen=glass(.75, outside_specular=.55),
        rearscreen=glass(.12, outside_specular=.43),
        roof=glass(.05, outside_specular=.46),
        tint=glass(.10, outside_specular=.42),
        lens=glass(.94, outside_specular=.27, tint="#ffffff", lamp=True),
        smoke=glass(.64, outside_specular=.40, tint="#ffffff", lamp=True),
    )
    F.update(liner=trim("#242527", 0.85), trim=trim("#27282b", 0.48, stipple=0.6), black=trim("#111214", 0.21), piano=trim("#060607", 0.10), rubber=trim("#2a2928", 0.78), rim=trim("#55575b", 0.36, 0.85), metal=trim("#8d8f92", 0.38, 1.0), chrome=trim("#c9ccd0", 0.14, 1.0), alloy=trim("#dededb", 0.25, 0.82), mirror=trim("#f2f4f5", 0.02, 1.0), caliper=trim("#3a3b3d", 0.45), reflector=trim("#6a0906", 0.12), aero=trim("#1d1e20", 0.42))
    F.update(drl=lamp("#a9adb2", white), beam=lamp("#243442", white, rough=0.10, metal=0.55), tail=lamp("#4a0504", red, rough=0.2), brake=lamp("#4a0504", red, rough=0.2), reverse=lamp("#eceef0", white))
    F.update({"turn-fl": lamp("#a9adb2", white), "turn-fr": lamp("#a9adb2", white), "turn-rl": lamp("#a6a6a6", amber, metal=0.35), "turn-rr": lamp("#a6a6a6", amber, metal=0.35)})
    for side, s in (("l", 1), ("r", -1)):
        F["pane-" + side] = glass(.74, outside_specular=.50, axis=r4([s * PANE["axis"][0], PANE["axis"][1]]), travel=round(s * PANE["travel"], 4), belt=r4(PANE["belt"]))
    return F


def parts(piv, hinge):
    P = {}
    for end in "fr":
        for side, s in (("l", -1), ("r", 1)):
            x, y, z = piv[end]
            P[f"wheel-{end}{side}"] = dict(role="wheel", pivot=r4((s * x, y, z)), radius=round(TYRE / 2, 5))
            if end == "f":
                P[f"hub-{end}{side}"] = dict(role="hub", pivot=r4((s * x, y, z)))
    for side, s in (("l", -1), ("r", 1)):
        P["door-f" + side] = dict(role="door", pivot=r4((s * hinge[0], hinge[1], hinge[2])), angle=round(s * 1.12, 3))
    return P


if __name__ == "__main__":
    kept, fast = "kept" in sys.argv, "fast" in sys.argv  # fast: no traced shade, to look at shapes
    if fast:
        np.savez(WORK / "bake-none-open.npz", none=np.zeros(1))
    H = pickle.load(open(WORK / "body.pkl", "rb"))
    info = json.loads((WORK / "body.json").read_text())
    from vehicles.common_cars import plate_mounts
    plates = [dict(center=p["center"], size=p["size"], tilt=round(float(np.radians(p["tilt"])), 3), front=p["face"] < 0) for p in info["plates"]]
    plate_mounts(H, plates)
    PANE = info["pane"]
    # Allow 0.10 mm more simplification on black trim so the door panels
    # can keep their normals within the same whole-body triangle budget.
    TOL = dict(paint=0.00015, rubber=0.0009, rim=0.0004, trim=0.0004, black=.00045, metal=0.0005, alloy=0.0003, aero=0.0004, chrome=0.0003, piano=0.00006)
    clear = ("paint", "black", "tint", "trim", "lens", "smoke", "roof", "windscreen", "rearscreen", "pane-l", "pane-r", "mirror")
    out = WORK / "body.glb"
    # Preserve bends and shading normals where a clear coat reflects long lines.
    mirrors = {m: dict(error=.00022, turn=.14) for m in ("paint", "windscreen", "roof", "rearscreen", "pane-l", "pane-r")}
    # Weight surface direction on the body, preserving smooth shading
    # across the narrow triangles left along the bonnet ridges.
    mirrors["paint"].update(turn=.28, keep_slivers=True)
    # Reflected bands on a broad, nearly flat pane show every bend.
    mirrors["roof"].update(error=.000022, turn=.56, keep_slivers=True)
    paint = np.vstack([piece[0] for piece in H["body", "paint"]])
    x, y, z = paint.T
    # Keep the sampled crown as well as the long ridges. Even in the
    # shallow centre, large triangles make the moving highlight facet.
    bonnet = (abs(x) < .648) & (z > -2.03) & (z < -1.27) & (y > .82)
    # The front door is a separate rigid part. Preserve matching paint
    # directions over the shoulder of each door when reducing the shell.
    points = np.vstack([paint] + [
        v for part in ("door-fl", "door-fr") for v, _, _ in H[part, "paint"]
    ])
    x, y, z = points.T
    front = (z > -.68) & (z < -.14)
    back = (z > .28) & (z < .87)
    line = np.where(front, .965 + .053*z, 1.008 + .068*z)
    shine = (front | back) & (abs(x) > .78) & (y > line + .003) & (y < line + .08)
    # Preserve the broad convex panels below the character lines.
    panel = (abs(x) > .79) & (y > .545) & (y < .868)
    panel &= ((z > -.721) & (z < -.075)) | ((z > .295) & (z < .946))
    # Keep the shared section across the top join under reduction with
    # baked lighting too. Its reflected highlight is narrow and steep.
    diagonal = (abs(x) - y) / np.sqrt(2)
    corner = (z > -1.53) & (z < -1.21) & (abs(x) > .72)
    corner &= abs(diagonal + .146 + .145*(z + 1.50)) < .013
    held = np.vstack([paint[bonnet], points[shine | panel | corner]])
    print("Held door vertices", (shine | panel).sum())
    pack.write(
        H, str(out), held={"paint": held}, mirrors=mirrors, error=TOL, turn=dict.fromkeys(clear, 0.02), tone={"paint": 0.003, "black": 0.0015, "trim": 0.001}, rounded=CURVED,
        shade=dict(clear=GLASS, ground=[-0.93, -2.25, 0.93, 2.2], alone=["wheel-fl", "wheel-fr", "wheel-rl", "wheel-rr"], samples=int(os.environ.get("SAMPLES", 128))), kept=kept or fast, seams=dict(paint=0.006, black=0.006), tmp=str(WORK / ("bake-none" if fast else "bake-body")),
    )  # fmt: skip
    ASSET.mkdir(parents=True, exist_ok=True)
    old = json.loads((ASSET / "sheet.json").read_text()) if (ASSET / "sheet.json").exists() else {}
    S = dict(version=1, id="vinfast_vf7", units="metres, X right, Y up, -Z forward, origin on the ground between the axles")
    S["parts"] = parts(info["pivots"], info["hinge"])
    if "steer" in old.get("parts", {}):
        S["parts"]["steer"] = old["parts"]["steer"]
    S["finishes"] = finishes()
    S["finishes"].update({k: v for k, v in old.get("finishes", {}).items() if k.startswith("in-")})
    S["paints"] = PAINTS
    if "cabin" in old:
        S["cabin"] = old["cabin"]
    S["plates"] = plates
    S["size"], S["ends"] = SPEC["size"], [round(-info["ends"][0], 3), round(info["ends"][1], 3)]
    S["lights"] = dict(own_turns=["f", "r"], beam=dict(at=[0, 0.66, -2.32], reach=26.0, low=0.21), glow=dict(front=[0.74, 0.66, -1.98], rear=[0.80, 1.045, 2.02]))
    S["driver"] = [-0.375, 1.235, 0.16]
    S["share"] = 1.0
    S["credit"] = json.loads((MEASURED.parent / "recipe.json").read_text())["credit"]
    need = {m for _, m in H}
    assert not need - set(S["finishes"]), need - set(S["finishes"])
    shutil.copy(out, str(ASSET / "body.glb.bin") + ".new")
    write_json(ASSET / "sheet.json", S)
    os.replace(str(ASSET / "body.glb.bin") + ".new", ASSET / "body.glb.bin")
