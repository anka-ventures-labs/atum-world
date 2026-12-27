"""Exercise the production cache without Blender or the source photographs."""
from pathlib import Path
import json
import os
import sys
import tempfile
from unittest.mock import patch

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root / "tools"))
import numpy as np
from vehicles import build, far, pack
from vehicles.layout import blockout
from vehicles.stages import run_step


def cache(tmp):
    raw, dst = tmp / "source", tmp / "result"
    raw.write_text("blue")
    calls = []

    def process():
        calls.append(raw.read_text())
        dst.write_text(calls[-1])

    def make(tag="draft", action=process):
        return run_step(tmp / "stamp.json", [raw], [dst], tag, action)

    assert make() and not make()
    raw.write_text("ruby")
    assert make() and dst.read_text() == "ruby"
    dst.write_text("stale")
    assert make() and dst.read_text() == "ruby"
    assert make("final")
    dst.unlink()
    assert make("final")

    def interrupted():
        dst.write_text("unfinished")
        raise RuntimeError("stopped")

    try:
        make("preview", interrupted)
    except RuntimeError:
        pass
    else:
        raise AssertionError("Lost failed build")
    assert make("final") and len(calls) == 6


def bakes(tmp):
    inputs = [tmp / s for s in ("points.npz", "shell.npz", "plan.json")]
    for p in inputs:
        p.write_bytes(b"one")
    out = tmp / "baked.npz"

    def trace(*args, **kwargs):
        out.write_bytes(b"lit")

    def bake():
        pack._blender("skylit.py", *map(str, inputs), str(out), log=str(tmp / "log"))

    with patch.dict(os.environ, ATUM_BAKE_CACHE="1", BLENDER=sys.executable):
        with patch.object(pack.subprocess, "run", side_effect=trace) as run:
            bake()
            bake()
            assert run.call_count == 1
            for p in inputs:
                p.write_bytes(b"two")
                bake()
            out.write_bytes(b"damage")
            bake()
            assert run.call_count == 5 and out.read_bytes() == b"lit"


def stages(tmp):
    """Run the real driver on a tiny recipe. Stub only external authoring and audit."""

    tools = tmp / "tools"
    recipe = tmp / "study"
    tools.mkdir()
    recipe.mkdir()
    (recipe / "recipe.json").write_text('{"id":"study"}')
    (recipe / "pipeline.json").write_text(json.dumps(dict(
        surfaces=["skins.py"], body=["body.py"], test="test.py",
        limits=dict(body=500, mid=300, far=100))))
    for name in ("skins.py", "body.py", "export.py", "kit.py", "layout.json"):
        (recipe / name).write_text("{}")
    (tmp / "test.py").write_text("")
    thin, visibility = tools / "thin.c", tools / "visibility.py"
    thin.write_text("version one")
    visibility.write_text("version one")
    work = tmp / "workspace"

    def tool(command, cwd, env, check):
        out = Path(env["ASSET"])
        if command[1] == recipe / "skins.py":
            (cwd / "skins.pkl").write_text(visibility.read_text())
        elif command[1] == recipe / "body.py":
            (cwd / "body.pkl").write_bytes((cwd / "skins.pkl").read_bytes())
            (cwd / "body.json").write_text("{}")
        elif command[1] == recipe / "export.py":
            (out / "body.glb.bin").write_bytes((cwd / "body.pkl").read_bytes())
            (out / "sheet.json").write_text("{}")
        elif command[1] == "-m":
            for level in ("mid", "far"):
                (out / (level + ".glb.bin")).write_text(thin.read_text())
        else:
            assert command[1] == tmp / "test.py"

    def run():
        report = build.build(recipe, work, "release")
        return [s["stage"] for s in report["stages"] if not s["reused"]]

    with patch.object(build, "ROOT", tmp), patch.object(build, "TOOLS", tools), \
            patch.object(build, "audit", return_value={}), patch.dict(os.environ, BLENDER=sys.executable), \
            patch.object(build.subprocess, "run", side_effect=tool):
        assert "traffic" in run() and not run()
        # A broken full-size export must fail before expensive traffic reduction.
        thin.write_text("version two")
        with patch.object(build, "audit", side_effect=ValueError("too large")):
            try:
                run()
            except ValueError as error:
                assert str(error) == "too large"
            else:
                raise AssertionError("Skipped preflight")
        assert (work / "release/study/mid.glb.bin").read_text() == "version one", "Reduced before budget check"
        assert run() == ["traffic", "release-verify"], "Stale distance copies"
        visibility.write_text("version two")
        assert "surfaces" in run(), "Stale surface fit"
        assert (work / "release/study/body.glb.bin").read_text() == "version two"
        assert not run()
        output = work / "release/study"
        (output / "old.scan.bin").write_bytes(b"stale")
        target = tmp / "delivery"
        build.install(work, "release", build.build(recipe, work, "release"), target)
        assert sorted(p.name for p in target.iterdir()) == [
            "body.glb.bin", "far.glb.bin", "mid.glb.bin", "sheet.json"]


