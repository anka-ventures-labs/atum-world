"""End-to-end tests for tools/play/{lint,draw,engine,store,check,verify_views}.py in both project layouts.

    GODOT=/path/to/godot python3 tests/play_tools.py [--save-picture OUT.png]

Covers root-project layout (as Veil) and game/-subfolder layout (as Novino) on invented projects,
with hand-injected faults each seen failing:
  1. lint.py: syntax error, type error, high-value warnings, addon warnings ignored in a game.
  2. draw.py + check.py + verify_views.py: Xvfb + Lavapipe software Vulkan without DISPLAY,
     adapter reporting, speed-measurement refusal, real picture verification, blank/flat picture
     rejection, macOS pass-through.
  3. engine.py: fast commit check (changed engine file, older engine than places.lock.json,
     missing addon file needed by game code) and used-module export list (transitive addon
     dependencies, runtime-assembled path warnings, real Godot --export-pack, opening the .pck
     in isolation, and missing-module-in-export-list failure).
  4. store.py: offline and mirror checks across both layouts (full matrix in tests/store.py).
"""
import argparse
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools/play"))

import draw as draw_tool  # noqa: E402
import engine as engine_tool  # noqa: E402
import lint as lint_tool  # noqa: E402
import store as store_tool  # noqa: E402

GODOT = os.environ.get("GODOT", "godot")


def run(*words, cwd=None, env=None, bad=None):
    done = subprocess.run([str(w) for w in words], cwd=cwd, env=env, capture_output=True, text=True, errors="replace")
    text = done.stdout + done.stderr
    assert (done.returncode != 0) == (bad is not None), (words, done.returncode, text)
    assert bad is None or bad in text, f"expected {bad!r} in:\n{text}"
    return text


def git(folder, *words):
    return run(
        "git", "-C", folder,
        "-c", "user.name=tester", "-c", "user.email=tester@example.invalid",
        "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null",
        *words,
    ).strip()


def pck_entries(pck_bytes):
    """Parse a Godot 4.7.2 GDPC v2/v3/v4 PCK directory and return stored paths."""
    assert pck_bytes[:4] == b"GDPC", "not a GDPC pack"
    version = struct.unpack_from("<I", pck_bytes, 4)[0]
    assert version in (2, 3, 4), f"unexpected PCK version {version}"
    dir_offset = struct.unpack_from("<Q", pck_bytes, 32)[0] if version >= 3 else 104
    count = struct.unpack_from("<I", pck_bytes, dir_offset)[0]
    at = dir_offset + 4
    names = set()
    for _ in range(count):
        nlen = struct.unpack_from("<I", pck_bytes, at)[0]
        at += 4
        name = pck_bytes[at:at + nlen].rstrip(b"\x00").decode("utf-8")
        at += nlen + 36
        names.add(name)
    return names


def make_mini_engine(dest):
    """Build a lightweight git clone of the current working tree's addon + engine.py with two commits."""
    for p in sorted((ROOT / "addons/anka_world").rglob("*")):
        if p.is_file() and p.suffix not in (".uid", ".import", ".pyc") and not p.name.startswith("."):
            out = dest / p.relative_to(ROOT)
            out.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(p, out)
    for f in ("AGENTS.md", "PLAYBOOK.md", "LESSONS.md", "SOURCES.md", "LICENSE"):
        shutil.copy2(ROOT / f, dest / f)
    (dest / "tools/play").mkdir(parents=True, exist_ok=True)
    for f in ("engine.py", "store.py", "lint.py", "draw.py", "verify_views.py", "check.py"):
        shutil.copy2(ROOT / "tools/play" / f, dest / "tools/play" / f)

    git(dest, "init", "-q")
    git(dest, "remote", "add", "origin", engine_tool.REPOSITORY)
    git(dest, "add", "-A")
    git(dest, "commit", "-qm", "c1")
    c1 = git(dest, "rev-parse", "HEAD")
    git(dest, "update-ref", "refs/remotes/origin/main", c1)

    (dest / "addons/anka_world/spatial/v2_marker.gd").write_text("extends RefCounted\nconst REV := 2\n")
    git(dest, "add", "-A")
    git(dest, "commit", "-qm", "c2")
    c2 = git(dest, "rev-parse", "HEAD")
    git(dest, "update-ref", "refs/remotes/origin/main", c2)
    return c1, c2


