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
    contact = tools / "traffic_contact.py"
    contact.write_text("version one")
    thin.write_text("version one")
    (tools / "inspection.py").write_text("version one")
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
        elif command[1] == recipe / "check.py":
            report = dict(samples=8, failed=[])
            if config["case"] != "incomplete":
                assert Path(env["ATUM_QUALITY"]) == limits
                row = dict(mm=[1.]*8, peak=0, point_m=[0., 1., -2.])
                report.update(traces={"front/bar": row}, median_mm=1., p90_mm=1.)
            Path(env["ATUM_CONTOURS"]).write_text(json.dumps(report))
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
        # Measure before paying for lighting or reduction. A stricter
        # inspection changes only the outline and verification stages.
        plan = recipe / "pipeline.json"
        plan.write_text(json.dumps(dict(json.loads(plan.read_text()), outline="check.py", quality="strict.json")))
        (recipe / "check.py").write_text("")
        limits = recipe / "strict.json"
        config = dict(samples_per_trace=8, views=dict(front=dict(traces=["bar"])),
                      median_mm=2, p90_mm=3, max_mm={"front/bar": 4}, case="incomplete")
        limits.write_text(json.dumps(config))
        with np.testing.assert_raises(ValueError):
            build.build(recipe, work, "fit")
        config["case"] = "complete"
        limits.write_text(json.dumps(config))
        fit = build.build(recipe, work, "fit")
        assert [s["stage"] for s in fit["stages"]] == ["surfaces", "body", "outline"]
        assert fit["raw"]["samples"] == 8 and not fit["files"]
        assert run() == ["release-exterior", "release-assembly", "traffic", "release-verify"]
        assert not run()
        # A cached release made with another occlusion engine is not the selected one.
        mode = "cpu" if not os.environ.get("ATUM_OCCLUSION") else ""
        with patch.dict(os.environ, ATUM_OCCLUSION=mode):
            assert run() == ["release-exterior"]
            assert not run()
        assert run() == ["release-exterior"]
        # Neither a rejected inspection nor an interrupted report should survive.
        config["median_mm"] = .5
        limits.write_text(json.dumps(config))
        with np.testing.assert_raises(ValueError):
            run()
        assert not (work / "release/study.json").exists()
        config["median_mm"] = 1.5
        limits.write_text(json.dumps(config))
        assert run() == ["outline", "release-verify"]
        assert json.loads((work / "release/study.json").read_text())["packed"]["samples"] == 8
        # A broken full-size export must fail before expensive traffic reduction.
        thin.write_text("version two")
        with patch.object(build, "audit", side_effect=ValueError("too large")):
            try:
                run()
            except ValueError as error:
                assert str(error) == "too large"
            else:
                raise AssertionError("Skipped preflight")
        assert not (work / "release/study.json").exists(), "Left a stale pass after failure"
        assert (work / "release/study/mid.glb.bin").read_text() == "version one", "Reduced before budget check"
        assert run() == ["traffic", "release-verify"], "Stale distance copies"
        contact.write_text("version two")
        assert run() == ["traffic", "release-verify"], "Rebuilt the close car to change tyre fit"
        visibility.write_text("version two")
        assert "surfaces" in run(), "Stale surface fit"
        assert (work / "release/study/body.glb.bin").read_text() == "version two"
        assert not run()
        output = work / "release/study"
        (output / "old.scan.bin").write_bytes(b"stale")
        target = tmp / "delivery"
        build.install(work, "release", build.build(recipe, work, "release"), target)
        with np.testing.assert_raises(ValueError):
            build.install(work, "preview", dict(id="study", mode="preview"), target)
        assert sorted(p.name for p in target.iterdir()) == [
            "body.glb.bin", "far.glb.bin", "mid.glb.bin", "sheet.json"]


