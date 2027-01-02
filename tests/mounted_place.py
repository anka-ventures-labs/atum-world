#!/usr/bin/env python3
"""Invented-place test for addons/anka_world/place/mounted.gd.

    GODOT=/path/to/godot python3 tests/mounted_place.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = os.environ.get("GODOT", "godot")
sys.path.insert(0, str(ROOT / "tools/play"))
import engine  # noqa: E402


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=1) + "\n", encoding="utf-8")


def build_fixture(proj: Path) -> None:
    proj.mkdir(parents=True, exist_ok=True)
    (proj / "project.godot").write_text(
        'config_version=5\n\n'
        '[application]\n'
        'config/name="mounted-place-test"\n'
        'run/main_scene="res://main.tscn"\n'
        'boot_splash/show_image=false\n\n'
        '[rendering]\n'
        'renderer/rendering_method="gl_compatibility"\n',
        encoding="utf-8",
    )
    (proj / "main.tscn").write_text('[gd_scene format=3]\n\n[node name="Main" type="Node3D"]\n', encoding="utf-8")
    (proj / "addons").mkdir(exist_ok=True)
    os.symlink(ROOT / "addons" / "anka_world", proj / "addons" / "anka_world")
    shutil.copy(ROOT / "tests" / "anka_mounted_place.gd", proj / "anka_mounted_place.gd")
    shutil.copytree(ROOT / "starter/story/game/data", proj / "data")
    write_json(proj / "data/place.json", {"place": "hill_cedar", "mounted": {"rig": False}, "buildings": [
        {"id": "office", "anchors": {"desk": [1, 0, 2]}}
    ]})

    # Place A: harbor_slate (invented high-latitude basalt quay; unlike Ocean Park & California).
    a = proj / "places" / "harbor_slate"
    (a / "CREDITS.md").parent.mkdir(parents=True, exist_ok=True)
    (a / "CREDITS.md").write_text("# Harbor Slate\n\nInvented test fixture.\n", encoding="utf-8")
    write_json(a / "place.package.json", {
        "format": 1,
        "id": "harbor_slate",
        "holds": ["data", "built"],
        "engine": "0" * 40,
        "credits": "CREDITS.md",
    })
    write_json(a / "data" / "place.json", {
        "about": "Invented northern slate quay for mounted place tests",
        "latitude": {"value": 58.4, "from": "invented test"},
        "declination": {"value": -12.0, "from": "invented test"},
        "aerosol_depth": {"value": 0.12, "from": "invented test"},
        "hour": 16.5,
        "start": {"at": [0.0, 0.0, 12.0], "yaw": 0.0},
        "floors": [
            {"min_x": -40.0, "max_x": 40.0, "min_z": -40.0, "max_z": 40.0, "y": 0.0, "from": "invented quay"}
        ],
        "blocks": {
            "quay_bunker": {"at": [-18.0, 1.5, -18.0], "size": [4.0, 3.0, 4.0], "from": "invented quay"}
        },
        "far_country": {
            "ground_y": -0.05,
            "extent": 4000.0,
            "fields": {"block": [240.0, 200.0]},
            "rim": {"radius": 2000.0},
        },
    })
    write_json(a / "data" / "look.json", {
        "by_sun": [
            {"sun": -10.0, "exposure": 1.0, "dark": [0.0, 0.0, 0.0], "light": [1.0, 1.0, 1.0]},
            {"sun": 10.0, "exposure": 1.0, "dark": [0.0, 0.0, 0.0], "light": [1.0, 1.0, 1.0]},
        ],
        "rig": {"moon": 0.12, "moon_tone": [0.7, 0.8, 1.0]},
    })
    write_json(a / "data" / "landmarks.json", {
        "rows": [
            {
                "id": "slate_obelisk",
                "make": "monument",
                "at": [10.0, 5.0],
                "turn": 0.0,
                "wide": 2.4,
                "deep": 2.4,
                "high": 7.0,
                "tone": "5c646d",
                "light": "ffe4b8",
                "night": 1.0,
            },
            {
                "id": "quay_pillars",
                "make": "pillars",
                "from": [-12.0, -6.0],
                "to": [-4.0, -6.0],
                "radius": 0.35,
                "high": 4.2,
                "along": [1.0, 4.0, 7.0],
                "tone": "7a828a",
            },
        ]
    })
    write_json(a / "data" / "porches.json", {
        "rows": [
            {
                "id": "quay_canopy",
                "make": "canopy",
                "from": [-6.0, -10.0],
                "to": [6.0, -10.0],
                "at": 3.4,
                "thick": 0.22,
                "deep": 2.0,
                "tone": "4a525a",
                "light": "ffdba8",
                "downlights": {"first": 1.5, "every": 3.0, "wide": 0.2, "inset": 0.4},
                "throws": 2.0,
            }
        ]
    })
    write_json(a / "data" / "furniture.json", {
        "styles": {
            "quay_lamp": {"make": "lamp", "height": 5.2, "tone": "2c3238", "arm": 0.6},
            "quay_bench": {"make": "bench", "long": 1.8, "tone": "665c50"},
            "quay_bollard": {"make": "post", "high": 0.85, "radius": 0.09, "tone": "384048"},
        },
        "seen": {"quay_lamp": 240.0, "quay_bench": 140.0, "quay_bollard": 120.0},
    })
    write_json(a / "built" / "ground" / "set.json", {
        "set": {
            "quay_bench": [[-4.0, 0.0, 8.0, 0.0], [4.0, 0.0, 8.0, 0.0]],
            "quay_bollard": [[-8.0, 0.0, 4.0, 0.0], [-6.0, 0.0, 4.0, 0.0]],
        },
        "night": {"tone": "ffd9a8", "energy": 3.0, "range": 14.0},
    })
    write_json(a / "data" / "lamps.json", {
        "quay_lamp": [
            [-10.0, 0.0, 10.0, 0.0],
            [10.0, 0.0, 10.0, 3.14159],
            [-10.0, 0.0, -4.0, 0.0],
            [10.0, 0.0, -4.0, 3.14159],
        ]
    })
    write_json(a / "data" / "views.json", {
        "views": [
            {"id": "harbor-day", "at": [0.0, 1.7, 16.0], "look": [0.0, 2.0, 0.0], "hour": 11.0},
            {"id": "harbor-night", "at": [0.0, 1.7, 16.0], "look": [0.0, 2.0, 0.0], "hour": 22.0},
        ]
    })
    write_json(a / "data" / "stops.json", {
        "stops": [{"id": "ferry_slip", "at": [4.0, 0.0, -14.0]}]
    })

    # Place B: hill_cedar (minimal southern-hemisphere sibling place mounted beside Place A).
    b = proj / "places" / "hill_cedar"
    (b / "CREDITS.md").parent.mkdir(parents=True, exist_ok=True)
    (b / "CREDITS.md").write_text("# Hill Cedar\n\nInvented sibling fixture.\n", encoding="utf-8")
    write_json(b / "place.package.json", {
        "format": 1,
        "id": "hill_cedar",
        "shared": None,
        "holds": ["data"],
        "engine": "0" * 40,
        "credits": "CREDITS.md",
    })
    write_json(b / "data" / "place.json", {
        "latitude": {"value": -31.2, "from": "invented sibling"},
        "declination": {"value": 15.0, "from": "invented sibling"},
        "hour": 10.0,
        "start": {"at": [0.0, 0.0, 8.0], "yaw": 0.0},
        "floors": [{"min_x": -20.0, "max_x": 20.0, "min_z": -20.0, "max_z": 20.0, "y": 0.0, "from": "invented"}],
    })
    write_json(b / "data" / "landmarks.json", {
        "rows": [{"id": "cedar_cairn", "make": "monument", "at": [0.0, 0.0], "wide": 2.0, "high": 4.0, "tone": "9e8368"}]
    })

    # Bad fixtures for clear refusal checks.
    bad_fmt = proj / "places" / "bad_format"
    write_json(bad_fmt / "place.package.json", {"format": 99, "id": "bad_format", "holds": ["data"]})

    bad_id = proj / "places" / "bad_id"
    write_json(bad_id / "place.package.json", {"format": 1, "id": "wrong_name", "holds": ["data"]})

    write_json(proj / "places/needs_more/place.package.json", {"format": 1, "id": "needs_more", "holds": ["data"], "shared": ["assets/sand/grey"]})
    write_json(proj / "places/bad_shared/place.package.json", {"format": 1, "id": "bad_shared", "holds": ["data"], "shared": [42]})

    bad_json = proj / "places" / "bad_json"
    write_json(bad_json / "place.package.json", {"format": 1, "id": "bad_json", "holds": ["data"]})
    (bad_json / "data").mkdir(parents=True, exist_ok=True)
    (bad_json / "data" / "place.json").write_text("{broken json", encoding="utf-8")


def run_godot(proj: Path, *extra: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [GODOT, "--headless", "--path", str(proj), "--quit-after", "600", "--script", "anka_mounted_place.gd", "--", *extra],
        capture_output=True,
        text=True,
        timeout=180,
    )


def carried(tmp: Path) -> None:
    """A story game without a mounted place carries nothing of it: a browser would load all of that for nothing."""
    game = tmp / "story"
    shutil.copytree(ROOT / "starter/story/game", game)
    shutil.copytree(ROOT / "addons/anka_world", game / "addons/anka_world")
    row = next(f for f in game.rglob("place.json") if "addons" not in f.parts)
    plain = engine.trace_modules(game, game / "addons/anka_world")
    assert "place/mounted.gd" not in plain["used_files"], "a game without a place carries place/mounted.gd"
    write_json(row, {**json.loads(row.read_text()), "place": "harbor_slate"})
    placed = engine.trace_modules(game, game / "addons/anka_world")
    assert "place/mounted.gd" in placed["used_files"], "a game with a place does not carry place/mounted.gd"
    manifest = row.with_name("manifest.json")
    doc = json.loads(manifest.read_text())
    doc["files"].update(place="quay.json", mechanics="actions.json")
    write_json(manifest, doc)
    row.unlink()
    write_json(row.with_name("quay.json"), {"place": "harbor_slate", "buildings": [{"id": "pier"}],
                                           "mechanics": {"climb": True, "drive": False}})
    write_json(row.with_name("actions.json"), {"drive": True})
    used = engine.trace_modules(game, game / "addons/anka_world")["used_files"]
    missing = {"place/mounted.gd", "interior/rooms.gd", "story/mechanics/drive.gd", "story/mechanics/climb.gd"} - set(used)
    assert not missing, f"export dropped scripts from manifest.files: {missing}"
    print("engine files that a story game carries:", plain["kept_addon_files"], "and with a mounted place", placed["kept_addon_files"])


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="atum-mounted-place-") as tmp:
        carried(Path(tmp).resolve())
        proj = Path(tmp) / "game"
        build_fixture(proj)

        res = run_godot(proj, "main")
        out = res.stdout + res.stderr
        if res.returncode != 0 or "ANKA MOUNTED PLACE OK" not in out or re.search(r"ERROR:|leaked|RID.*in use", out, re.I):
            print(out, file=sys.stderr)
            return 1

        bad = run_godot(proj, "bad_data")
        bad_out = bad.stdout + bad.stderr
        expected_msgs = [
            "not mounted",
            "invalid place.package.json",
            "does not match folder",
            "malformed data/place.json",
            "engine.py add ENGINE assets/sand/grey",
            "invalid shared",
            "unknown part",
            "unknown quality",
        ]
        if bad.returncode != 0 or "ANKA MOUNTED BAD DATA OK" not in bad_out or "SCRIPT ERROR:" in bad_out:
            print(bad_out, file=sys.stderr)
            return 1
        for msg in expected_msgs:
            if msg not in bad_out:
                print(f"Missing expected refusal message {msg!r} in:\n{bad_out}", file=sys.stderr)
                return 1
        print("PASS mounted_place (present/absent parts, disable/replace, side-by-side, teardown/re-stand without leaks, walker+landmark solid, bad data refused)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