def delivery_van(tmp):
    # Invented square-backed van. The same path must work for a very
    # different track, wheelbase, tyre, length and roof height.
    spec = dict(id="van", wheelbase=3.4, size=[5.6, 2.03, 2.56])
    profile = dict(front_overhang=.93, sill=.28, belt=1.27, steer=.52,
                   evidence="Invented test vehicle",
                   gear=dict(track=1.70, section_mm=225, aspect=65, rim_inches=16,
                             rim_width=.185, axle_height=.338, arch_radius=.395),
                   sections=[[-2.63, 1.02, .81], [-1.6, 1.22, .87],
                             [-.6, 2.56, .92], [2.97, 2.53, .92]])
    layout = blockout(spec, profile, tmp)
    rows = list(far.rows(tmp / "layout.glb"))
    assert len(rows) == 9 and len(layout["pivots"]) == 4
    for part, finish, v, normals, f, _ in rows:
        if part == "body":
            np.testing.assert_allclose(np.ptp(v, axis=0), [2.03, 2.28, 5.6], atol=.001)
            assert normals[v[:, 1] > 2.55, 1].mean() > .8
            for direction in (-1, 1):
                end = (v[:, 2] * direction).max()
                cap = np.isclose(v[:, 2] * direction, end)[f].all(axis=1)
                assert cap.sum() >= 7 and (normals[f[cap], 2] * direction > .99).all(), "Open end"
        else:
            x, y, z = layout["pivots"][part]
            assert abs(x) == .85 and abs(z) == 1.7
            if finish == "rubber":
                assert abs(v[:, 1].min()) < .0001
            else:
                face = np.hypot(v[:, 1] - y, v[:, 2] - z) < .05
                assert np.mean(normals[face, 0]) * np.sign(x) > .95
    bundle = tmp / "profile.json"
    second = build.build(bundle, tmp, "layout")
    assert second["pivots"] == layout["pivots"]
    assert (tmp / "layout/van/layout.glb").read_bytes() == (tmp / "layout.glb").read_bytes()
    assert "__PROFILE__" not in (tmp / "index.html").read_text()
    # A renderer needs a declared finish even on the smallest traffic mesh.
    folder = tmp / "van"
    folder.mkdir()
    (folder / "body.glb.bin").write_bytes((tmp / "layout.glb").read_bytes())
    (folder / "sheet.json").write_text('{"id":"van", "finishes":{}}')
    try:
        build.audit(folder, {"body": 100000})
    except ValueError as error:
        assert "finish" in str(error)
    else:
        raise AssertionError("No finishes defined")

    for bad in (dict(front_overhang=.15), dict(steer=-.2), dict(evidence=""),
                dict(sections=profile["sections"][::-1]),
                dict(sections=[[-2.63, .53, .6], [-1.7, .55, .68], [2.97, 2., .83]])):
        try:
            blockout(spec, {**profile, **bad}, tmp)
        except ValueError:
            continue
        raise AssertionError(bad)


with tempfile.TemporaryDirectory() as d:
    delivery_van(Path(d))
    stages(Path(d))
    cache(Path(d))
    bakes(Path(d))
print("PASS vehicle stages and bake invalidation")