def test_lint(work):
    for layout in ("root", "game"):
        repo = work / f"lint_{layout}"
        proj = repo if layout == "root" else repo / "game"
        proj.mkdir(parents=True)
        (proj / "project.godot").write_text(
            'config_version=5\n'
            '[application]\n'
            'config/name="LintTest"\n'
        )
        # Put an intentional warning inside addons/anka_world — must NEVER be reported in a game!
        addon_mod = proj / "addons/anka_world/sample"
        addon_mod.mkdir(parents=True)
        (addon_mod / "mod.gd").write_text(
            'extends RefCounted\n'
            'static func value() -> int:\n'
            '\treturn 7\n'
            '\tvar dead_in_addon := 9\n'
            '\treturn dead_in_addon\n'
        )
        (proj / "scripts").mkdir()
        (proj / "scripts/ok.gd").write_text(
            'extends RefCounted\n'
            'const Mod := preload("res://addons/anka_world/sample/mod.gd")\n'
            'func run(x: int) -> int:\n'
            '\treturn x + Mod.value()\n'
        )
        (proj / "scripts/helper.gd").write_text(
            'extends RefCounted\n'
            'static func add(a: int, b: int) -> int:\n'
            '\treturn a + b\n'
        )

        # Clean project passes (and does not report the addon warning).
        t0 = time.perf_counter()
        out = run(sys.executable, ROOT / "tools/play/lint.py", repo)
        dt = time.perf_counter() - t0
        assert "LINT OK: 2 scripts" in out, out
        print(f"PASS lint ({layout}): clean 2 scripts in {dt:.2f} s, addon warning ignored")

        # Fault 1: syntax / parse error.
        bad_syntax = proj / "scripts/bad_syntax.gd"
        bad_syntax.write_text("extends RefCounted\nfunc f() -> int:\n\treturn 1 +\n")
        err = run(sys.executable, ROOT / "tools/play/lint.py", repo, bad="bad_syntax.gd")
        assert "Parse Error" in err, err
        bad_syntax.unlink()

        # Fault 2: high-value warning (unreachable code + unassigned variable) across two files.
        bad_unreach = proj / "scripts/bad_unreach.gd"
        bad_unreach.write_text("extends RefCounted\nfunc f() -> int:\n\treturn 1\n\treturn 2\n")
        bad_unassigned = proj / "scripts/bad_unassigned.gd"
        bad_unassigned.write_text("extends RefCounted\nfunc f():\n\tvar x\n\treturn x\n")
        err = run(sys.executable, ROOT / "tools/play/lint.py", repo, bad="LINT FAILED")
        assert "bad_unreach.gd" in err and "bad_unassigned.gd" in err, err
        bad_unreach.unlink()
        bad_unassigned.unlink()

        # Fault 3: type error caught by Godot's own checker.
        bad_type = proj / "scripts/bad_type.gd"
        bad_type.write_text('extends RefCounted\nfunc f() -> int:\n\treturn "nope"\n')
        run(sys.executable, ROOT / "tools/play/lint.py", repo, bad="bad_type.gd")
        bad_type.unlink()

        # Explicit project.godot suppression (=0) is respected.
        (proj / "project.godot").write_text(
            'config_version=5\n'
            '[application]\n'
            'config/name="LintTest"\n'
            '[debug]\n'
            'gdscript/warnings/unreachable_code=0\n'
        )
        bad_unreach.write_text("extends RefCounted\nfunc f() -> int:\n\treturn 1\n\treturn 2\n")
        out = run(sys.executable, ROOT / "tools/play/lint.py", repo)
        assert "LINT OK: 3 scripts" in out, out
        bad_unreach.unlink()

        # Restore default project.godot and verify --include-addons catches the addon warning.
        (proj / "project.godot").write_text(
            'config_version=5\n'
            '[application]\n'
            'config/name="LintTest"\n'
        )
        run(sys.executable, ROOT / "tools/play/lint.py", repo, "--include-addons", bad="mod.gd")

        # One fault is told once, not again for every script that uses the one with the fault.
        helper = (proj / "scripts/helper.gd").read_text()
        (proj / "scripts/uses.gd").write_text('extends RefCounted\nconst H := preload("helper.gd")\nfunc f() -> int:\n\treturn H.add(1, 2)\n')
        (proj / "scripts/helper.gd").write_text(helper + 'func g() -> int:\n\treturn "nope"\n')
        err = run(sys.executable, ROOT / "tools/play/lint.py", repo, bad="LINT FAILED")
        assert "helper.gd" in err and "depended scripts" not in err, err
        (proj / "scripts/helper.gd").write_text(helper)
        # An addon that does not compile takes the game with it, so that is told although addons are not checked.
        kept = (addon_mod / "mod.gd").read_text()
        (addon_mod / "mod.gd").write_text('extends RefCounted\nstatic func value() -> int:\n\treturn "nope"\n')
        run(sys.executable, ROOT / "tools/play/lint.py", repo, bad="LINT FAILED")
        (addon_mod / "mod.gd").write_text(kept)
        # A name used again further down is no fault.
        (proj / "scripts/uses.gd").write_text("extends RefCounted\nfunc f() -> int:\n\tfor i in 3:\n\t\tvar one := i\n\t\tprint(one)\n\tvar one := 4\n\treturn one\n")
        run(sys.executable, ROOT / "tools/play/lint.py", repo)
        (proj / "scripts/uses.gd").unlink()
        print(f"PASS lint ({layout}): syntax, warning, type faults failed; suppression and --include-addons work", flush=True)


