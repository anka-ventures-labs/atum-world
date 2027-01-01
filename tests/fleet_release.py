"""Exercise the release runner on an invented short shuttle and its sign variant."""
from contextlib import redirect_stderr
import io
import json
import os
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from unittest.mock import patch

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from vehicles import far, fleet, pack, mirrored, stages


def write(path, data):
    path.write_text(json.dumps(data))


def paired(root):
    # The reflected triangle keeps its face outwards and its UVs, paint and normal data attached.
    heap = mirrored.Heap()
    v = np.array([[.00012, 0, 0], [.12, 0, 0], [.12, 1, 0]])
    normals = np.tile([0., 0., 1.], (3, 1))
    f = np.array([[0, 1, 2]])
    tags = np.arange(21).reshape(3, 7)
    piece = v, normals, f, tags
    heap.put("door-fr", "badge-r", None, (v, normals, []), piece)
    heap.put("glass", "glass", piece, mirror=False)
    assert len(heap) == 3 and len(heap["glass", "glass"]) == 1
    right, = heap["door-fr", "badge-r"]
    left, = heap["door-fl", "badge-l"]
    assert np.array_equal(right[0], v) and np.array_equal(left[0], v * [-1, 1, 1])
    assert np.array_equal(left[1], normals * [-1, 1, 1]) and np.array_equal(left[2], f[:, ::-1])
    assert np.array_equal(right[3], tags) and np.array_equal(left[3], tags)
    path = root / "written.json"
    order = {"paint": "blue", "glass": "clear"}
    stages.write_sheet(path, order)
    assert path.read_text() == json.dumps(order, indent=1) and not Path(str(path) + ".new").exists()


def examples(root):
    paired(root)
    recipes = root / "recipes"
    recipes.mkdir()
    write(recipes / "fleet.json", {"occlusion": {"other": "cpu"}})
    key = "shuttle"
    ring = np.arange(64) * np.pi / 32
    v = np.zeros((65, 3))
    v[1:, 1] = .32 * np.cos(ring)
    v[1:, 2] = .32 * np.sin(ring)
    n = np.tile([1., 0., 0.], (65, 1))
    f = np.column_stack((np.zeros(64, int), np.arange(1, 65), np.roll(np.arange(1, 65), -1)))
    wheel = {"pivot": [.8, .32, -1], "radius": .32, "role": "wheel"}
    wheels = {"left": wheel, "right": dict(wheel, pivot=[-.8, .32, -1])}
    for name in [key, "sign", "other"]:
        variant = name == "sign"
        data = dict(id=name, size=[4, 1.8, 2], parts=wheels, finishes={"rubber": {"kind": "trim"}}, lights={"day": True})
        body = [(k, "rubber", v + w["pivot"], n, f, None, None, None) for k, w in wheels.items()]
        wheels_on_copy = body
        if variant:
            data = dict(id=name, base=key, parts={"left": wheel}, lights={"own_turns": ["f"]}, finishes={"letters": {"kind": "trim"}})
            body = [("sign", "letters", v, n, f, None, None, None)]
        dest = root / "assets/cars" / name
        dest.mkdir(parents=True)
        write(dest / "sheet.json", data)
        for level in ["extra" if variant else "body", "mid", "far"]:
            # A variant's close extra may contain only the sign. Each traffic
            # copy is independent of the base and must also include its tyres.
            rows = body + wheels_on_copy if variant and level != "extra" else body
            pack.glb(rows, dest / (level + ".glb.bin"))
        recipe = recipes / "cars" / name
        recipe.mkdir(parents=True)
        commands = 'test -z "${MEASURED:-}" || exit 7\n'
        if name == "other":
            commands += 'test "$ATUM_OCCLUSION" = cpu || exit 8\n'
        commands += 'test -f "$BASE/body.glb.bin"\n' if variant else ""
        (recipe / "build.sh").write_text(f'set -eu\n{commands}cp assets/cars/{name}/* "$ASSET/"\n')


