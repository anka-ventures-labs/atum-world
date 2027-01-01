"""Finished meshes into the folder a game opens: body.glb.bin and sheet.json in ASSET. `kept` uses the shade traced last time."""
import json, os, pickle, shutil, sys
from pathlib import Path
import numpy as np
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "tools"))
from vehicles import common_cars, common_cars_glass, pack, variant
W, ASSET = Path(os.environ.get("WORK", ".")), Path(os.environ["ASSET"])
TAXI = os.environ.get("TAXI") == "1"
PAINTS = json.loads((HERE / "measured/paints.json").read_text())
r4 = lambda q: [round(float(x), 4) for x in q]


def finishes(own):
    glass = lambda p, **k: dict(kind="glass", passes=p, **k)
    trim = lambda c, r, m=0.0, **k: dict(kind="trim", pigment=c, rough=r, metal=m, **k)
    lamp = lambda c, g, r=.2: dict(kind="lamp", pigment=c, glow=g, rough=r)
    white, red, amber = "#f4f8ff", "#ff1c10", "#ff7a10"
    F = dict(paint=dict(kind="paint", rough=.42, **own), tint=glass(.16, ahead=[.45, .7]), lens=glass(.88, tint="#ffffff", lamp=True))
    F.update(trim=trim("#232426", .62, stipple=.6), black=trim("#08080a", .22), within=trim("#0a0a0b", .9), rubber=trim("#232221", .86), rim=trim("#0d0d0f", .34, .2), cutrim=trim("#b9bbbe", .26, 1.0), metal=trim("#8d8f92", .38, 1.0),
             chrome=trim("#c9ccd0", .12, 1.0), satin=trim("#9b9da0", .42, .75), mirror=trim("#f2f4f5", .02, 1.0), caliper=trim("#6b6d70", .5, .4), reflector=trim("#6a0906", .12), bowl=trim("#c6c9cd", .3, .35), smoke=trim("#232229", .10), decal=trim("#e6e6e2", .45), signal=trim("#c9742c", .45))
    F.update(drl=lamp("#c3c6ca", white), beam=lamp("#8a8d91", white), tail=lamp("#6a0a07", red), brake=lamp("#8c8a8a", red), reverse=lamp("#b9b9b8", white))
    for e, c in (("f", "#a9adb2"), ("r", "#8f8b88")):
        for s in "lr": F[f"turn-{e}{s}"] = lamp(c, amber)
    return F