def survey():
    """An invented van fascia viewed head-on. Survey is in pixels, faults in metres."""
    from vehicles import inspection, shapes
    from vehicles.photos import Camera

    c = Camera.rough([0, 1, -6], [0, 1, 0], 1000, (1000, 800))
    x = np.linspace(-.25, .25, 11)
    reference = np.c_[x, x*0+1, x*0]
    line = c.project(reference)[0][[0, -1]]
    plan = dict(views={"front": dict(inside=[500, 600], traces=["bar", "trim"])},
                samples_per_trace=11, median_mm=3, p90_mm=3, max_mm={"front/bar": 4},
                excluded={"front/trim": "Partially obscured in this view"})
    outlines = {key: {"tr": {"front": line}} for key in ("bar", "trim")}

    def check(v):
        return inspection.inspect(v, {"front": c}, outlines, plan)

    result = check(reference + [0, .002, 0])
    assert result["samples"] == 11 and result["failed"] == []
    np.testing.assert_allclose(result["traces"]["front/bar"]["mm"], 2)
    assert result["traces"]["front/trim"]["excluded"]
    for field in ("mm", "point_m"):
        bad = check(reference)["traces"]
        bad["front/bar"][field][0] = False
        with np.testing.assert_raises(ValueError):
            inspection.score(bad, plan)
    assert check(reference - [0, .005, 0])["failed"] == ["median_mm", "p90_mm", "front/bar"]
    # A missing section cannot turn into a smaller denominator.
    for fault in (reference[:-1], reference + [0, 0, -7], reference * np.nan):
        with np.testing.assert_raises(ValueError):
            check(fault)
    # If the interior pixel lies exactly on a tangent, sign(0) can
    # collapse the normal. A shifted edge would incorrectly measure zero.
    plan["views"]["front"]["inside"] = [500, 400]
    with np.testing.assert_raises(ValueError):
        check(reference + [0, .100, 0])
    plan["views"]["front"]["inside"] = [500, 600]
    plan["excluded"]["front/trim"] = None
    with np.testing.assert_raises(ValueError):
        check(reference)
    plan["excluded"]["front/trim"] = "Obscured"
    plan["views"]["front"]["traces"].append("bar")
    with np.testing.assert_raises(ValueError):
        check(reference)

    # Refit the panel and its normal together. Reject a folded section.
    v = np.array([[0., 1., 1.], [.5, 1., 1.], [0., 1.5, 1.]])
    tri = np.array([[0, 1, 2]])
    mesh = (v, np.tile([0., 0., 1.], (3, 1)), tri)
    points, normals, f = shapes.displace(mesh, 2, lambda p: .3*p[:, 0] + .4*p[:, 1] + .1*p[:, 2])
    np.testing.assert_allclose(points[:, 2], [1.5, 1.65, 1.7])
    np.testing.assert_allclose(normals, np.tile([-.3, -.4, 1.], (3, 1)) / np.sqrt(1.25))
    assert f is tri
    with np.testing.assert_raises(ValueError):
        shapes.displace(mesh, 2, lambda p: -2*p[:, 2])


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
    # Re-use the proportion mesh for a mock export. Every wheel must be
    # present and seated on its own pivot. Faults must be visible even if
    # both front wheels and the sheet were changed together.
    from vehicles import inspection
    sheet = dict(id=spec["id"], size=spec["size"], parts={
        key: dict(role="wheel", pivot=list(pivot), radius=.34945)
        for key, pivot in layout["pivots"].items()})
    def examine(data):
        return inspection.axles(sheet, data, spec, profile)
    report = examine(rows)
    np.testing.assert_allclose(report["rear"]["track_m"], 1.70)
    np.testing.assert_allclose(report["wheelbase_m"], 3.4)
    with np.testing.assert_raises(ValueError):
        examine([r for r in rows if r[0] != "wheel-rr"])
    with np.testing.assert_raises(ValueError):
        examine([(p, m, v + ([0, 0, .01] if p == "wheel-fr" else [0, 0, 0]), *rest)
                 for p, m, v, *rest in rows])
    for shift in (.004, .100):
        with np.testing.assert_raises(ValueError):
            examine([(p, m, v + ([shift, 0, 0] if p == "wheel-fr" else [0, 0, 0]), *rest)
                     for p, m, v, *rest in rows])
    sheet["parts"]["wheel-fl"]["radius"] += .02
    with np.testing.assert_raises(ValueError):
        examine(rows)
    sheet["parts"]["wheel-fl"]["radius"] -= .02
    with np.testing.assert_raises(ValueError):
        inspection.axles(sheet, rows, dict(spec, wheelbase=3.5), profile)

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
    survey()
    delivery_van(Path(d))
    stages(Path(d))
    cache(Path(d))
    bakes(Path(d))
print("PASS vehicle stages and bake invalidation")