def test_engine_and_export(work, eng_repo, c1, c2):
    for layout in ("root", "game"):
        repo = work / f"eng_{layout}"
        proj = repo if layout == "root" else repo / "game"
        proj.mkdir(parents=True)
        shutil.copy2(ROOT / "tools/play/engine.py", repo / "engine.py")
        (proj / "project.godot").write_text(
            'config_version=5\n'
            '[application]\n'
            'config/name="ThreeModules"\n'
            '[rendering]\n'
            'renderer/rendering_method="forward_plus"\n'
            'renderer/rendering_method.web="gl_compatibility"\n'
        )
        # First pin uses automatic root vs game/ detection in engine.py.
        run(sys.executable, repo / "engine.py", "update", eng_repo, c1)
        # The invented engine is one from before GAME_PLAYBOOK.md: a game can still pin it, and go back to it.
        assert not (eng_repo / "GAME_PLAYBOOK.md").exists() and not list(repo.rglob("GAME_PLAYBOOK.md"))
        lock = json.loads((repo / "atum.lock.json").read_text())
        expected_addon = "addons/anka_world" if layout == "root" else "game/addons/anka_world"
        assert lock["trees"]["addons/anka_world"] == expected_addon, lock["trees"]

        # Invented game using 3 modules: spatial, journey, camera (plus matter.gd -> matter.json loose file).
        (proj / "main.gd").write_text(
            'extends SceneTree\n'
            'const Grid := preload("res://addons/anka_world/spatial/grid.gd")\n'
            'const Trip := preload("res://addons/anka_world/journey/trip.gd")\n'
            'const Boom := preload("res://addons/anka_world/camera/boom.gd")\n'
            'const Matter := preload("res://addons/anka_world/matter.gd")\n'
            'func _initialize() -> void:\n'
            '\tvar g := Grid.new(10.0)\n'
            '\tg.put(1, Vector3(1, 0, 2))\n'
            '\tassert(g.in_radius(Vector3(1, 0, 2), 2.0) == 1)\n'
            '\tvar t := Trip.new()\n'
            '\tassert(t != null)\n'
            '\tvar b := Boom.new()\n'
            '\tassert(b != null)\n'
            '\tassert(Matter.names().size() > 0)\n'
            '\tprint("PACKED GAME OK")\n'
            '\tquit(0)\n'
        )
        # Also include a runtime-assembled path in a helper to prove dynamic-path warnings.
        (proj / "dyn_note.gd").write_text(
            'extends RefCounted\n'
            'static func example(kind: String) -> String:\n'
            '\treturn "res://addons/anka_world/%s/x.gd" % kind\n'
        )

        # Light check passes quickly.
        t0 = time.perf_counter()
        out = run(sys.executable, repo / "engine.py", "check", "--engine", eng_repo)
        dt_ms = (time.perf_counter() - t0) * 1000.0
        assert f"Atum World {c1[:7]} ok:" in out and "3 addon modules used" in out, out
        assert "WARNING:" in out and "dyn_note.gd:3" in out, out
        print(f"PASS engine check ({layout}): ok in {dt_ms:.0f} ms, runtime-assembled path warned")

        # Fault: changed engine file.
        lic = proj / "addons/anka_world/LICENSE"
        orig = lic.read_text()
        lic.write_text(orig + "changed")
        run(sys.executable, repo / "engine.py", "check", "--engine", eng_repo, bad="was changed")
        lic.write_text(orig)

        # Fault: places.lock.json needs c2 while game pins c1.
        (repo / "places.lock.json").write_text(json.dumps({
            "version": 1,
            "project": "." if layout == "root" else "game",
            "places": {"salt_bay": {"engine": c2, "commit": c2, "mount": "places/salt_bay", "files": {}}},
        }))
        run(sys.executable, repo / "engine.py", "check", "--engine", eng_repo, bad="needs Atum World")

        # Upgrade to c2 -> light check passes with 1 place.
        run(sys.executable, repo / "engine.py", "update", eng_repo, c2)
        out = run(sys.executable, repo / "engine.py", "check", "--engine", eng_repo)
        assert "1 places" in out, out

        # Fault: game code references an addon file that does not exist in pinned engine.
        missing_ref = proj / "needs_future.gd"
        missing_ref.write_text('extends RefCounted\nconst Future := preload("res://addons/anka_world/spatial/future_only.gd")\n')
        run(sys.executable, repo / "engine.py", "check", "--engine", eng_repo, bad="future_only.gd")
        missing_ref.unlink()

        # Transitive check: staging/cinema.gd pulls in camera and interface transitively.
        trans = proj / "trans_check.gd"
        trans.write_text('extends RefCounted\nconst Cinema := preload("res://addons/anka_world/staging/cinema.gd")\n')
        tinfo = json.loads(run(sys.executable, repo / "engine.py", "modules", "--json"))
        assert {"staging", "interface", "camera", "journey", "spatial"} <= set(tinfo["used_modules"]), tinfo["used_modules"]
        trans.unlink()

        # Derive export list for the 3-module game and apply to export_presets.cfg.
        (proj / "export_presets.cfg").write_text(
            '[preset.0]\n'
            'name="Web"\n'
            'platform="Web"\n'
            'runnable=true\n'
            'export_filter="all_resources"\n'
            'include_filter=""\n'
            'exclude_filter="tests/*,dyn_note.gd"\n'
            'export_path="build/web/index.html"\n'
            '[preset.0.options]\n'
            'variant/thread_support=false\n'
        )
        mod_json = json.loads(run(sys.executable, repo / "engine.py", "modules", "--json"))
        assert mod_json["used_modules"] == ["camera", "journey", "spatial"], mod_json["used_modules"]
        assert "matter.gd" in mod_json["used_loose"] and "matter.json" in mod_json["used_loose"], mod_json["used_loose"]
        assert mod_json["kept_addon_files"] < 50 and mod_json["total_addon_files"] > 500, mod_json
        run(sys.executable, repo / "engine.py", "modules", "--apply", "Web")
        preset_after = (proj / "export_presets.cfg").read_text()
        assert "tests/*,dyn_note.gd" in preset_after and "addons/anka_world/weapons/*" in preset_after, preset_after

        # Prove export list by packing a real Godot .pck and opening it in an empty isolated project!
        pck_good = work / f"good_{layout}.pck"
        run(GODOT, "--headless", "--path", proj, "--import")
        exp_out = run(GODOT, "--headless", "--path", proj, "--export-pack", "Web", pck_good)
        assert "ERROR:" not in exp_out and pck_good.is_file(), exp_out
        entries = pck_entries(pck_good.read_bytes())
        addon_entries = sorted(e for e in entries if e.startswith("addons/anka_world/"))
        def has_script(rel):
            return rel in entries or f"{rel}.remap" in entries or f"{rel}c" in entries

        assert has_script("addons/anka_world/spatial/grid.gd"), addon_entries
        assert has_script("addons/anka_world/journey/trip.gd"), addon_entries
        assert has_script("addons/anka_world/camera/boom.gd"), addon_entries
        assert "addons/anka_world/matter.json" in entries, addon_entries
        assert not any(e.startswith("addons/anka_world/weapons/") for e in addon_entries), addon_entries
        assert not any(e.startswith("addons/anka_world/streets/") for e in addon_entries), addon_entries
        assert len(addon_entries) < 60, f"too many addon files packed: {len(addon_entries)}"

        # Open the .pck from an empty runner folder (so nothing leaks from proj on disk).
        runner = work / f"runner_{layout}"
        runner.mkdir()
        (runner / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Runner"\n')
        (runner / "open_pack.gd").write_text(
            'extends SceneTree\n'
            'func _initialize() -> void:\n'
            '\tvar args := OS.get_cmdline_user_args()\n'
            '\tvar ok := ProjectSettings.load_resource_pack(args[0], true)\n'
            '\tif not ok:\n'
            '\t\tprinterr("PACK LOAD FAILED")\n'
            '\t\tquit(1)\n'
            '\t\treturn\n'
            '\tvar Grid = load("res://addons/anka_world/spatial/grid.gd")\n'
            '\tvar Trip = load("res://addons/anka_world/journey/trip.gd")\n'
            '\tvar Boom = load("res://addons/anka_world/camera/boom.gd")\n'
            '\tvar Matter = load("res://addons/anka_world/matter.gd")\n'
            '\tif Grid == null or Trip == null or Boom == null or Matter == null:\n'
            '\t\tprinterr("MISSING MODULE IN PACK")\n'
            '\t\tquit(1)\n'
            '\t\treturn\n'
            '\tvar g = Grid.new(10.0)\n'
            '\tg.put(1, Vector3.ZERO)\n'
            '\tassert(g.in_radius(Vector3.ZERO, 1.0) == 1)\n'
            '\tassert(Trip.new() != null and Boom.new() != null and Matter.names().size() > 0)\n'
            '\tprint("OPENED PCK OK")\n'
            '\tquit(0)\n'
        )
        open_out = run(GODOT, "--headless", "--quit-after", "30", "--path", runner, "--script", "res://open_pack.gd", "--", pck_good)
        assert "OPENED PCK OK" in open_out and "ERROR:" not in open_out, open_out
        print(f"PASS engine export ({layout}): packed {len(addon_entries)}/{mod_json['total_addon_files']} addon files and opened .pck cleanly", flush=True)

        # Fault: missing module in export list (exclude spatial/*) -> opening broken .pck MUST fail!
        (proj / "export_presets.cfg").write_text(
            preset_after.replace('exclude_filter="', 'exclude_filter="addons/anka_world/spatial/*,')
        )
        pck_bad = work / f"bad_{layout}.pck"
        run(GODOT, "--headless", "--path", proj, "--export-pack", "Web", pck_bad)
        bad_entries = pck_entries(pck_bad.read_bytes())
        assert not any(e.startswith("addons/anka_world/spatial/") for e in bad_entries), bad_entries
        bad_out = run(GODOT, "--headless", "--quit-after", "30", "--path", runner, "--script", "res://open_pack.gd", "--", pck_bad, bad="MISSING MODULE IN PACK")
        assert "spatial/grid.gd" in bad_out or "MISSING MODULE IN PACK" in bad_out, bad_out
        print(f"PASS engine export fault ({layout}): missing module in export list failed on open", flush=True)

        # Data-driven story mechanics export list:
        # 1) Story with NO mechanics excludes all story/mechanics/*.gd and pulls no extra mechanic modules.
        srepo = work / f"story_mechs_{layout}"
        sproj = srepo if layout == "root" else srepo / "game"
        sproj.mkdir(parents=True)
        shutil.copy2(ROOT / "tools/play/engine.py", srepo / "engine.py")
        (sproj / "project.godot").write_text('config_version=5\n[application]\nconfig/name="StoryMechs"\n')
        run(sys.executable, srepo / "engine.py", "update", eng_repo, c2)
        (sproj / "main.gd").write_text('extends "res://addons/anka_world/story/story_game.gd"\n')
        (sproj / "data").mkdir(parents=True)
        (sproj / "data/manifest.json").write_text(json.dumps({"languages": ["en"]}))
        plain_info = json.loads(run(sys.executable, srepo / "engine.py", "modules", "--json"))
        assert "story" in plain_info["used_modules"], plain_info["used_modules"]
        assert "horses" not in plain_info["used_modules"] and "fighting" not in plain_info["used_modules"], plain_info["used_modules"]
        assert "addons/anka_world/story/mechanics/climb.gd" in plain_info["exclude_entries"], plain_info["exclude_entries"]
        # 2) Story naming {"climb": true} keeps climb.gd + mechanic.gd and excludes unused adapters.
        (sproj / "data/manifest.json").write_text(json.dumps({"languages": ["en"], "mechanics": {"climb": True}}))
        climb_info = json.loads(run(sys.executable, srepo / "engine.py", "modules", "--json"))
        assert "story/mechanics/climb.gd" in climb_info["used_files"] and "story/mechanics/mechanic.gd" in climb_info["used_files"], climb_info["used_files"]
        assert "walking" in climb_info["used_modules"] and "horses" not in climb_info["used_modules"], climb_info["used_modules"]
        assert "addons/anka_world/story/mechanics/climb.gd" not in climb_info["exclude_entries"], climb_info["exclude_entries"]
        # 3) Story naming {"drive": true} keeps drive.gd + streets/vehicles/people and excludes climb.gd.
        (sproj / "data/manifest.json").write_text(json.dumps({"languages": ["en"], "mechanics": {"drive": True}}))
        drive_info = json.loads(run(sys.executable, srepo / "engine.py", "modules", "--json"))
        assert "story/mechanics/drive.gd" in drive_info["used_files"], drive_info["used_files"]
        assert "vehicles" in drive_info["used_modules"] and "streets" in drive_info["used_modules"], drive_info["used_modules"]
        assert "addons/anka_world/story/mechanics/climb.gd" in drive_info["exclude_entries"], drive_info["exclude_entries"]
        assert "addons/anka_world/story/mechanics/drive.gd" not in drive_info["exclude_entries"], drive_info["exclude_entries"]
        # 4) Story naming {"horse": true} keeps horse.gd + horses module and excludes drive.gd.
        (sproj / "data/manifest.json").write_text(json.dumps({"languages": ["en"], "mechanics": {"horse": True}}))
        horse_info = json.loads(run(sys.executable, srepo / "engine.py", "modules", "--json"))
        assert "story/mechanics/horse.gd" in horse_info["used_files"], horse_info["used_files"]
        assert "horses" in horse_info["used_modules"] and "vehicles" not in horse_info["used_modules"], horse_info["used_modules"]
        assert "addons/anka_world/story/mechanics/drive.gd" in horse_info["exclude_entries"], horse_info["exclude_entries"]
        assert "addons/anka_world/story/mechanics/horse.gd" not in horse_info["exclude_entries"], horse_info["exclude_entries"]
        # 5) Story naming {"fight": true} keeps fight.gd + fighting module and excludes horse.gd.
        (sproj / "data/manifest.json").write_text(json.dumps({"languages": ["en"], "mechanics": {"fight": True}}))
        fight_info = json.loads(run(sys.executable, srepo / "engine.py", "modules", "--json"))
        assert "story/mechanics/fight.gd" in fight_info["used_files"], fight_info["used_files"]
        assert "fighting" in fight_info["used_modules"] and "horses" not in fight_info["used_modules"], fight_info["used_modules"]
        assert "addons/anka_world/story/mechanics/horse.gd" in fight_info["exclude_entries"], fight_info["exclude_entries"]
        assert "addons/anka_world/story/mechanics/fight.gd" not in fight_info["exclude_entries"], fight_info["exclude_entries"]
        # 6) Story naming {"stealth": true} keeps stealth.gd + stealth module and excludes fight.gd.
        (sproj / "data/manifest.json").write_text(json.dumps({"languages": ["en"], "mechanics": {"stealth": True}}))
        stealth_info = json.loads(run(sys.executable, srepo / "engine.py", "modules", "--json"))
        assert "story/mechanics/stealth.gd" in stealth_info["used_files"], stealth_info["used_files"]
        assert "stealth" in stealth_info["used_modules"] and "fighting" not in stealth_info["used_modules"], stealth_info["used_modules"]
        assert "addons/anka_world/story/mechanics/fight.gd" in stealth_info["exclude_entries"], stealth_info["exclude_entries"]
        assert "addons/anka_world/story/mechanics/stealth.gd" not in stealth_info["exclude_entries"], stealth_info["exclude_entries"]
        print(f"PASS engine story mechanics ({layout}): data-declared mechanics included, unused adapters excluded", flush=True)


def test_draw(work, save_picture=None):
    # 1. macOS pass-through: does nothing but call Godot with the exact args.
    stub_log = work / "mac_stub.txt"
    stub = work / "mac_godot.sh"
    stub.write_text(f'#!/bin/sh\nprintf "%s\\n" "$@" > "{stub_log}"\nexit 0\n')
    stub.chmod(0o755)
    old_godot = os.environ.get("GODOT")
    os.environ["GODOT"] = str(stub)
    try:
        rc = draw_tool.main(
            ["--draw-speed", "--path", "/tmp/x", "--script", "numbers.gd", "--", "--foo"],
            platform_name="darwin",
        )
        assert rc == 0, rc
        assert stub_log.read_text().splitlines() == ["--path", "/tmp/x", "--script", "numbers.gd", "--", "--foo"]
    finally:
        if old_godot is None:
            os.environ.pop("GODOT", None)
        else:
            os.environ["GODOT"] = old_godot
    print("PASS draw macOS pass-through: calls Godot directly without wrapping or refusing")

    if not sys.platform.startswith("linux"):
        print("SKIP draw Linux Lavapipe test: not on Linux")
        return
    if not shutil.which("xvfb-run") or not draw_tool.find_lavapipe_icd():
        print("SKIP draw Linux Lavapipe test: xvfb or mesa-vulkan-drivers is not installed")
        return

    env_headless = {k: v for k, v in os.environ.items() if k not in ("DISPLAY", "WAYLAND_DISPLAY")}
    env_headless["GODOT"] = GODOT

    # 2. Refuses speed measurements under software Vulkan.
    ref_out = run(
        sys.executable, ROOT / "tools/play/draw.py",
        "--path", ROOT, "--script", ROOT / "tools/play/numbers.gd",
        env=env_headless, bad="refused speed measurement",
    )
    assert "Lavapipe" in ref_out, ref_out
    run(
        sys.executable, ROOT / "tools/play/draw.py",
        "--draw-speed", "--path", ROOT, "--script", "res://tests/smoke.gd",
        env=env_headless, bad="refused speed measurement",
    )
    print("PASS draw speed refusal: refuses software Vulkan as a speed measurement")

    # 3. Draw real pictures without DISPLAY in both layouts (root and game/), plus check.py and blank fault.
    draw_script = (
        'extends SceneTree\n'
        'func _initialize() -> void:\n'
        '\t_run.call_deferred()\n'
        'func _run() -> void:\n'
        '\tvar args := OS.get_cmdline_user_args()\n'
        '\tvar out_dir := args[args.find("--pictures") + 1]\n'
        '\tvar mode := "real"\n'
        '\tif "--blank" in args:\n'
        '\t\tmode = "blank"\n'
        '\tDirAccess.make_dir_recursive_absolute(out_dir)\n'
        '\tvar vp := SubViewport.new()\n'
        '\tvp.size = Vector2i(320, 200)\n'
        '\tvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS\n'
        '\troot.add_child(vp)\n'
        '\tvar world := Node3D.new()\n'
        '\tvp.add_child(world)\n'
        '\tvar env := WorldEnvironment.new()\n'
        '\tvar e := Environment.new()\n'
        '\te.background_mode = Environment.BG_SKY\n'
        '\tvar sky := Sky.new()\n'
        '\tsky.sky_material = ProceduralSkyMaterial.new()\n'
        '\te.sky = sky\n'
        '\tenv.environment = e\n'
        '\tworld.add_child(env)\n'
        '\tvar sun := DirectionalLight3D.new()\n'
        '\tsun.rotation_degrees = Vector3(-45, 30, 0)\n'
        '\tworld.add_child(sun)\n'
        '\tvar mesh_inst := MeshInstance3D.new()\n'
        '\tvar box := BoxMesh.new()\n'
        '\tbox.size = Vector3(1.6, 1.2, 1.6)\n'
        '\tmesh_inst.mesh = box\n'
        '\tvar mat := StandardMaterial3D.new()\n'
        '\tmat.albedo_color = Color(0.85, 0.28, 0.18)\n'
        '\tmesh_inst.material_override = mat\n'
        '\tmesh_inst.rotation_degrees = Vector3(12, 32, 0)\n'
        '\tworld.add_child(mesh_inst)\n'
        '\tvar ground := MeshInstance3D.new()\n'
        '\tvar plane := PlaneMesh.new()\n'
        '\tplane.size = Vector2(20, 20)\n'
        '\tground.mesh = plane\n'
        '\tground.position = Vector3(0, -0.6, 0)\n'
        '\tvar gmat := StandardMaterial3D.new()\n'
        '\tgmat.albedo_color = Color(0.28, 0.52, 0.34)\n'
        '\tground.material_override = gmat\n'
        '\tworld.add_child(ground)\n'
        '\tvar cam := Camera3D.new()\n'
        '\tcam.position = Vector3(0, 1.2, 4.2)\n'
        '\tworld.add_child(cam)\n'
        '\tcam.look_at(Vector3(0, 0.1, 0), Vector3.UP)\n'
        '\tcam.current = true\n'
        '\tfor _i in 4:\n'
        '\t\tawait process_frame\n'
        '\tRenderingServer.force_draw(false)\n'
        '\tvar img := vp.get_texture().get_image()\n'
        '\tif mode == "blank":\n'
        '\t\timg = Image.create(320, 200, false, Image.FORMAT_RGB8)\n'
        '\t\timg.fill(Color.BLACK)\n'
        '\tvar path := out_dir.path_join("shot.png")\n'
        '\tvar err := img.save_png(path)\n'
        '\tassert(err == OK)\n'
        '\tprint("DRAW SHOT OK ", path)\n'
        '\tquit(0)\n'
    )

    for layout in ("root", "game"):
        repo = work / f"draw_{layout}"
        proj = repo if layout == "root" else repo / "game"
        tests_dir = repo / "tests"
        proj.mkdir(parents=True)
        tests_dir.mkdir(exist_ok=True)
        (proj / "project.godot").write_text(
            'config_version=5\n'
            '[application]\n'
            'config/name="DrawTest"\n'
            '[rendering]\n'
            'renderer/rendering_method="forward_plus"\n'
        )
        (tests_dir / "shot.gd").write_text(draw_script)
        pics = work / f"pics_{layout}"

        # Direct draw.py run without DISPLAY.
        t0 = time.perf_counter()
        out = run(
            sys.executable, ROOT / "tools/play/draw.py",
            "--path", proj, "--script", tests_dir / "shot.gd",
            "--", "--pictures", pics,
            env=env_headless,
        )
        dt = time.perf_counter() - t0
        assert "DRAW SHOT OK" in out, out
        assert "draw.py: card =" in out and "llvmpipe" in out.lower(), out
        assert "software renderer: not a measurement of speed" in out, out
        assert "verified 1 real picture(s)" in out, out
        assert (pics / "shot.png").is_file()
        if save_picture and layout == "root":
            Path(save_picture).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(pics / "shot.png", save_picture)
        print(f"PASS draw ({layout}): drew real 3D picture with Lavapipe without DISPLAY in {dt:.2f} s")

        # Fault: blank picture written -> draw.py MUST reject via verify_views.py!
        blank_pics = work / f"pics_blank_{layout}"
        run(
            sys.executable, ROOT / "tools/play/draw.py",
            "--path", proj, "--script", tests_dir / "shot.gd",
            "--", "--pictures", blank_pics, "--blank",
            env=env_headless, bad="blank or flat frame",
        )
        print(f"PASS draw fault ({layout}): blank picture rejected by verify_views.py")

        # check.py integration with `"draw": true` in checks.json.
        chk_pics = work / f"chk_pics_{layout}"
        checks_json = tests_dir / "checks.json"
        checks_json.write_text(json.dumps({
            "project": ".." if layout == "root" else "../game",
            "tests": [{
                "name": "shot",
                "draw": True,
                "args": ["--pictures", str(chk_pics)],
                "passed": "^DRAW SHOT OK",
                "seconds": 600,
            }],
        }))
        chk_out = run(sys.executable, ROOT / "tools/play/check.py", checks_json, env=env_headless)
        assert "1 checks passed" in chk_out and (chk_pics / "shot.png").is_file(), chk_out
        print(f"PASS check.py + draw ({layout}): checks.json row with draw=true passed without DISPLAY")


def test_store_layouts(work):
    """Verify store.py offline + mirror works identically in root and game/ layouts."""
    for layout in ("root", "game"):
        repo = work / f"store_{layout}"
        data_rel = "data/heavy" if layout == "root" else "game/data/heavy"
        (repo / data_rel).mkdir(parents=True)
        (repo / data_rel / "mesh.bin").write_bytes(b"bin-data-" * 500)
        mirror = work / f"store_mirror_{layout}"
        mirror.mkdir()
        book = repo / "store.json"
        run(sys.executable, ROOT / "tools/play/store.py", "put", book, "heavy", data_rel, "--store", mirror)
        clone = work / f"store_clone_{layout}"
        clone.mkdir()
        shutil.copy2(book, clone / "store.json")
        cache = work / f"store_cache_{layout}"
        run(sys.executable, ROOT / "tools/play/store.py", "get", clone / "store.json", "--offline", "--mirror", mirror, "--cache", cache)
        assert (clone / data_rel / "mesh.bin").read_bytes() == b"bin-data-" * 500
    print("PASS store layouts: offline mirror works in root and game/ layouts")


def test_files_and_resume(work):
    """Verify tools/play/files.py (SINGLE_FILES.md + faults) and check.py --resume."""
    # 1. Real docs/SINGLE_FILES.md passes against real loads/includes/imports.
    out = run(sys.executable, ROOT / "tools/play/files.py")
    assert "FILES OK:" in out, out
    # Fault: omitting surface.gd from walking/ground.gd fails.
    run(sys.executable, ROOT / "tools/play/files.py", "--check-set", "addons/anka_world/walking/ground.gd",
        bad="addons/anka_world/walking/surface.gd")
    # Fault: omitting ../underfoot.gd from walking/walker.gd fails.
    run(sys.executable, ROOT / "tools/play/files.py", "--check-set", "addons/anka_world/walking/walker.gd",
        bad="addons/anka_world/underfoot.gd")
    # Fault: omitting cloth.gdshaderinc from handling/drape.gdshader fails.
    run(sys.executable, ROOT / "tools/play/files.py", "--check-set", "addons/anka_world/handling/drape.gdshader",
        bad="cloth.gdshaderinc")
    # Fault: invented doc missing a companion file fails.
    bad_doc = work / "bad_single_files.md"
    bad_doc.write_text(
        "# Test\n\n| Bundle | Layout | Files |\n| --- | --- | --- |\n"
        "| `broken` | flat | `addons/anka_world/walking/walker.gd` |\n"
    )
    run(sys.executable, ROOT / "tools/play/files.py", "--doc", bad_doc, bad="underfoot.gd")
    # --needs prints full transitive closure including underfoot.gd.
    needs = run(sys.executable, ROOT / "tools/play/files.py", "--needs", "addons/anka_world/walking/walker.gd")
    assert "addons/anka_world/underfoot.gd" in needs and "addons/anka_world/walking/walker.gd" in needs, needs
    print("PASS files.py: docs/SINGLE_FILES.md verified and missing companion faults caught")

    # 2. check.py --resume: skips unchanged passing steps, retries failed steps, re-runs on input change & --again.
    repo = work / "resume_repo"
    proj = repo / "game"
    tests_dir = repo / "tests"
    ev_dir = repo / "evidence"
    proj.mkdir(parents=True)
    tests_dir.mkdir(parents=True)
    data_file = proj / "data.txt"
    data_file.write_text("v1")
    counter = repo / "runs.txt"
    flag = repo / "fail_second"
    flag.write_text("1")
    helper = tests_dir / "step_cmd.py"
    helper.write_text(
        "import sys\nfrom pathlib import Path\n"
        "name, counter, flag, leaf = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]), Path(sys.argv[4])\n"
        "with counter.open('a') as f: f.write(name + '\\n')\n"
        "if name == 'second' and flag.exists():\n"
        "    print('STEP FAILED')\n"
        "    sys.exit(1)\n"
        "leaf.write_text(name)\n"
        "print(f'STEP {name} OK')\n"
    )
    leaf1 = repo / "leaf1.txt"
    leaf2 = repo / "leaf2.txt"
    checks_json = tests_dir / "checks.json"
    checks_json.write_text(json.dumps({
        "project": "../game",
        "tests": [
            {"name": "first", "cmd": [sys.executable, str(helper), "first", str(counter), str(flag), str(leaf1)],
             "promises": ["^STEP first OK$"], "leaves": [str(leaf1)]},
            {"name": "second", "cmd": [sys.executable, str(helper), "second", str(counter), str(flag), str(leaf2)],
             "promises": ["^STEP second OK$"], "leaves": [str(leaf2)]},
        ],
    }))
    # Run 1: first passes, second fails.
    run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir, bad="Failed: second")
    assert counter.read_text().splitlines() == ["first", "second"]
    # Run 2 (second now fixed): first is kept (skipped!), second is retried and passes.
    flag.unlink()
    out2 = run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir)
    assert "kept first" in out2 and "1 kept" in out2, out2
    assert counter.read_text().splitlines() == ["first", "second", "second"]
    # Run 3 (nothing changed): both kept, neither executed.
    out3 = run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir)
    assert "2 kept" in out3, out3
    assert counter.read_text().splitlines() == ["first", "second", "second"]
    # Run 4 (missing leaf invalidates cache for first).
    leaf1.unlink()
    out4 = run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir)
    assert "kept second" in out4 and leaf1.is_file(), out4
    assert counter.read_text().splitlines() == ["first", "second", "second", "first"]
    # Run 5 (input file changed): both re-run!
    data_file.write_text("v2")
    run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir)
    assert counter.read_text().splitlines() == ["first", "second", "second", "first", "first", "second"]
    # Run 6 (--again): forces full re-run even when unchanged.
    run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir, "--again")
    assert len(counter.read_text().splitlines()) == 8
    leaf1.write_text("damaged")
    (ev_dir / "second.log").unlink()
    result = run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir)
    assert "kept" not in result and leaf1.read_text() == "first" and (ev_dir / "second.log").is_file(), result
    helper.write_text("raise SystemExit(1)\n")
    run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir, bad="Failed: first, second")
    # When only the command is left to run, {project} must still denote a disposable copy.
    (proj / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Original"\n')
    helper.write_text("import sys\nfrom pathlib import Path\n"
                      "p = Path(sys.argv[1])\n(p / 'data.txt').write_text('test')\n"
                      "assert 'Original' not in (p / 'project.godot').read_text()\n")
    checks_json.write_text(json.dumps({"project": "../game", "tests": [
        {"name": "isolated", "cmd": [sys.executable, str(helper), "{project}"]}]}))
    run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir)
    assert data_file.read_text() == "v2"
    # A cmd row that prints a Godot script/shader error and exits 0 must fail and never be cached as passed.
    helper.write_text("print('SCRIPT ERROR: broken')\nprint('STEP errcmd OK')\n")
    checks_json.write_text(json.dumps({"project": "../game", "tests": [
        {"name": "errcmd", "cmd": [sys.executable, str(helper)], "promises": ["^STEP errcmd OK$"]}]}))
    run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir, bad="printed an error")
    run(sys.executable, ROOT / "tools/play/check.py", checks_json, "--resume", ev_dir, bad="printed an error")
    print("PASS check.py --resume: skips unchanged passes, retries failures, invalidates on missing leaf/input edit/--again")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--save-picture", type=Path, help="save a rendered Lavapipe PNG for visual inspection")
    parser.add_argument("--only", choices=("store", "lint", "engine", "draw", "files"), help="run only one section")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="play-tools-test-") as tmp:
        work = Path(tmp).resolve()
        if args.only in (None, "files"):
            test_files_and_resume(work)
        if args.only in (None, "store"):
            test_store_layouts(work)
        if args.only in (None, "lint"):
            test_lint(work)
        if args.only in (None, "engine"):
            eng_repo = work / "atum_engine"
            c1, c2 = make_mini_engine(eng_repo)
            test_engine_and_export(work, eng_repo, c1, c2)
        if args.only in (None, "draw"):
            test_draw(work, save_picture=args.save_picture)
    print("PASS play tools: files, resume, lint, draw, engine check/export-list and store in both layouts")


if __name__ == "__main__":
    main()
