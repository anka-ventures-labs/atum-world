"""Finished meshes into the files the game reads: body.glb.bin and sheet.json. The roof is white in the sheet, and `also` in a paint makes it the body's colour.
export.py [kept] [fast]: kept reuses the traced shade, fast leaves it out."""
from kit import *
from shut import join_wings
import pickle, shutil
from vehicles import pack, shapes
from vehicles.common_cars import sill_return
from vehicles.vf_series import Highlights, optics, review_recipe, side_samples
ASSET = Path(os.environ.get("ASSET", ATUM / "assets/cars/vinfast_vf3"))
r4 = lambda q: [round(float(x), 4) for x in q]
PAINTS = measured("paints")
glass = lambda p, **k: dict(kind="glass", passes=p, **k)
trim = lambda c, r, m=0., **k: dict(kind="trim", pigment=c, rough=r, metal=m, **k)
lamp = lambda c, g, **k: dict(kind="lamp", pigment=c, glow=g, rough=.2, **k)
WHITE, RED, AMBER = "#fff4e2", "#ff1c10", "#ff7a10"  # its lamps are halogen
def finishes():
    first = next(iter(PAINTS["paints"].values()))
    F = dict(paint=dict(kind="paint", **first), windscreen=glass(.72), tint=glass(.24, ahead=[.62, .60]), lens=glass(.90, tint="#ffffff", lamp=True))
    F["roof"] = dict(kind="paint", **PAINTS["roof"])
    F.update(trim=trim("#2b2c2e", .62, stipple=.7), black=trim("#070708", .20), face=trim("#070708", .20), gloss=trim("#060607", .10), grille=trim("#1a1b1d", .32), within=trim("#0b0b0c", .9), rubber=trim("#232221", .86), rim=trim("#131416", .34), cap=trim("#1b1c1e", .5), metal=trim("#8d8f92", .38, 1.), chrome=trim("#c9ccd0", .14, 1.), silver=trim("#b9bcc0", .22, .8), mirror=trim("#f2f4f5", .02, 1.))
    F.update(beam=lamp("#3a3e44", WHITE), drl=lamp("#aeb2b6", WHITE), tail=lamp("#6a0906", RED), brake=lamp("#7a0c08", RED), reverse=lamp("#c3c6c9", WHITE))
    F.update({"turn-" + e: lamp("#94552e" if e[0] == "f" else "#a05a34", AMBER) for e in ("fl", "fr", "rl", "rr")})
    return optics(F, gap=.0038)
def parts(piv):
    P = {}
    for e in "fr":
        for side, s in (("l", -1), ("r", 1)):
            x, y, z = piv[e]; P[f"wheel-{e}{side}"] = dict(role="wheel", pivot=r4((s * x, y, z)), radius=round(TYRE / 2, 5))
    for side, s in (("l", -1), ("r", 1)): P["door-f" + side] = dict(role="door", pivot=r4((s * .755, .60, -.575)), angle=round(s * 1.12, 3))
    return P