def test(root):
    source = root / "assets"
    work = root / "test"
    _, sign, _ = far.folder(source / "cars/sign")
    assert sign["lights"] == {"day": True, "own_turns": ["f"]} and len(sign["parts"]) == 2
    assert list(fleet.schedule(source, ["sign", "shuttle"], {})) == ["shuttle", "sign"]
    assert list(fleet.schedule(source, ["sign"], {"shuttle": "sign"})) == ["shuttle"]
    for ids in (["missing"], ["../cars"]):
        try:
            fleet.schedule(source, ids, {})
        except ValueError:
            continue
        raise AssertionError("Accepted unknown vehicle")

    # A fixed distant copy may float even with a round, properly loaded moving wheel.
    path = source / "cars/shuttle/mid.glb.bin"
    original = path.read_bytes()
    rows = [(p, m, v + [0, .018 if p == "left" else 0, 0], n, f, None, None, None)
            for p, m, v, n, f, _ in far.rows(path)]
    pack.glb(rows, path)
    raised = fleet.check(path.parent)
    assert len(raised["failed"]) == 1 and raised["failed"][0].startswith("mid contact left")
    assert np.isclose(raised["meshes"]["mid"]["contact_mm"]["left"], 18, atol=.001)
    path.write_bytes(original)

    # A single luminous patch on the tread must fail even when no light was lost.
    info = path.parent / "sheet.json"
    data = json.loads(info.read_text())
    sheet = dict(data, finishes={**data["finishes"], "beam": {"kind": "lamp"}})
    write(info, sheet)
    rows = [(p, m, v, n, f, None, None, None) for p, m, v, n, f, _ in far.rows(path)]
    _, _, v, n, f, *_ = next(r for r in rows if r[0] == "left")
    pack.glb(rows + [("left", "beam", v, n, f[:1], None, None, None)], path)
    bright = fleet.check(path.parent)
    assert bright["failed"] == ["mid lamp on left_beam"], bright
    assert bright["meshes"]["far"]["stray_lamps"] == []
    path.write_bytes(original)
    write(info, data)

    # This shuttle has no bumper at the announced height. A successful
    # audit requires something behind the plate in the assembled close car.
    write(info, dict(data, plates=[dict(size=[.4, .15], center=[0., 1., 1.99])]))
    unsupported = fleet.check(path.parent, {"replacement": None, "front": None})
    assert unsupported["failed"] == ["missing plate support"]
    assert unsupported["plates"] is None
    json.dumps(unsupported, allow_nan=False)
    write(info, data)

    def run():
        return fleet.batch(root, source, ["sign", "other"], 2, work)

    for action in ("built", "reused"):
        result = run()
        assert all(group.get("action") == action for group in result.values()), result
        assert len(result["sign"]["assets"]["sign"]["wheels"]) == 2
    # The path to Blender can be the same when a CPU tracer is selected.
    with patch.dict(os.environ, ATUM_OCCLUSION="cpu"):
        assert all(job["action"] == "built" for job in run().values())
        assert all(job["action"] == "reused" for job in run().values())
    assert all(job["action"] == "built" for job in run().values())
    output = work / "assets/cars"
    (output / "other/far.glb.bin").write_bytes(b"damaged")
    result = run()
    assert result["other"]["action"] == "built" and result["shuttle"]["action"] == "reused"
    (root / "recipes/cars/shuttle/change.json").write_text("{}")
    result = run()
    assert result["shuttle"]["action"] == result["sign"]["action"] == "built"
    assert result["other"]["action"] == "reused"
    script = root / "recipes/cars/shuttle/build.sh"
    # Keep source recipes and temporary measurements out of game files.
    original = script.read_text()
    script.write_text(original + 'echo "{}" >"$ASSET/recipe.json"\n')
    with redirect_stderr(io.StringIO()):
        unexpected = run()
    assert "Unexpected files" in unexpected["shuttle"].get("error", "")
    assert not (output / "shuttle/recipe.json").exists()
    script.write_text(original)
    # A changed measurement during the build must not publish a mixture.
    old = (output / "shuttle/sheet.json").read_bytes()
    script.write_text(script.read_text() + """
printf ' ' >>"$ASSET/sheet.json"
echo 2 > recipes/cars/shuttle/change.json
""")
    with redirect_stderr(io.StringIO()):
        changed = run()
    assert "Inputs changed" in changed["shuttle"]["error"]
    assert (output / "shuttle/sheet.json").read_bytes() == old
    script.write_text('echo "failed"\nexit 1\n')
    with redirect_stderr(io.StringIO()):
        result = run()
        assert "error" in result["shuttle"] and "error" in result["sign"] and "error" not in result["other"]
        assert not (work / ".jobs/shuttle/done.json").is_file()
        assert fleet.check(output / "shuttle")["failed"] == []
        (output / "other/personal.txt").write_text("keep")
        assert "error" in run()["other"]
        assert (output / "other/personal.txt").read_text() == "keep"
    try:
        fleet.batch(root, source, ["other"], 1, root)
    except ValueError:
        pass
    else:
        raise AssertionError("The original assets could be overwritten")
    joined(root)
    print("PASS fleet dependencies, isolated outputs, inherited parts, reuse, damage and failed releases")


def joined(root):
    """Both products stay on the last good release if the second one cannot be moved."""
    write(root / "recipes/fleet.json", {"together": {"shuttle": "sign"}})
    script = root / "recipes/cars/shuttle/build.sh"
    script.write_text('cp -R assets/cars/shuttle assets/cars/sign "$1/"\n')
    work = root / "joint"

    def build():
        return fleet.batch(root, root / "assets", ["sign"], 1, work)["shuttle"]

    assert build()["action"] == "built"
    before = {p: p.read_bytes() for p in (work / "assets").glob("cars/*/sheet.json")}
    assert len(before) == 2
    script.write_text(script.read_text() + 'printf " " >>"$1/shuttle/sheet.json"\n')
    rename = Path.rename

    def broken(path, target):
        if path.name == "sign" and target.parent == work / "assets/cars":
            raise OSError("No second move")
        return rename(path, target)

    with patch.object(Path, "rename", broken), redirect_stderr(io.StringIO()):
        assert "No second move" in build()["error"]
    assert all(p.read_bytes() == saved for p, saved in before.items())
    assert build()["action"] == "built"


if __name__ == "__main__":
    with TemporaryDirectory() as name:
        tree = Path(name)
        examples(tree)
        os.environ["MEASURED"] = str(tree / "wrong")
        os.environ.pop("ATUM_OCCLUSION", None)
        test(tree)
