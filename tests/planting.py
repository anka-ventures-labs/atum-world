"""Plants and shores on invented data: python3 tests/planting.py FOLDER

Leaves are drawn here, the plants and lakes exist nowhere. What is checked is what is true of a plant and of a shore, not how the tool
makes them: size as asked, no corner under the ground, the same bytes twice, a tenth of the triangles a street away, twigs that hang on
boughs; shores that close without a slit, never rise above the land, and water that is nowhere deeper at the edge than in the middle.
"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np
import shapely
from shapely.geometry import Point, Polygon

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from tools.lagoon import shores  # noqa: E402
from tools.planting import draw, grow, scanned  # noqa: E402


def scan(folder):
    """Three invented leaves on one sheet."""
    at = folder / "Leaf"
    at.mkdir(parents=True, exist_ok=True)
    colour, opacity = np.full((300, 600, 3), (30, 90, 60), np.uint8), np.zeros((300, 600), np.uint8)
    for k in range(3):
        cv2.ellipse(opacity, (100 + 200 * k, 150), (45 + 8 * k, 120), 0, 0, 360, 255, -1)
        cv2.line(colour, (100 + 200 * k, 40), (100 + 200 * k, 260), (90, 160, 120), 4)
    cv2.imwrite(str(at / "Leaf_Color.png"), colour)
    cv2.imwrite(str(at / "Leaf_Opacity.png"), opacity)
    at = folder / "rough_bark"
    at.mkdir(exist_ok=True)
    cv2.imwrite(str(at / "rough_bark_diff.jpg"), np.random.default_rng(2).integers(40, 160, (64, 64, 3), np.uint8))
    cv2.imwrite(str(at / "rough_bark_nor_gl.jpg"), np.full((64, 64, 3), (255, 128, 128), np.uint8))
    return folder


LEAF = {"scan": "Leaf", "tone": [0.3, 0.4, 0.15]}
PLANTS = {
    "round": {"form": "tree", "height": 6.0, "reach": 2.0, "clear": 1.8, "bole": 0.08, "twig": 0.6, "boughs": 7, "leaf": LEAF, "bark": "rough", "bark_scan": {"scan": "rough_bark", "metres": 1.4, "size": 64}, "seeds": [1, 9]},
    "storeys": {"form": "tree", "height": 9.0, "reach": 3.1, "clear": 2.5, "bole": 0.1, "twig": 0.7, "tiers": {"storeys": 5, "boughs": 4, "profile": [[0, 1], [1, 0.3]]}, "leaf": LEAF, "bark": "bark", "seeds": [4]},
    "pointed": {"form": "tree", "height": 30.0, "reach": 4.0, "clear": 10.0, "bole": 0.4, "twig": 1.5, "tiers": {"storeys": 14, "boughs": 4, "tip": 0.4, "profile": [[0, 0.6], [0.3, 1], [1, 0.1]]}, "leaf": LEAF, "bark": "bark", "seeds": [5]},
    "feather": {"form": "palm", "height": 5.0, "reach": 3.0, "lean": 0.1, "stem": [[0, 0.2], [1, 0.1]], "nuts": 3, "leaf": LEAF, "bark": "bark", "seeds": [2],
                "fronds": {"kind": "feather", "count": 12, "length": 2.8, "angle": [80, -20], "droop": 1.0, "stalk": 0.2, "pairs": 20, "leaflet": 0.5, "blade": 0.05}},
    "fan": {"form": "palm", "height": 3.0, "reach": 2.2, "stem": [[0, 0.2], [1, 0.12]], "leaf": LEAF, "bark": "bark", "seeds": [3],
            "fronds": {"kind": "fan", "count": 14, "length": 1.1, "angle": [80, -30], "droop": 0.4, "blade_length": 0.8, "blades": 20, "stalk": 0.1, "leaflet": 1, "blade": 0.03}},
    "parted": {"form": "palm", "height": 3.0, "vary": 0.06, "crook": 0.03, "reach": 2.4, "stem": [[0, 0.2], [1, 0.12]], "leaf": LEAF, "bark": "bark", "seeds": [3, 5],
               "fronds": {"kind": "fan", "parts": 10, "old": 0.7, "old_tone": [0.3, 0.3, 0.1], "count": 14, "length": 1.1, "angle": [80, -80], "droop": 0.4, "blade_length": 0.8, "blades": 20, "joined": 0.3, "stalk": 0.1, "leaflet": 1, "blade": 0.03}},
    "skirted": {"form": "palm", "height": 9.0, "reach": 1.8, "stem": [[0, 0.3], [1, 0.15]], "leaf": LEAF, "bark": "bark", "seeds": [6], "skirt": {"count": 16, "length": 1.6, "tone": [0.5, 0.36, 0.2]},
                "fronds": {"kind": "fan", "count": 14, "length": 1.0, "angle": [80, -30], "droop": 0.4, "blade_length": 0.8, "blades": 20, "stalk": 0.1, "leaflet": 1, "blade": 0.03}},
    "ball": {"form": "bush", "height": 1.0, "reach": 0.5, "bole": 0.02, "twig": 0.25, "twigs": 90, "leaf": LEAF, "bark": "bark", "seeds": [1]},
    "row": {"form": "hedge", "height": 0.8, "reach": 0.25, "bole": 0, "twig": 0.2, "twigs": 40, "leaf": LEAF, "bark": "bark", "seeds": [1]},
}


def model(folder, name, leaves, along, bend):
    """An invented plant as Poly Haven would give it: leaves of 2 x 12 panes that rise and bend, all with one picture that lies along u or v."""
    at = folder / name
    (at / "textures").mkdir(parents=True, exist_ok=True)
    s, t = np.meshgrid(np.linspace(0, 1, 13), np.linspace(-0.5, 0.5, 3), indexing="ij")
    p, uv, faces = [], [], []
    for k in range(leaves):
        a = 2 * np.pi * k / leaves
        out, side = np.array([np.cos(a), 0, np.sin(a)]), np.array([-np.sin(a), 0, np.cos(a)])
        far, up = 0.5 * s, bend * np.sin(s * 2.2)
        faces += [[k * 39 + i for i in pane] for r in range(12) for c in (0, 1) for pane in ((r * 3 + c, r * 3 + c + 1, r * 3 + c + 4), (r * 3 + c, r * 3 + c + 4, r * 3 + c + 3))]
        p.append((far.ravel()[:, None] * out + up.ravel()[:, None] * [0, 1, 0] + (0.12 * t * (1 - 0.8 * s)).ravel()[:, None] * side))
        uv.append(np.column_stack([0.3 + 0.2 * (t.ravel() + 0.5), 0.9 - 0.8 * s.ravel()])[:, ::1 if along == "v" else -1])
    p, uv, faces = np.concatenate(p).astype("<f4"), np.concatenate(uv).astype("<f4"), np.array(faces, "<u2")
    n = np.tile(np.float32([0, 1, 0]), (len(p), 1))
    body = b"".join(v.tobytes() for v in (p, n, uv, faces))
    views, at_ = [], 0
    for v in (p, n, uv, faces):
        views.append({"buffer": 0, "byteOffset": at_, "byteLength": v.nbytes})
        at_ += v.nbytes
    rows = [{"bufferView": i, "componentType": 5123 if i == 3 else 5126, "count": v.size if i == 3 else len(v), "type": kind} for i, (v, kind) in enumerate(((p, "VEC3"), (n, "VEC3"), (uv, "VEC2"), (faces, "SCALAR")))]
    (at / f"{name}.bin").write_bytes(body)
    (at / f"{name}.gltf").write_text(json.dumps({"asset": {"version": "2.0"}, "buffers": [{"uri": f"{name}.bin", "byteLength": len(body)}], "bufferViews": views, "accessors": rows,
                                                 "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}]}))
    colour, alpha = np.full((256, 256, 3), (40, 120, 60), np.uint8), np.zeros((256, 256), np.uint8)
    cv2.ellipse(alpha, (102, 128), (22, 100), 0, 0, 360, 255, -1)
    # A hair on the scanner.
    cv2.line(alpha, (180, 40), (240, 44), 255, 1)
    if along == "u": alpha = alpha.T
    cv2.imwrite(str(at / f"textures/{name}_diff_1k.png"), colour)
    cv2.imwrite(str(at / f"textures/{name}_alpha_1k.png"), alpha)


def low(folder):
    """Plants that came as models, one with many narrow leaves and one with few that stand up: the same plant farther off, and in its picture."""
    leaves, sheets = folder / "models", {}
    for name, many, along, bend in (("many", 16, "v", 0.2), ("few", 5, "u", 0.6)):
        model(leaves, name, many, along, bend)
        sheets[name] = {"form": "scanned", "model": name, "height": 0.8, "seeds": [0]}
    (folder / "low.json").write_text(json.dumps({"plants": sheets}))
    grow.main(folder / "low.json", leaves, folder / "low")
    book = json.loads((folder / "low/planting.json").read_text())
    seen = cv2.imread(str(folder / "low/far.bin"), cv2.IMREAD_UNCHANGED)
    for name, many in (("many", 16), ("few", 5)):
        row = book["plants"][name]["variants"][0]
        assert row["triangles"] == [many * 48, many * 12] and row["height"] == 0.8, (name, row)
        plant = grow.MAKE["scanned"]({**sheets[name], "model": str(leaves / name / f"{name}.gltf")}, 0)
        near, mid = (part["leaf"].arrays() for part in (plant.near, plant.mid))
        assert abs(near[0][:, 1].max() - 0.8) < 1e-6 and near[1][:, 1].min() > 0, (name, "is not as high as asked, or lit from below")
        # Each corner farther off lies on the leaf it stands for, with the same spot of the picture on it.
        for p, uv in zip(mid[0], mid[2]):
            d = np.linalg.norm(near[0] - p, axis=1)
            k = d.argmin()
            assert d[k] < 0.05 and np.abs(near[2][np.flatnonzero(d < d[k] + 0.02)] - uv).sum(1).min() < 0.12, (name, "another leaf farther off", d[k])
        page = scanned.page({**sheets[name], "model": str(leaves / name / f"{name}.gltf")})
        solid = page[..., 3] > 0.3
        assert abs(solid.mean() - np.pi * 22 * 100 / 256 ** 2) < 0.01 and not (solid[900:] if name == "few" else solid[:, 700:]).any(), (name, "the hair is a leaf")
        # From above it covers no more than its leaves do.
        cell, k = book["far"]["cell"], row["far"]
        top = seen[k // 2 * cell:k // 2 * cell + cell, k % 2 * 3 * cell + 2 * cell:k % 2 * 3 * cell + 3 * cell, 3] > 128
        side = row["side"]
        assert 0.1 < top.mean() * side ** 2 / (many * 0.5 * 0.12 * 0.6 * (row["reach"] / 0.5) ** 2) < 1.6, (name, "is smeared", top.mean())
    # What would be read wrongly is refused.
    at = leaves / "few/few.gltf"
    sheet = json.loads(at.read_text())
    strip = {**sheet, "meshes": [{"primitives": [{**sheet["meshes"][0]["primitives"][0], "mode": 5}]}]}
    for wrong in ({**sheet, "nodes": [{"mesh": 0, "scale": [2, 2, 2]}]}, strip):
        (leaves / "few/wrong.gltf").write_text(json.dumps(wrong))
        try: scanned.read(leaves / "few/wrong.gltf")
        except SystemExit: pass
        else: raise AssertionError("a model that is stretched, or a strip of triangles, is taken for what it is not")
    assert len(scanned.read(at)) == 1
    # A pane on its edge crosses itself. It is thin, whatever a picture laid on it would do.
    canvas = draw.Canvas(64, 64)
    canvas.quad(np.ones((64, 64, 4), np.float32), [[10, 10], [50, 12], [12, 11], [48, 13]])
    assert (canvas.picture()[..., 3] > 0.1).mean() < 0.01, "a pane that crosses itself fills the picture"


def uvs(file):
    """The layouts of the leaves in a plant, near and farther off."""
    raw = file.read_bytes()
    long = int.from_bytes(raw[12:16], "little")
    doc, body, out = json.loads(raw[20:20 + long]), raw[28 + long:], []
    for mesh in doc["meshes"]:
        for part in mesh["primitives"]:
            if doc["materials"][part["material"]]["name"] != "leaf": continue
            row = doc["accessors"][part["attributes"]["TEXCOORD_0"]]
            view = doc["bufferViews"][row["bufferView"]]
            kind = {5126: "<f4", 5123: "<u2", 5131: "<f2"}[row["componentType"]]
            out.append(np.frombuffer(body, kind, row["count"] * 2, view["byteOffset"]).reshape(-1, 2) / (65535 if kind == "<u2" else 1))
    return out


def plants(folder):
    sheet = folder / "plants.json"
    sheet.write_text(json.dumps({"plants": PLANTS}))
    leaves = scan(folder / "leaves")
    grow.main(sheet, leaves, folder / "plants")
    grow.main(sheet, leaves, folder / "again", ["storeys", "feather"])
    book = json.loads((folder / "plants/planting.json").read_text())
    for one in (folder / "again").iterdir():
        if one.name.split(".")[0] not in ("far", "far_n", "planting"): assert one.read_bytes() == (folder / "plants" / one.name).read_bytes(), f"{one.name} differs from run to run"
    # All leaves in one picture: every corner wears what it wore, in the part that its kind has there.
    names = ["row", "ball", "fan", "round", "feather"]
    sheet.write_text(json.dumps({"together": {"size": 1536}, "plants": {n: PLANTS[n] for n in names}}))
    grow.main(sheet, leaves, folder / "together")
    one, whole = json.loads((folder / "together/planting.json").read_text()), cv2.imread(str(folder / "together/leaves.bin"), cv2.IMREAD_UNCHANGED)
    assert whole.shape == (1536, 1536, 4) and not list((folder / "together").glob("*.leaf.bin")) and {p["leaf"] for p in one["plants"].values()} == {"leaves.bin"}
    assert len({tuple(p["cell"]) for p in one["plants"].values()}) == len(names) and len(one["plants"]["row"]["mean"]) == 3
    for name in names:
        u, v, size = one["plants"][name]["cell"]
        own = cv2.imread(str(folder / f"plants/{name}.leaf.bin"), cv2.IMREAD_UNCHANGED)[..., 3].astype(float)
        got = whole[round(v * 1536):round((v + size) * 1536), round(u * 1536):round((u + size) * 1536), 3].astype(float)
        assert abs(own.mean() - got.mean()) < 4 and np.abs(cv2.resize(own, got.shape[::-1], interpolation=cv2.INTER_AREA) - got).mean() < 6, (name, "wears another's leaves")
        for file in (f"{name}_0.glb.bin",):
            a, b = (uvs(folder / at / file) for at in ("plants", "together"))
            assert all(np.abs(np.clip(p, 0, 1) * size + (u, v) - q).max() < 2e-4 for p, q in zip(a, b)), (name, "its corners lie elsewhere")
    # One kind in two shapes, each with its own seed.
    sheet.write_text(json.dumps({"plants": {"ball": {**PLANTS["ball"], "seeds": [1, 2], "shapes": [{}, {"reach": PLANTS["ball"]["reach"] * 1.7}]}}}))
    grow.main(sheet, leaves, folder / "shaped")
    slim, broad = json.loads((folder / "shaped/planting.json").read_text())["plants"]["ball"]["variants"]
    assert abs(broad["reach"] / slim["reach"] - 1.7) < 0.01 and broad["far"] != slim["far"], (slim, broad)
    # Different seeds put the highest twig at different heights. Compare each to its own mesh.
    for k, variant in enumerate((slim, broad)):
        shrub = grow.MAKE["bush"]({**PLANTS["ball"], "reach": PLANTS["ball"]["reach"] * (1.7 if k else 1)}, k + 1)
        top = max(part.arrays()[0][:, 1].max() for part in shrub.near.values() if part.count)
        assert abs(variant["height"] - top) < 0.006, (variant, top)
    assert book["plants"]["round"]["bark_scan"] == ["rough.bark.bin", 1.4] and cv2.imread(str(folder / "plants/rough.bark.bin")).shape == (64, 64, 3) and "bark_scan" not in book["plants"]["ball"]
    # From afar light passes leaves and not stems, and only leaves get the tone of their tree.
    seen, faced = (cv2.imread(str(folder / f"plants/{n}.bin"), cv2.IMREAD_UNCHANGED) for n in ("far", "far_n"))
    cell, across = book["far"]["cell"], book["far"]["across"]
    k = book["plants"]["storeys"]["variants"][0]["far"]
    y, x = k // across * cell, k % across * 3 * cell
    part = lambda im, a, b: im[y + int(a * cell):y + int(b * cell), x + cell // 2 - 1:x + cell // 2 + 1]
    clear = PLANTS["storeys"]["clear"] / book["plants"]["storeys"]["variants"][0]["side"]
    assert abs(part(faced, 1 - clear * 0.6, 1 - clear * 0.3)[..., 3].mean() - 128) < 12, "the stem is taken for a leaf"
    solid = seen[y:y + cell // 2, x:x + cell, 3] > 200
    assert faced[y:y + cell // 2, x:x + cell, 3][solid].mean() > 200, "the crown is taken for wood"
    for name, row in PLANTS.items():
        for k, seed in enumerate(row["seeds"]):
            plant = grow.MAKE[row["form"]](row, seed)
            tris = book["plants"][name]["variants"][k]["triangles"]
            top = max(m.arrays()[0][:, 1].max() for m in plant.near.values() if m.count)
            assert abs(book["plants"][name]["variants"][k]["height"] - top) < 0.006, (name, "the book tells another height than the mesh has", book["plants"][name]["variants"][k]["height"], top)
            assert tris[0] > 4 * tris[1] or row["form"] == "palm" and tris[0] > 2 * tris[1], (name, tris)
            for part in (plant.near, plant.mid):
                p = np.concatenate([m.arrays()[0] for m in part.values() if m.count])
                far = np.linalg.norm(p[:, [0, 2]], axis=1).max()
                if row["form"] == "tree": assert row["height"] * 0.85 < p[:, 1].max() < row["height"] * 1.12, (name, p[:, 1].max())
                if row["form"] in ("tree", "bush"): assert row["reach"] * 0.8 < far < row["reach"] + row["twig"] * 1.6, (name, far)
                if row["form"] == "palm": assert p[:, 1].max() > row["height"] and far < row["fronds"]["length"] * 1.25 + 0.6 + row["height"] * 0.1, (name, far)
                assert p[:, 1].min() > -0.35, (name, "grows into the ground", p[:, 1].min())
                for m in part.values():
                    if not m.count: continue
                    at, normal, uv, _, t = m.arrays()
                    assert t.max() < len(at) and np.isfinite(at).all() and np.allclose(np.linalg.norm(normal, axis=1), 1, atol=1e-6)
            # A fan in parts is one leaf to the end of what is joined, and sky shows between them beyond that.
            if "parts" in row.get("fronds", {}):
                at, _, _, _, t = plant.near[grow.LEAF].arrays()
                many, rows = row["fronds"]["parts"], 7
                leaf = at[-many * rows:].reshape(many, rows, 3)
                assert np.allclose(leaf[1:, 1], leaf[:-1, 2]) and np.allclose(leaf[:, 0], leaf[0, 0]), (name, "a leaf falls apart")
                assert np.linalg.norm(leaf[1:, 5] - leaf[:-1, 6], axis=1).max() > 0.03, (name, "no sky between the parts")
            # A twig that hangs in the air is what an eye finds first.
            if row["form"] == "tree":
                wood = np.concatenate([line for line, _ in plant.wood])
                feet = np.array([(q[0][2] + q[0][3]) / 2 for q in plant.quads])
                gap = np.sqrt(((feet[:, None] - wood[None]) ** 2).sum(-1)).min(1)
                assert gap.max() < 1.0, (name, "a twig hangs", gap.max())
    # From a street away a feather leaf still has air between its leaflets: the simple crown covers about what the near one does, and no picture of a whole leaf lies on a pane.
    palm, cover = grow.MAKE["palm"](PLANTS["feather"], 2), []
    for part in (palm.near, palm.mid):
        p, uv, t = part["leaf"].arrays()[0], np.concatenate(part["leaf"].uv), np.asarray(part["leaf"].arrays()[-1]).reshape(-1, 3)
        sheet = np.zeros((900, 900), np.uint8)
        for one in np.column_stack([p[:, 0] * 100 + 450, 850 - p[:, 1] * 100])[t]: cv2.fillConvexPoly(sheet, one.round().astype(np.int32), 1)
        cover.append(sheet.mean())
        assert uv[:, 1].min() > 0.5, "a leaf of a palm is a pane"
    assert 0.6 < cover[1] / cover[0] < 1.15, cover
    # Of palms in a row none is as high or as straight as the next, and their feet stay where they were set.
    stems = [grow.MAKE["palm"](PLANTS["parted"], seed).wood[0][0] for seed in PLANTS["parted"]["seeds"]]
    assert abs(stems[0][-1, 1] - stems[1][-1, 1]) > 0.01 and all(np.allclose(s[0], 0) and 0.005 < np.abs(s[1:-1, [0, 2]]).max() < 0.4 for s in stems), "palms like posts"
    # With a tip the top is a point and not a plate, and below the first bough is nothing but stem.
    wide = {}
    for tip in (0.4, None):
        row = {**PLANTS["pointed"], "tiers": {k: v for k, v in PLANTS["pointed"]["tiers"].items() if k != "tip" or tip}}
        p = np.concatenate([q[0] for q in grow.MAKE["tree"](row, 5).quads])
        top = p[p[:, 1] > p[:, 1].max() - 0.8][:, [0, 2]]
        wide[tip] = np.linalg.norm(top - top.mean(0), axis=1).max()
        assert p[:, 1].min() > 8.0, ("leaves below the crown", p[:, 1].min())
    assert wide[0.4] < 0.6 * wide[None], ("the top is as broad as without a tip", wide)
    # Dead fans hang round the stem below the crown as far as the sheet says and no farther, and only they are brown. Without the word there are none.
    row = PLANTS["skirted"]
    bare = {k: v for k, v in row.items() if k != "skirt"}
    down = [min(q[0][:, 1].min() for q in grow.MAKE["palm"](one, 6).quads) for one in (row, bare)]
    assert down[1] - down[0] > 0.6 and row["height"] - row["skirt"]["length"] - 1.8 < down[0] < row["height"] - row["skirt"]["length"], ("the skirt hangs elsewhere", down)
    page = cv2.imread(str(folder / "plants/skirted.leaf.bin"), cv2.IMREAD_UNCHANGED)[..., [2, 1, 0, 3]].astype(float)
    def mean(spot):
        u, v, r = (round(1024 * k) for k in spot)
        part = page[v - r:v + r, u - r:u + r].reshape(-1, 4)
        return part[part[:, 3] > 200][:, :3].mean(0)
    green, dead = mean(grow.GREEN), mean(grow.DEAD)
    assert green[1] > green[0] * 1.1 and dead[0] > dead[1] * 1.15, ("a dead fan is green, or a green one brown", green, dead)
    try: grow.MAKE["palm"]({**PLANTS["feather"], "skirt": row["skirt"]}, 1)
    except SystemExit as no: assert "fans" in str(no)
    else: raise AssertionError("a feather palm wears a skirt of fans")
    # Of a tall tree with a high crown no bough is so short that it is a tuft on the bare stem.
    gum = {"form": "tree", "height": 20.0, "reach": 5.6, "clear": 5.0, "bole": 0.42, "twig": 1.5, "boughs": 13, "steep": [0.7, 1.1, 2.0], "leaf": LEAF, "bark": "bark"}
    for seed in (1, 2, 3):
        plant = grow.MAKE["tree"](gum, seed)
        boughs = [np.linalg.norm(np.diff(line, axis=0), axis=1).sum() for line, _ in plant.wood[1:]]
        assert len(boughs) > 5 and min(boughs) > gum["twig"] * 0.8, ("a tuft on the stem", seed, np.sort(boughs)[:4])
    return sum(len(r["seeds"]) for r in PLANTS.values())


KINDS = {
    "deep": {"level": -0.2, "soft": 5, "depth": 3.0, "reach": 10, "shelf": [[0, 0.1], [1.5, 0.0], [3, -0.4], [6, -0.9]]},
    "ditch": {"level": -0.8, "depth": 1.0, "reach": 4, "shelf": [[0, 0.0], [0.5, -0.1], [3, -1.1]]},
    "ledge": {"level": -0.2, "soft": 5, "depth": 3.2, "reach": 10, "shelf": [[0, 0.1], [1.5, 0.0], [3, -0.4], [7, -0.7], [9, -2.5]]},
}


def lakes(folder):
    bay = Polygon([(0, 0), (60, 0), (60, 25), (30, 25), (30, 60), (0, 60)], [[(8, 8), (8, 14), (15, 14), (15, 8)]])
    turned = shapely.affinity.rotate(shapely.affinity.scale(bay, -1, 1, origin=(0, 0)), 17, origin=(0, 0))
    ditch = shapely.LineString([(100, 0), (130, 20), (170, 22)]).buffer(1.6)
    for made, kind, top in ((bay, "deep", 0.1), (turned, "deep", 0.1), (bay, "ledge", 0.1), (ditch, "ditch", 0.0)):
        path = folder / "shores.glb.bin"
        shores(path, [(made, kind, lambda x, z, top=top: np.full(len(np.atleast_1d(x)), top))], KINDS)
        parts = opened(path)
        sand, water = parts[kind + " shore"], parts[kind]
        for at, _, tri in (sand, water):
            t = at[tri]
            up = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])[:, 1]
            assert (up > -1e-4).all(), (kind, "a face looks down")
        flat = lambda part: shapely.union_all([Polygon(t[:, [0, 2]]).buffer(1e-4) for t in part[0][part[2]]])
        level = KINDS[kind]["level"]
        assert sand[0][:, 1].max() <= top + 1e-6, "the shore rises above the land"
        both = flat(sand).union(flat(water))
        assert made.difference(both).area < 0.02 * made.length / 10, (kind, "a slit", made.difference(both).area)
        assert flat(water).difference(made.buffer(0.02)).area < 1e-3, "water on dry land"
        # At the water's outer edge the ground stands above it, so that no rim hangs in the air.
        rim = shapely.boundary(flat(water))
        for d in np.linspace(0, rim.length, 60, endpoint=False):
            p = rim.interpolate(d)
            assert height(sand, p.x, p.y) > level - 1e-3, ("the water ends in the air", kind, p.x, p.y, height(sand, p.x, p.y))
        depth, off = water[1][:, 1], water[1][:, 0]
        assert depth[off < 0.02].max() < 0.35 and depth.max() <= KINDS[kind]["depth"] + 0.05 and depth[off > 8].min(initial=9) > depth[off < 1].min()
        if kind == "ledge":
            # Its shelf is shallow to the edge and deep two metres on, although the bend lies between two rings.
            shallow, deep = depth[off < 4.8], depth[off > 6.7]
            assert 0.4 < shallow.max() < 0.6 and deep.min() > 2.0, ("the shelf has no edge", shallow.max(), deep.min())
    return 3


def height(part, x, z):
    """How high a surface is there, or minus infinity beside it."""
    t = part[0][part[2]]
    a, b, c = t[:, 0], t[:, 1], t[:, 2]
    d = (b[:, 2] - c[:, 2]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 2] - c[:, 2])
    with np.errstate(all="ignore"):
        u = ((b[:, 2] - c[:, 2]) * (x - c[:, 0]) + (c[:, 0] - b[:, 0]) * (z - c[:, 2])) / d
        v = ((c[:, 2] - a[:, 2]) * (x - c[:, 0]) + (a[:, 0] - c[:, 0]) * (z - c[:, 2])) / d
        w = 1 - u - v
        y = u * a[:, 1] + v * b[:, 1] + w * c[:, 1]
        inside = (u > -1e-3) & (v > -1e-3) & (w > -1e-3)
    return float(y[inside].max(initial=-np.inf))


def opened(path):
    """{material: (corners, layout, triangles)} of a GLB written by tools/planting/mesh.py."""
    data = path.read_bytes()
    size = int.from_bytes(data[12:16], "little")
    head, body = json.loads(data[20:20 + size]), data[28 + size:]

    def read(i, kind, wide):
        a = head["accessors"][i]
        if a["componentType"] == 5123: kind = "<u2"
        return np.frombuffer(body, kind, a["count"] * wide, head["bufferViews"][a["bufferView"]]["byteOffset"]).reshape(-1, wide)

    out = {}
    for mesh in head["meshes"]:
        for p in mesh["primitives"]: out[head["materials"][p["material"]]["name"]] = (read(p["attributes"]["POSITION"], "<f4", 3).astype(float), read(p["attributes"]["TEXCOORD_0"], "<f4", 2).astype(float), read(p["indices"], "<u4", 1).reshape(-1, 3).astype(int))
    return out


def shown(path):
    """Shares of the wood in a plant's file that is seen from outside, mesh by mesh. The engine leaves out what it sees from behind, so wood the other way round shows the inside of its far side."""
    data = path.read_bytes()
    size = int.from_bytes(data[12:16], "little")
    head, body = json.loads(data[20:20 + size]), data[28 + size:]
    if "materials" not in head: return []

    def read(i, kind, wide):
        a = head["accessors"][i]
        if a["componentType"] == 5123: kind = "<u2"
        return np.frombuffer(body, kind, a["count"] * wide, head["bufferViews"][a["bufferView"]]["byteOffset"]).reshape(-1, wide)

    out = []
    for p in (p for m in head["meshes"] for p in m["primitives"] if head["materials"][p["material"]]["name"] == "wood"):
        at, n, t = read(p["attributes"]["POSITION"], "<f4", 3).astype(float), read(p["attributes"]["NORMAL"], "<f4", 3).astype(float), read(p["indices"], "<u4", 1).reshape(-1, 3)
        face = np.cross(at[t[:, 1]] - at[t[:, 0]], at[t[:, 2]] - at[t[:, 0]])
        out.append(float(((face * n[t].sum(1)).sum(1) >= 0).mean()))
    return out


def outside(folder):
    """The wood of every plant that was just grown and of every one that is given away. Counts them."""
    files = [*folder.rglob("*.glb.bin"), *(ROOT / "assets/plants").rglob("*.glb.bin"), *(ROOT / "assets/finish").rglob("plants/*.glb.bin")]
    count = 0
    for path in files:
        share = shown(path)
        count += len(share) > 0
        assert all(s == 1 for s in share), f"{path}: only {min(share):.0%} of a piece of its wood is seen from outside"
    assert count > 20, "Hardly any plant has wood"
    return count


if __name__ == "__main__":
    folder = Path(sys.argv[1]) / "planting"
    folder.mkdir(parents=True, exist_ok=True)
    low(folder)
    print(f"PASS {plants(folder)} plants and {lakes(folder)} shores on invented data, and the wood of {outside(folder)} plants seen from outside")