CURVED = ["rim", "rubber", "metal", "beam", "drl", "tail", "brake", "turn-fl", "turn-fr", "turn-rl", "turn-rr", "cap", "reverse", "silver"]
if __name__ == "__main__":
    kept, fast = "kept" in sys.argv, "fast" in sys.argv
    if fast: np.savez(WORK / "bake-none-open.npz", none=np.zeros(1))
    H = pickle.load(open(WORK / "body.pkl", "rb")); info = json.loads((WORK / "body.json").read_text())
    tol = dict(paint=.00025, roof=.00025, rubber=.0008, rim=.0005, trim=.0005, black=.0006, within=.003, metal=.0006, face=.0004, chrome=.0004, gloss=.0004, tint=.0005, windscreen=.0004, lens=.0006, tail=.0004, brake=.0004, silver=.0004, cap=.0005, grille=.0001)
    keep_paint = Highlights(bonnet=(.737, .97, -1.51, -.83),
                            doors=(.709, .425, 1.065, -.57, .575))
    wing = (.690, .820, 1.026, -1.30, -.67)
    mirrors = dict(
        paint=dict(error=.00034, turn=.06, fold=8, keep_slivers=True),
        roof=dict(error=.00028, turn=.09, keep_slivers=True),
        windscreen=dict(error=.000032, turn=.40, keep_slivers=True),
        tint=dict(error=.00015, turn=.20, keep_slivers=True),
    )
    # Keep both sides of the roll and its backing together as the
    # bonnet turns down towards the grille.
    formed = join_wings(H)
    held = keep_paint.held(H, wing=wing)
    held["paint"] = np.vstack([held["paint"], formed["paint"]])
    held["black"] = formed["black"]
    # The black rim turns sharply into the rising painted fin. Keep its
    # rolled edge so its normals cannot spread into the flat surround.
    fin = (.54, 1.095, 1.335, .925, 1.275)
    held["gloss"] = np.vstack([v[side_samples(v, fin)] for v, *_ in H["body", "gloss"]])
    # The flat rear strip used to inherit the directions of its rolled
    # borders. Keep its polished face and mend the corners along the roll.
    v, n, _, _ = pack.join(H["body", "chrome"])
    held["chrome"] = v[(v[:, 2] > 1.05) & (n[:, 2] > .8)]
    # The sill rises beside the back wheel while the undertray stays level.
    returns = shapes.both(sill_return([
        (-.62, .7345, .2325, .749, .261),
        ( .62, .7345, .2325, .749, .261),
    ]))
    H["body", "within"].append(returns)
    held["within"] = np.vstack([returns[0], formed["within"]])
    turn = dict.fromkeys(("paint", "roof", "gloss", "tint", "windscreen", "black", "face"), .02)
    turn["chrome"] = .08
    count = pack.write(H, str(WORK / "body.glb"), held=held, mirrors=mirrors, error=tol, turn=turn, tone=dict(paint=.003, roof=.003, black=.0015, trim=.001), rounded=CURVED,
        shade=dict(clear=["windscreen", "tint", "lens"], ground=[-.80, -1.6, .80, 1.6], alone=["wheel-fl", "wheel-fr", "wheel-rl", "wheel-rr"], samples=int(os.environ.get("SAMPLES", 96))), kept=kept or fast, tmp=str(WORK / ("bake-none" if fast else "bake-body")), covered=.02)
    c = {}
    for n, k in count.items(): c[n.split("_")[1]] = c.get(n.split("_")[1], 0) + k
    print(c); V = np.concatenate([m[0] for ms in H.values() for m in ms]); W = np.concatenate([m[0] for (p, f), ms in H.items() for m in ms if f != "mirror" and not (p.startswith("door") and f == "trim")])
    S = dict(version=1, id="vinfast_vf3", units="metres, X right, Y up, -Z forward, origin on the ground between the axles")
    S["size"], S["ends"] = [round(float(np.ptp(V[:, 2])), 3), round(float(np.ptp(W[:, 0])), 3), round(float(V[:, 1].max()), 3)], [round(float(-V[:, 2].min()), 3), round(float(V[:, 2].max()), 3)]
    S["parts"], S["finishes"] = parts(info["pivots"]), None
    # The upper bumper lip must also clear the taller replacement plate.
    S["plates"] = [
        dict(center=[0, .468, round(float(info["front"]) - .006, 3)], size=[.52, .11], tilt=.07, front=True),
        dict(center=[0, .507, round(float(info["rear"]) + .004, 3)], size=[.33, .165], tilt=0., front=False),
    ]
    S["lights"] = dict(own_turns=["f"], day=False, beam=dict(at=[0, .86, -1.62], reach=24., low=.21), glow=dict(front=[.60, .88, -1.52], rear=[.62, .90, 1.52]))
    S["driver"] = [-.31, 1.255, .13]
    SOURCE = dict(title="VinFast VF 3, measured in photographs", author="Atum World", page="https://github.com/anka-ventures-labs/atum-world/tree/main/recipes/cars/vinfast_vf3")
    S["credit"] = f"{SOURCE['title']}, by {SOURCE['author']}, {SOURCE['page'][8:]}. Not made or endorsed by VinFast"
    S["finishes"], S["paints"], S["share"] = finishes(), PAINTS["paints"], PAINTS["share"]
    ASSET.mkdir(parents=True, exist_ok=True); data = (WORK / "body.glb").read_bytes()
    (ASSET / "body.glb.bin.new").write_bytes(data); (ASSET / "sheet.json.new").write_text(json.dumps(S, indent=1)); os.replace(ASSET / "body.glb.bin.new", ASSET / "body.glb.bin"); os.replace(ASSET / "sheet.json.new", ASSET / "sheet.json")
    # What the tests hold a car without a cabin to: the published size, the paints, whom to credit.
    known = dict(id=S["id"], name="VinFast VF 3, 2024 on", source=SOURCE, credit=S["credit"], size=[3.190, 1.679, 1.622], wheelbase=2.075, paints=S["paints"], share=S["share"])
    review_recipe(HERE, WORK, known)
    print(ASSET, S["size"], S["ends"], sum(count.values()), "triangles", round(len(data) / 1e6, 2), "MB")