if __name__ == "__main__":
    H, info = pickle.load(open(W / "body.pkl", "rb")), json.loads((W / "body.json").read_text())
    short = [.33, .165]
    plates = [dict(center=r4((0, .545, info["front"])), size=short if TAXI else [.52, .11], tilt=.0, front=True), dict(center=r4((0, .575, info["bay"])), size=short if TAXI else [.52, .11], tilt=0.0, front=False)]
    common_cars.plate_mounts(H, plates)
    TOL = dict(paint=.0002, rubber=.0016, rim=.0006, cutrim=.0003, trim=.0005, black=.0015, metal=.0008, within=.006, bowl=.0006, satin=.0004, chrome=.0005, tail=.0005, mirror=.0006)
    clear = ("paint", "black", "tint", "trim", "lens", "smoke", "mirror", "satin")
    out = W / "body.glb"
    highlights = common_cars.highlights(
        H, info["pivots"], bonnet=(-1.94, -1.405),
        pulls=((-.056, .900, .260), (.955, .982, .260)),
        panels=((-.68, .025, .55, .79), (.27, .85, .55, .79)))
    common_cars_glass.side_panes(H, highlights["held"])
    # Preserve the backing lip and the two narrow side indicators on
    # these fixed mirrors.
    held = highlights["held"]
    for finish in ("turn-fl", "turn-fr", "black"):
        bands = [v for v, *_ in H["body", finish]
                 if v[:, 1].min() > 1.04 and (abs(v[:, 0]) > .78).all()
                 and v[:, 2].min() > -.830 and v[:, 2].max() < -.60]
        if finish in held:
            bands.append(held[finish])
        held[finish] = np.vstack(bands)
    # Keep the four thin vanes and the rims of the lower turn lights.
    # A coarser face on the dark support can pass through a bright one.
    for finish in ("turn-fl", "turn-fr", "chrome", "smoke"):
        pieces = [v for v, *_ in H["body", finish]
                  if (abs(v[:, 0]) > .45).all() and (abs(v[:, 0]) < .65).all()
                  and v[:, 1].min() > .59 and v[:, 1].max() < .73 and v[:, 2].max() < -1.85]
        if finish in held:
            pieces.append(held[finish])
        held[finish] = np.vstack(pieces)
    plain = "plain" in sys.argv
    if plain:
        np.savez(W / "bake-none-open.npz", none=np.zeros(1))
    cache = "bake-none" if plain else ("bake-taxi" if TAXI else "bake")
    header = json.loads((HERE / "measured/lines.json").read_text())["screen_top"]
    common_cars.header_liner(H, highlights["held"], header)
    shade = dict(clear=["tint", "lens"], ground=[-.93, -2.2, .93, 2.15],
                 alone=["wheel-fl", "wheel-fr", "wheel-rl", "wheel-rr"], samples=int(os.environ.get("SAMPLES", 64)))
    if sys.argv[1:2] == ["variant"]:
        if not TAXI or not sys.argv[2:]:
            raise ValueError("A variant build needs a taxi and its own node names")
        shade["targets"] = variant.targets(H, sys.argv[2:], shade["clear"])
    n = pack.write(H, str(out), **highlights, error=TOL, turn={**dict.fromkeys(clear, .02), "trim": .06, "paint": .03, "rubber": .001, "within": .0005}, tone=dict(paint=.003, black=.0015, trim=.001), rounded=["rim", "rubber", "metal", "beam", "drl", "chrome", "caliper", "mirror"],
                   shade=shade, kept=plain or "kept" in sys.argv, covered=.2, tmp=str(W / cache))
    P = {}
    for e in "fr":
        for side, s in (("l", -1), ("r", 1)):
            x, y, z = info["pivots"][e]
            P[f"wheel-{e}{side}"] = dict(role="wheel", pivot=r4((s * x, y, z)), radius=round(info["tyre"] / 2, 5))
            if e == "f": P[f"hub-{e}{side}"] = dict(role="hub", pivot=r4((s * x, y, z)))
    reach = [min(float(m[0][:, 2].min()) for L in H.values() for m in L), max(float(m[0][:, 2].max()) for L in H.values() for m in L)]
    first = "Xanh SM taxi" if TAXI else next(k for k in PAINTS if k != "Xanh SM taxi")
    S = dict(version=1, id="vinfast_vfe34" + ("_taxi" if TAXI else ""), units="metres, X right, Y up, -Z forward, origin on the ground between the axles", size=[4.300, 1.768, 1.613], ends=r4((-reach[0], reach[1])), parts=P, finishes=finishes(PAINTS[first]),
             plates=plates,
             lights=dict(beam=dict(at=r4((0, .70, reach[0] - .02)), reach=26.0, low=.20), glow=dict(front=[.70, .70, -1.95], rear=[.70, 1.05, 1.95])),
             paints={k: v for k, v in PAINTS.items() if (k == "Xanh SM taxi") == TAXI}, share=6.0 if TAXI else 2.0, driver=[-.37, 1.20, .10])
    S["credit"] = "VinFast VF e34, measured from photographs and VinFast's drawings for Atum World. The name and the shape are VinFast's, github.com/anka-ventures-labs/atum-world"
    if TAXI: S["credit"] = S["credit"].replace("VinFast VF e34,", "VinFast VF e34 as a taxi,", 1)          # the game counts one line for each car
    if TAXI: S["paints"]["cyan, faded"] = {**PAINTS[first], "pigment": "#1f9ea6"}
    need = {m for _, m in H}
    assert not need - set(S["finishes"]), need - set(S["finishes"])
    S["finishes"] = {k: v for k, v in S["finishes"].items() if k in need}
    ASSET.mkdir(parents=True, exist_ok=True)
    shutil.copy(out, ASSET / "body.glb.bin")
    (ASSET / "sheet.json").write_text(json.dumps(S, indent=1))
    # Only the additional trim belongs to the taxi. The wheelbase, driver
    # and survey are on the car it inherits, just as in the variant sheet.
    source = dict(title="VinFast VF e34", author="Atum World",
                  page="https://github.com/anka-ventures-labs/atum-world", licence="the engine's own")
    recipe = dict(id=S["id"], name="VinFast VF e34, 2021 on")
    if TAXI:
        recipe["name"] += ", as a Hanoi taxi"
        recipe["base"] = "vinfast_vfe34"
        source["how"] = ("Built by recipes/cars/vinfast_vfe34, measured from the photographs "
                         "listed there. No model was bought or downloaded")
    else:
        source["how"] = ("Measured from the photographs and drawings in photographs.json. "
                         "No model was bought or downloaded")
    recipe.update(source=source, size=S["size"])
    if not TAXI:
        recipe.update(wheelbase=2.6108, driver=S["driver"])
    recipe.update(plates=S["plates"], share=S["share"], credit=S["credit"], paints=S["paints"])
    # One review copy per recipe. Keep both game folders free of survey metadata.
    data = json.dumps(recipe, indent=1, ensure_ascii=False)
    (W / (S["id"] + "-recipe.json")).write_text(data + ("\n" if TAXI else ""))
    print("total", sum(n.values()), sorted(((v, k) for k, v in n.items()), reverse=True)[:14])
