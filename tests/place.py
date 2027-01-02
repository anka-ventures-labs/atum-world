"""Place packages: place.package.json, tools/play/place.py, Godot read-only loading, overlays, and Mac/Web exports.

    GODOT="/Applications/Godot 4.7.2.app/Contents/MacOS/Godot" python3 tests/place.py
"""
import io
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import zlib
from contextlib import redirect_stdout
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools/play"))

import engine  # noqa: E402
import package_mac  # noqa: E402
import place  # noqa: E402
import store  # noqa: E402

GODOT = os.environ.get("GODOT", "godot")


def run(*words, cwd=None, env=None, bad=None, timeout=180):
    done = subprocess.run([str(w) for w in words], cwd=cwd, env=env, capture_output=True, text=True, timeout=timeout)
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


def commit_all(folder, message="test", branch=None):
    git(folder, "add", "-A")
    git(folder, "commit", "-qm", message)
    sha = git(folder, "rev-parse", "HEAD")
    if branch:
        git(folder, "update-ref", "refs/remotes/origin/" + branch, sha)
    return sha


def tiny_png(w=8, h=8, rgb=(30, 120, 190)):
    raw = b"".join(b"\x00" + bytes(rgb) * w for _ in range(h))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw))
        + chunk(b"IEND", b"")
    )


def pck_entries(pck_bytes):
    """Parse a Godot 4.7.2 GDPC v4 PCK directory and return the set of stored paths."""
    assert pck_bytes[:4] == b"GDPC", "not a GDPC pack"
    version = struct.unpack_from("<I", pck_bytes, 4)[0]
    assert version in (2, 3, 4), f"unexpected PCK version {version}"
    flags = struct.unpack_from("<I", pck_bytes, 20)[0]
    if version >= 3:
        dir_offset = struct.unpack_from("<Q", pck_bytes, 32)[0]
    else:
        dir_offset = 104
    assert flags in (0, 2), f"unexpected PCK flags {flags}"
    count = struct.unpack_from("<I", pck_bytes, dir_offset)[0]
    at = dir_offset + 4
    names = set()
    for _ in range(count):
        nlen = struct.unpack_from("<I", pck_bytes, at)[0]
        at += 4
        name = pck_bytes[at:at + nlen].rstrip(b"\x00").decode("utf-8")
        at += nlen + 36  # offset(8) + size(8) + md5(16) + flags(4)
        names.add(name)
    return names


def write_atum_lock(game_root, commit_sha):
    (game_root / "atum.lock.json").write_text(
        json.dumps({
            "version": 2,
            "repository": engine.REPOSITORY,
            "commit": commit_sha,
            "trees": {"addons/anka_world": "game/addons/anka_world", "tools": "atum/tools"},
            "files": {},
        }, indent=1) + "\n"
    )


def say_place(*words):
    with redirect_stdout(io.StringIO()) as out:
        code = place.main([str(w) for w in words])
    return code, out.getvalue()


def refused_place(expected, *words):
    try:
        say_place(*words)
    except (place.PlaceError, engine.Pin, store.Trouble, OSError) as err:
        assert expected in str(err), (expected, str(err))
    else:
        raise AssertionError(f"Expected failure containing {expected!r} for {words}")


TINY_WEBP = (
    b"RIFF\x1e\x00\x00\x00WEBPVP8L\x11\x00\x00\x00/"
    b"\x03\xc0\x00\x00\x07P\xbcj\x15\xaa\xff\x81\x88\xe8\x7f\x00\x00"
)


def make_stretch_files(folder, *, height=12.0, x0=-192, z0=-192, wide=13, rows=13, cell=32.0):
    """Write minimal valid onward/stretch.gd + streets/town.gd files for an invented stretch."""
    folder = Path(folder)
    town = folder / "town"
    town.mkdir(parents=True, exist_ok=True)
    points = wide * rows
    cells = (wide - 1) * (rows - 1)
    # Flat grid at `height`: all zero deltas + zero taken mask, deflate-compressed.
    (town / "land.bin").write_bytes(zlib.compress(bytes(points * 2 + cells)))
    (town / "town.json").write_text(json.dumps({
        "version": 1,
        "kerb": 0.15,
        "cell": 2.0,
        "section": 128.0,
        "slope": {},
        "sections": [],
        "land": {
            "file": "land.bin",
            "cell": cell,
            "x": x0,
            "z": z0,
            "columns": wide,
            "rows": rows,
            "unit": 0.01,
            "first": height,
        },
    }) + "\n")
    (town / "levels.bin").write_bytes(b"")
    (town / "walls.bin").write_bytes(b"")
    (town / "network.json").write_text(json.dumps({
        "side": "right",
        "lanes": [{
            "points": [0.0, height, -192.0, 0.0, height, 192.0],
            "width": 3.6,
            "clear": 3.6,
            "speed": 18.0,
            "next": [],
            "leave": True,
            "kind": "primary",
        }],
    }) + "\n")
    (folder / "ground.webp").write_bytes(TINY_WEBP)


def make_godot_project(proj_dir, name="place-test", with_addons=False):
    proj_dir.mkdir(parents=True, exist_ok=True)
    (proj_dir / "project.godot").write_text(
        'config_version=5\n\n'
        '[application]\n'
        f'config/name="{name}"\n'
        'run/main_scene="res://main.tscn"\n'
        'boot_splash/show_image=false\n\n'
        '[display]\n'
        'window/size/viewport_width=640\n'
        'window/size/viewport_height=360\n'
        'window/dpi/allow_hidpi=true\n\n'
        '[rendering]\n'
        'renderer/rendering_method="gl_compatibility"\n'
        'renderer/rendering_method.mobile="gl_compatibility"\n'
        'textures/vram_compression/import_etc2_astc=true\n'
        'textures/vram_compression/import_s3tc_bptc=true\n'
    )
    (proj_dir / "main.tscn").write_text('[gd_scene format=3]\n\n[node name="Main" type="Node3D"]\n')
    if with_addons:
        shutil.copytree(ROOT / "addons" / "anka_world", proj_dir / "addons" / "anka_world", dirs_exist_ok=True)
    else:
        (proj_dir / "addons" / "anka_world").mkdir(parents=True, exist_ok=True)
        shutil.copy(ROOT / "addons/anka_world/place.gd", proj_dir / "addons/anka_world/place.gd")
        shutil.copy(ROOT / "addons/anka_world/LICENSE", proj_dir / "addons/anka_world/LICENSE")
    shell_html = (ROOT / "tools/play/web/shell.html").resolve()
    (proj_dir / "export_presets.cfg").write_text(
        '[preset.0]\n'
        'name="macOS"\n'
        'platform="macOS"\n'
        'runnable=true\n'
        'export_filter="all_resources"\n'
        'include_filter="data/*.bin,data/*.txt,places/*.bin,places/*.txt,*CREDITS.md"\n'
        'exclude_filter="tests/*"\n'
        'export_path=""\n'
        '[preset.0.options]\n'
        'custom_template/release=""\n'
        'binary_format/architecture="universal"\n'
        'application/bundle_identifier="world.atum.place-test"\n'
        'application/short_version="0.1.0"\n'
        'application/version="1"\n'
        'application/high_res=true\n'
        'codesign/codesign=1\n'
        'notarization/notarization=0\n'
        'texture_format/s3tc_bptc=true\n'
        'texture_format/etc2_astc=true\n\n'
        '[preset.1]\n'
        'name="Web"\n'
        'platform="Web"\n'
        'runnable=true\n'
        'export_filter="all_resources"\n'
        'include_filter="data/*.bin,data/*.txt,places/*.bin,places/*.txt,*CREDITS.md"\n'
        'exclude_filter="tests/*"\n'
        'export_path=""\n'
        '[preset.1.options]\n'
        'variant/thread_support=false\n'
        'vram_texture_compression/for_desktop=true\n'
        'vram_texture_compression/for_mobile=true\n'
        f'html/custom_html_shell="{shell_html}"\n'
    )


def godot_template_version():
    """Return the Godot export-template folder name (e.g. '4.7.2.stable')."""
    try:
        done = subprocess.run([GODOT, "--version"], capture_output=True, text=True, timeout=30)
        if done.returncode == 0:
            m = re.match(r"^(\d+\.\d+(?:\.\d+)?\.(?:stable|rc\d*|beta\d*|alpha\d*|dev\d*))", done.stdout.strip())
            if m:
                return m.group(1)
    except (OSError, subprocess.TimeoutExpired):
        pass
    return "4.7.2.stable"


def template_search_dirs(version=None, env=None, platform=None, home=None):
    """Candidate directories where Godot stores export templates for this platform."""
    ver = version or godot_template_version()
    env = os.environ if env is None else env
    plat = sys.platform if platform is None else platform
    home_path = Path.home() if home is None else Path(home)
    if plat == "darwin":
        return [home_path / "Library/Application Support/Godot/export_templates" / ver]
    if plat == "win32":
        dirs = []
        appdata = (env.get("APPDATA") or "").strip()
        if appdata:
            dirs.append(Path(appdata) / "Godot/export_templates" / ver)
        fallback = home_path / "AppData/Roaming/Godot/export_templates" / ver
        if fallback not in dirs:
            dirs.append(fallback)
        return dirs
    dirs = []
    xdg = (env.get("XDG_DATA_HOME") or "").strip()
    if xdg:
        dirs.append(Path(xdg) / "godot/export_templates" / ver)
    fallback = home_path / ".local/share/godot/export_templates" / ver
    if fallback not in dirs:
        dirs.append(fallback)
    return dirs


def find_templates_dir(version=None, env=None, platform=None, home=None):
    """Return the populated Godot export templates directory, or the primary search path."""
    candidates = template_search_dirs(version=version, env=env, platform=platform, home=home)
    for d in candidates:
        if d.is_dir() and any(d.iterdir()):
            return d
    for d in candidates:
        if d.is_dir():
            return d
    return candidates[0]


def export_summary_line(tried, left_out):
    tried_list = ", ".join(tried) if tried else "none"
    left_out_list = ", ".join(left_out) if left_out else "none"
    return f"PASS place packages end to end (exports tried: {len(tried)} [{tried_list}]; left out: {len(left_out)} [{left_out_list}])"


def test_export_template_discovery(work):
    fake_home = work / "fake-home"
    fake_xdg = work / "fake-xdg"
    ver = "4.7.2.stable"

    local_tpl = fake_home / ".local/share/godot/export_templates" / ver
    local_tpl.mkdir(parents=True)
    (local_tpl / "web_nothreads_release.zip").write_bytes(b"zip")

    # Linux with unset XDG_DATA_HOME finds ~/.local/share/godot/export_templates/<ver>.
    assert find_templates_dir(version=ver, env={}, platform="linux", home=fake_home) == local_tpl

    # Linux with XDG_DATA_HOME pointing to an empty/missing dir falls back to ~/.local/share.
    empty_xdg = work / "empty-xdg"
    empty_xdg.mkdir()
    assert find_templates_dir(version=ver, env={"XDG_DATA_HOME": str(empty_xdg)}, platform="linux", home=fake_home) == local_tpl

    # Linux with XDG_DATA_HOME populated prefers XDG_DATA_HOME over ~/.local/share.
    xdg_tpl = fake_xdg / "godot/export_templates" / ver
    xdg_tpl.mkdir(parents=True)
    (xdg_tpl / "web_nothreads_release.zip").write_bytes(b"zip")
    assert find_templates_dir(version=ver, env={"XDG_DATA_HOME": str(fake_xdg)}, platform="linux", home=fake_home) == xdg_tpl

    # macOS still uses ~/Library/Application Support/Godot/export_templates/<ver>.
    mac_tpl = fake_home / "Library/Application Support/Godot/export_templates" / ver
    assert find_templates_dir(version=ver, env={"XDG_DATA_HOME": str(fake_xdg)}, platform="darwin", home=fake_home) == mac_tpl

    # Summary line counts and names both tried and left-out exports plainly.
    s1 = export_summary_line(["Web"], ["Mac: not macOS"])
    assert "exports tried: 1 [Web]" in s1 and "left out: 1 [Mac: not macOS]" in s1, s1
    s2 = export_summary_line(["Web", "Mac"], [])
    assert "exports tried: 2 [Web, Mac]" in s2 and "left out: 0 [none]" in s2, s2
    s3 = export_summary_line([], ["Web: missing", "Mac: not macOS"])
    assert "exports tried: 0 [none]" in s3 and "left out: 2 [Web: missing, Mac: not macOS]" in s3, s3
    print("PASS Godot export template discovery (XDG_DATA_HOME, ~/.local/share, macOS) and export summary")


def test_shared_folders(work):
    """A place names the folders of Atum World that it draws with; a game that lacks them is told, and given them."""
    world = work / "shared-world"
    run("git", "init", "-q", world)
    git(world, "remote", "add", "origin", engine.REPOSITORY)
    for at, said in {"assets/plants/reed/leaf.txt": "reed", "assets/sand/grey/grain.txt": "grey", "addons/anka_world/mark.gd": "extends RefCounted",
            "tools/play/engine.py": Path(engine.__file__).read_text()}.items():
        (world / at).parent.mkdir(parents=True, exist_ok=True)
        (world / at).write_text(said + "\n")
    sha = commit_all(world, "world", branch="main")
    fen = work / "place-reed-fen"
    run("git", "init", "-q", fen)
    (fen / "data").mkdir()
    (fen / "data/place.json").write_text("{}\n")
    (fen / "CREDITS.md").write_text("Invented.\n")
    said = {"format": 1, "id": "reed_fen", "holds": ["data"], "engine": sha, "credits": "CREDITS.md"}
    wrong = []
    for shared, why in (("assets/sand", "'shared' must be"), (["addons/anka_world"], "'shared' must be"), (["assets/../tools"], "no path below")):
        (fen / "place.package.json").write_text(json.dumps({**said, "shared": shared}))
        wrong.append((commit_all(fen, "wrong", branch="main"), why))
    (fen / "place.package.json").write_text(json.dumps({**said, "shared": ["assets/plants/reed", "assets/sand/grey"]}))
    right = commit_all(fen, "right", branch="main")
    for front in ("game/", ""):
        game = work / ("shared-game" if front else "shared-root")
        (game / front).mkdir(parents=True)
        (game / front / "project.godot").write_text("config_version=5\n")
        write_atum_lock(game, sha)
        if not front:
            lock = game / "atum.lock.json"
            lock.write_text(lock.read_text().replace("game/addons", "addons"))
        shutil.copy(engine.__file__, game / "engine.py")
        for one, why in wrong:
            refused_place(why, "take", fen, one, "--root", game)
        _, out = say_place("take", fen, right, "--root", game)
        assert "engine.py add ENGINE assets/plants/reed assets/sand/grey" in out, out
        (game / front / "assets/plants/reed").mkdir(parents=True)
        (game / front / "assets/plants/reed/leaf.txt.import").write_text("left behind by Godot")
        refused_place("engine.py add ENGINE assets/plants/reed assets/sand/grey", "check", "--root", game)
        # Already up to date, and brought all the same.
        _, out = say_place("take", fen, right, "--engine", world, "--root", game)
        assert "already up to date" in out and "Brought from Atum World" in out, out
        assert (game / front / "assets/sand/grey/grain.txt").read_text() == "grey\n"
        say_place("check", "--root", game)
        _, out = say_place("take", fen, right, "--engine", world, "--root", game)
        assert "Brought" not in out, out
    custom = work / "custom-game"
    (custom / "game").mkdir(parents=True)
    (custom / "game/project.godot").write_text("config_version=5\n")
    write_atum_lock(custom, sha)
    shutil.copy(engine.__file__, custom / "engine.py")
    run(sys.executable, custom / "engine.py", "add", world, "assets/plants/reed", "game/local/reeds")
    original = custom / "game/local/reeds/leaf.txt"
    assert original.read_text() == "reed\n"
    refused_place("game/local/reeds", "take", fen, right, "--engine", world, "--root", custom)
    assert original.read_text() == "reed\n" and not (custom / "game/places/reed_fen").exists()
    print("PASS a place's shared folders: named, checked and brought, with the project in game/ and at the root")


def main():
    with tempfile.TemporaryDirectory(prefix="atum-place-test-") as tmp:
        work = Path(tmp).resolve()
        test_export_template_discovery(work)
        test_shared_folders(work)

        # --- Synthetic Atum World history: eng_v1 -> eng_v2, plus unrelated eng_other ---
        eng_repo = work / "atum-world"
        run("git", "init", "-q", eng_repo)
        (eng_repo / "README.md").write_text("v1\n")
        eng_v1 = commit_all(eng_repo, "eng v1", branch="main")
        (eng_repo / "README.md").write_text("v2\n")
        eng_v2 = commit_all(eng_repo, "eng v2", branch="main")
        git(eng_repo, "checkout", "--orphan", "other-engine")
        git(eng_repo, "rm", "-rfq", ".")
        (eng_repo / "README.md").write_text("unrelated\n")
        eng_other = commit_all(eng_repo, "eng other")

        shelf = work / "store-shelf"
        shelf.mkdir()

        # --- Invented Place A: salt_bay (Git text/scene/texture + store.py binary pack) ---
        salt_repo = work / "place-salt-bay"
        run("git", "init", "-q", salt_repo)
        git(salt_repo, "remote", "add", "origin", "https://github.com/example/place-salt-bay.git")
        for sub in ("data", "assets", "scenes", "built", "built_props", "sources", "tests"):
            (salt_repo / sub).mkdir(parents=True)
        (salt_repo / "CREDITS.md").write_text("# Salt Bay Credits\n\nInvented harbour fixture (CC0).\n")
        (salt_repo / "data/info.json").write_text(json.dumps({"name": "Salt Bay", "tide_m": 1.4, "rev": 1}) + "\n")
        (salt_repo / "data/doors.json").write_text(json.dumps({
            "north_gate": {"open": True, "width_m": 2.4},
            "boathouse": {"open": True, "note": "public slipway"},
            "old_shed": {"open": True},
        }) + "\n")
        (salt_repo / "assets/swatch.png").write_bytes(tiny_png(8, 8, (40, 150, 210)))
        (salt_repo / "assets/banner.png").write_bytes(tiny_png(8, 8, (200, 60, 40)))
        (salt_repo / "assets/old.png").write_bytes(tiny_png(8, 8, (90, 90, 90)))
        (salt_repo / "scenes/beacon.tscn").write_text(
            '[gd_scene format=3]\n\n'
            '[ext_resource type="Texture2D" path="res://places/salt_bay/assets/swatch.png" id="1"]\n\n'
            '[sub_resource type="StandardMaterial3D" id="2"]\n'
            'albedo_texture = ExtResource("1")\n\n'
            '[sub_resource type="BoxMesh" id="3"]\n'
            'material = SubResource("2")\n\n'
            '[node name="Beacon" type="MeshInstance3D"]\n'
            'mesh = SubResource("3")\n'
        )
        # Dev-only files NOT listed in holds (must stay out of games).
        (salt_repo / "sources/survey.raw").write_bytes(b"RAW-SURVEY-NOT-IN-GAME")
        (salt_repo / "tests/check_salt.txt").write_text("place-only test\n")
        # Heavy built files packed through store.py in two separate packs and kept out of Git.
        (salt_repo / ".gitignore").write_text("built/\nbuilt_props/\n")
        (salt_repo / "built/height.bin").write_bytes(b"SALT-HEIGHT-V1" * 64)
        (salt_repo / "built/tiles.txt").write_text("tile_0_0\ntile_0_1\n")
        (salt_repo / "built_props/lamp.bin").write_bytes(b"SALT-LAMP-STABLE" * 64)
        with redirect_stdout(io.StringIO()):
            assert store.main(["put", str(salt_repo / "store.json"), "terrain", "built", "--store", str(shelf)]) == 0
            assert store.main(["put", str(salt_repo / "store.json"), "props", "built_props", "--store", str(shelf)]) == 0
        (salt_repo / "place.package.json").write_text(json.dumps({
            "format": 1,
            "id": "salt_bay",
            "holds": ["data", "assets", "scenes"],
            "engine": eng_v1,
            "credits": "CREDITS.md",
            "store": "store.json",
        }, indent=1) + "\n")
        salt_c1 = commit_all(salt_repo, "salt bay v1", branch="main")

        # Salt Bay commit 2: updated JSON/asset/terrain pack, removed old.png, UNCHANGED props pack, needs eng_v2.
        (salt_repo / "data/info.json").write_text(json.dumps({"name": "Salt Bay", "tide_m": 1.8, "rev": 2}) + "\n")
        (salt_repo / "data/doors.json").write_text(json.dumps({
            "north_gate": {"open": True, "width_m": 2.4},
            "boathouse": {"open": True, "note": "repaired slipway"},
            "old_shed": {"open": True},
            "south_gate": {"open": True, "width_m": 3.0},
        }) + "\n")
        (salt_repo / "data/extra_v2.json").write_text('{"buoys": 3}\n')
        (salt_repo / "assets/banner.png").write_bytes(tiny_png(8, 8, (20, 180, 70)))
        (salt_repo / "assets/old.png").unlink()
        (salt_repo / "built/height.bin").write_bytes(b"SALT-HEIGHT-V2" * 64)
        with redirect_stdout(io.StringIO()):
            assert store.main(["put", str(salt_repo / "store.json"), "terrain", "built", "--store", str(shelf)]) == 0
        (salt_repo / "place.package.json").write_text(json.dumps({
            "format": 1,
            "id": "salt_bay",
            "holds": ["data", "assets", "scenes"],
            "engine": eng_v2,
            "credits": "CREDITS.md",
            "store": "store.json",
        }, indent=1) + "\n")
        salt_c2 = commit_all(salt_repo, "salt bay v2", branch="main")

        # Working-tree dirty edit in place repo must NEVER leak into a take of salt_c1 or salt_c2.
        (salt_repo / "data/info.json").write_text('{"dirty": true}\n')

        # --- Invented Place B: chalk_ridge (text-only, no store.json) ---
        chalk_repo = work / "place-chalk-ridge"
        run("git", "init", "-q", chalk_repo)
        git(chalk_repo, "remote", "add", "origin", "https://github.com/example/place-chalk-ridge.git")
        (chalk_repo / "data").mkdir()
        (chalk_repo / "CREDITS.md").write_text("# Chalk Ridge Credits\n\nInvented ridge fixture (CC0).\n")
        (chalk_repo / "data/trail.json").write_text('{"length_m": 820, "surface": "chalk"}\n')
        (chalk_repo / "place.package.json").write_text(json.dumps({
            "format": 1,
            "id": "chalk_ridge",
            "holds": ["data"],
            "engine": eng_v1,
            "credits": "CREDITS.md",
        }, indent=1) + "\n")
        chalk_c1 = commit_all(chalk_repo, "chalk v1", branch="main")
        (chalk_repo / "data/trail.json").write_text('{"length_m": 940, "surface": "chalk"}\n')
        chalk_c2 = commit_all(chalk_repo, "chalk v2", branch="main")

        # --- Game 1: lantern_watch (standard game/ layout, engine eng_v2) ---
        game1 = work / "lantern-watch"
        make_godot_project(game1 / "game", "Lantern Watch")
        (game1 / "CREDITS.md").write_text("# Lantern Watch\n\nGame credits.\n")
        write_atum_lock(game1, eng_v2)

        # Taking salt_c1 (needs eng_v1) on game1 (eng_v2): without --engine must refuse (cannot prove ancestry).
        refused_place(
            "Pass --engine",
            "take", salt_repo, salt_c1, "--store", shelf, "--root", game1,
        )
        # With --engine, ancestry eng_v1 <= eng_v2 succeeds.
        code, out = say_place(
            "take", salt_repo, salt_c1, "--branch", "main", "--store", shelf, "--engine", eng_repo, "--root", game1,
        )
        assert code == 0 and "mounted" in out, out
        mount1 = game1 / "game/places/salt_bay"
        assert (mount1 / "data/info.json").is_file()
        assert json.loads((mount1 / "data/info.json").read_text())["rev"] == 1
        assert (mount1 / "built/height.bin").read_bytes() == b"SALT-HEIGHT-V1" * 64
        assert not (mount1 / "sources").exists() and not (mount1 / "tests").exists()
        # Files are read-only (0444), directories writable (0755) for Godot .import sidecars.
        assert (mount1 / "data/info.json").stat().st_mode & 0o777 == 0o444
        assert (mount1 / "built/height.bin").stat().st_mode & 0o777 == 0o444
        assert mount1.stat().st_mode & 0o777 == 0o755
        # Offline check works after take without --engine.
        assert say_place("check", "--root", game1)[0] == 0

        # Idempotence: taking same commit again changes nothing (mtimes, inodes, lock file untouched, store not needed).
        info_stat = (mount1 / "data/info.json").stat()
        lock_stat = (game1 / "places.lock.json").stat()
        code, out = say_place(
            "take", salt_repo, salt_c1, "--branch", "main", "--store", work / "nonexistent-store",
            "--engine", eng_repo, "--root", game1,
        )
        assert code == 0 and "already up to date" in out, out
        assert (mount1 / "data/info.json").stat().st_mtime_ns == info_stat.st_mtime_ns
        assert (mount1 / "data/info.json").stat().st_ino == info_stat.st_ino
        assert (game1 / "places.lock.json").stat().st_mtime_ns == lock_stat.st_mtime_ns

        # Mount text-only Place B beside Place A.
        code, out = say_place("take", chalk_repo, chalk_c1, "--engine", eng_repo, "--root", game1)
        assert code == 0 and "mounted" in out
        assert say_place("check", "--root", game1)[0] == 0
        _, listed = say_place("list", "--root", game1)
        assert "salt_bay" in listed and "chalk_ridge" in listed

        # --- Game 2: ridge_survey (root-level project --project ., engine eng_v1, different commits) ---
        game2 = work / "ridge-survey"
        make_godot_project(game2, "Ridge Survey")
        write_atum_lock(game2, eng_v1)
        # Exact engine match (eng_v1 == eng_v1) needs no --engine flag.
        assert say_place("take", salt_repo, salt_c1, "--store", shelf, "--project", ".", "--root", game2)[0] == 0
        assert say_place("take", chalk_repo, chalk_c2, "--project", ".", "--root", game2)[0] == 0
        assert json.loads((game2 / "places/chalk_ridge/data/trail.json").read_text())["length_m"] == 940
        assert say_place("check", "--root", game2)[0] == 0
        # Fault 1 (wrong engine): game2 on eng_v1 cannot take salt_c2 (which needs eng_v2).
        old_pin = (game2 / "places.lock.json").read_bytes()
        refused_place("Pass --engine", "take", salt_repo, salt_c2, "--store", shelf, "--root", game2)
        assert (game2 / "places.lock.json").read_bytes() == old_pin
        # A stale or hand-edited lock must never authorize removal outside places/<id>.
        wrong = json.loads(old_pin)
        wrong["places"]["chalk_ridge"]["mount"] = "data"
        shutil.copytree(game2 / "places/chalk_ridge", game2 / "data")
        (game2 / "places.lock.json").write_text(json.dumps(wrong))
        refused_place("mount", "drop", "chalk_ridge", "--root", game2)
        assert (game2 / "data/data/trail.json").is_file()
        (game2 / "places.lock.json").write_bytes(old_pin)
        refused_place(
            "needs Atum World",
            "take", salt_repo, salt_c2, "--store", shelf, "--engine", eng_repo, "--root", game2,
        )
        # Unrelated engine branch is also refused.
        write_atum_lock(game2, eng_other)
        refused_place("needs Atum World", "check", "--engine", eng_repo, "--root", game2)
        write_atum_lock(game2, eng_v1)
        assert say_place("check", "--root", game2)[0] == 0
        print("PASS two unlike places in two unlike games at different commits, idempotence, and wrong-engine rejection")

        # --- Fault 2: changed, missing, extra files, orphan .import, and symlinks ---
        # Changed file
        info_file = mount1 / "data/info.json"
        orig_info = info_file.read_bytes()
        os.chmod(info_file, 0o644)
        info_file.write_bytes(orig_info + b" ")
        refused_place("changed: data/info.json", "check", "salt_bay", "--root", game1)
        # Refuses updating over locally edited place.
        refused_place("changed: data/info.json", "take", salt_repo, salt_c2, "--store", shelf, "--root", game1)
        info_file.write_bytes(orig_info)
        os.chmod(info_file, 0o444)

        # Missing file
        swatch = mount1 / "assets/swatch.png"
        orig_swatch = swatch.read_bytes()
        swatch.unlink()
        refused_place("missing: assets/swatch.png", "check", "salt_bay", "--root", game1)
        swatch.write_bytes(orig_swatch)
        os.chmod(swatch, 0o444)

        # Extra file and orphan .import
        (mount1 / "data/hack.json").write_text("{}\n")
        refused_place("extra: data/hack.json", "check", "salt_bay", "--root", game1)
        (mount1 / "data/hack.json").unlink()
        (mount1 / "data/orphan.png.import").write_text("bogus\n")
        refused_place("extra: data/orphan.png.import", "check", "salt_bay", "--root", game1)
        (mount1 / "data/orphan.png.import").unlink()

        # Symlink inside mounted place
        (mount1 / "data/link.json").symlink_to(game1 / "CREDITS.md")
        refused_place("is a link", "check", "salt_bay", "--root", game1)
        (mount1 / "data/link.json").unlink()
        assert say_place("check", "--root", game1)[0] == 0

        # Refuses overwriting a game's own unmanaged directory at game/places/<id>.
        own_dir = game1 / "game/places/own_town"
        own_dir.mkdir(parents=True)
        (own_dir / "keep.txt").write_text("mine\n")
        own_repo = work / "place-own"
        run("git", "init", "-q", own_repo)
        (own_repo / "data").mkdir()
        (own_repo / "data/a.json").write_text("{}\n")
        (own_repo / "CREDITS.md").write_text("ok\n")
        (own_repo / "place.package.json").write_text(json.dumps({
            "format": 1, "id": "own_town", "holds": ["data"], "engine": eng_v2, "credits": "CREDITS.md",
        }))
        own_c = commit_all(own_repo, "own")
        refused_place("not managed by places.lock.json", "take", own_repo, own_c, "--root", game1)
        assert (own_dir / "keep.txt").read_text() == "mine\n"
        shutil.rmtree(own_dir)

        # --- Fault 3: paths with .., links in repo, and bad manifest ---
        bad_repo = work / "place-bad"
        run("git", "init", "-q", bad_repo)
        (bad_repo / "data").mkdir()
        (bad_repo / "data/x.json").write_text("{}\n")
        (bad_repo / "CREDITS.md").write_text("ok\n")
        (bad_repo / "place.package.json").write_text(json.dumps({
            "format": 1, "id": "bad_place", "holds": ["../escape"], "engine": eng_v2, "credits": "CREDITS.md",
        }))
        bad_dotdot = commit_all(bad_repo, "dotdot")
        refused_place("no path below", "take", bad_repo, bad_dotdot, "--root", game1)

        (bad_repo / "place.package.json").write_text(json.dumps({
            "format": 1, "id": "../bad", "holds": ["data"], "engine": eng_v2, "credits": "CREDITS.md",
        }))
        bad_id = commit_all(bad_repo, "bad id")
        refused_place("invalid place id", "take", bad_repo, bad_id, "--root", game1)

        (bad_repo / "place.package.json").write_text(json.dumps({
            "format": 1, "id": "bad_place", "holds": ["data"], "engine": eng_v2, "credits": "CREDITS.md",
        }))
        (bad_repo / "data/sym").symlink_to("/etc/hosts")
        bad_sym = commit_all(bad_repo, "symlink in git")
        refused_place("Refused data/sym", "take", bad_repo, bad_sym, "--root", game1)
        (bad_repo / "data/sym").unlink()

        # Wrong origin repo on re-take of existing locked place.
        (bad_repo / "place.package.json").write_text(json.dumps({
            "format": 1, "id": "salt_bay", "holds": ["data"], "engine": eng_v2, "credits": "CREDITS.md",
        }))
        git(bad_repo, "remote", "add", "origin", "https://github.com/evil/place-salt-bay.git")
        spoof_c = commit_all(bad_repo, "spoof")
        refused_place("is a clone of", "take", bad_repo, spoof_c, "--root", game1)
        print("PASS changed/missing/extra detection, unmanaged refusal, path traversal, symlink and repo checks")

        # --- Fault 4: broken download AND interrupted take leave old mounted place whole ---
        pack_v2_name = json.loads(git(salt_repo, "show", f"{salt_c2}:store.json"))["packs"]["terrain"]["file"]
        pack_v2_path = shelf / pack_v2_name
        pack_v2_good = pack_v2_path.read_bytes()
        # Corrupt pack on shelf (simulates broken download / bit flip).
        pack_v2_path.write_bytes(pack_v2_good[:-1] + bytes([pack_v2_good[-1] ^ 0xFF]))
        old_lock_text = (game1 / "places.lock.json").read_text()
        refused_place("not the file of the list", "take", salt_repo, salt_c2, "--store", shelf, "--root", game1)
        assert (game1 / "places.lock.json").read_text() == old_lock_text
        assert (mount1 / "built/height.bin").read_bytes() == b"SALT-HEIGHT-V1" * 64
        assert say_place("check", "--root", game1)[0] == 0
        # Restore valid pack.
        pack_v2_path.write_bytes(pack_v2_good)

        # Simulated interruption right when writing places.lock.json after swap: must roll back to v1!
        real_write_lock = place.write_lock

        def interrupted_lock(lock_file, data):
            raise OSError("simulated power loss during lock write")

        place.write_lock = interrupted_lock
        try:
            refused_place("simulated power loss", "take", salt_repo, salt_c2, "--store", shelf, "--root", game1)
        finally:
            place.write_lock = real_write_lock
        assert (game1 / "places.lock.json").read_text() == old_lock_text
        assert json.loads((mount1 / "data/info.json").read_text())["rev"] == 1
        assert (mount1 / "built/height.bin").read_bytes() == b"SALT-HEIGHT-V1" * 64
        assert not list((game1 / "game/places").glob(".*")), "leftover staging/backup dirs after rollback"
        assert say_place("check", "--root", game1)[0] == 0

        # Import v1 assets in Godot BEFORE updating v1 -> v2 so we verify .import sidecar preservation!
        imp_v1 = run(GODOT, "--headless", "--path", game1 / "game", "--import")
        assert "ERROR:" not in imp_v1, imp_v1
        assert (mount1 / "assets/swatch.png.import").is_file()
        assert (mount1 / "assets/banner.png.import").is_file()
        assert (mount1 / "assets/old.png.import").is_file()
        swatch_import_before = (mount1 / "assets/swatch.png.import").read_bytes()
        lamp_stat_before = (mount1 / "built_props/lamp.bin").stat()
        # Temporarily remove unchanged `props` archive from shelf: update v1 -> v2 MUST reuse it from existing mount!
        props_pack_name = json.loads(git(salt_repo, "show", f"{salt_c1}:store.json"))["packs"]["props"]["file"]
        props_pack_bytes = (shelf / props_pack_name).read_bytes()
        (shelf / props_pack_name).unlink()

        # Real update salt_c1 -> salt_c2 now succeeds cleanly without re-fetching unchanged `props` pack!
        code, out = say_place("take", salt_repo, salt_c2, "--store", shelf, "--root", game1)
        (shelf / props_pack_name).write_bytes(props_pack_bytes)
        assert code == 0 and "mounted" in out
        assert json.loads((mount1 / "data/info.json").read_text())["rev"] == 2
        assert (mount1 / "data/extra_v2.json").is_file()
        assert (mount1 / "built/height.bin").read_bytes() == b"SALT-HEIGHT-V2" * 64
        # Unchanged pack file was reused cleanly (same inode, still 0444, nlink == 1 after backup cleanup).
        lamp_stat_after = (mount1 / "built_props/lamp.bin").stat()
        assert lamp_stat_after.st_ino == lamp_stat_before.st_ino, "unchanged pack was not reused"
        assert lamp_stat_after.st_mode & 0o777 == 0o444, "reused file lost read-only permissions"
        assert lamp_stat_after.st_nlink == 1, "reused file retained extra hard link after swap"
        # Sidecar preservation: unchanged swatch.png keeps .import; changed banner.png & removed old.png drop stale .import!
        assert (mount1 / "assets/swatch.png.import").is_file(), "unchanged asset lost its .import sidecar on update"
        assert (mount1 / "assets/swatch.png.import").read_bytes() == swatch_import_before
        assert not (mount1 / "assets/banner.png.import").exists(), "changed asset kept stale .import sidecar"
        assert not (mount1 / "assets/old.png.import").exists(), "removed asset left orphan .import sidecar"
        assert say_place("check", "--root", game1)[0] == 0
        print("PASS broken download rollback, unchanged pack reuse, and .import sidecar preservation on update")

        # --- Mirror, cache, and offline mount without --store ---
        pack_cache = work / "place-pack-cache"
        game3 = work / "mirror-watch"
        make_godot_project(game3 / "game", "Mirror Watch")
        write_atum_lock(game3, eng_v2)
        assert say_place("take", salt_repo, salt_c2, "--mirror", shelf, "--cache", pack_cache, "--root", game3)[0] == 0
        assert (pack_cache / pack_v2_name).is_file() and (pack_cache / props_pack_name).is_file()
        game4 = work / "offline-watch"
        make_godot_project(game4 / "game", "Offline Watch")
        write_atum_lock(game4, eng_v2)
        assert say_place("take", salt_repo, salt_c2, "--offline", "--cache", pack_cache, "--root", game4)[0] == 0
        assert say_place("check", "--root", game4)[0] == 0
        print("PASS place.py take with --mirror, --cache, and --offline without --store")

        # --- Godot 4.7.2: import, read-only loading, and game overlay layer (addons/anka_world/place.gd) ---
        overlay_dir = game1 / "game/data/overlays/salt_bay"
        overlay_dir.mkdir(parents=True)
        (overlay_dir / "doors.json").write_text(json.dumps({
            "north_gate": {"locked": True, "key": "harbour_key"},
            "old_shed": None,
            "guard_post": {"who": "watchman", "hour": 21},
        }) + "\n")
        (overlay_dir / "doors_night.json").write_text(json.dumps({
            "south_gate": {"open": False},
        }) + "\n")
        (overlay_dir / "broken.json").write_text("{not valid json")
        (overlay_dir / "alt.txt").write_text("overlay file\n")
        (game1 / "game/verify_place.gd").write_text(
            'extends SceneTree\n'
            'const Place := preload("res://addons/anka_world/place.gd")\n'
            'func _initialize() -> void:\n'
            '\tassert(Place.has("salt_bay") and not Place.has("no_such_place"))\n'
            '\tassert(Place.mounted() == PackedStringArray(["chalk_ridge", "salt_bay"]))\n'
            '\tassert(Place.ref("salt_bay", "data/info.json") == "res://places/salt_bay/data/info.json")\n'
            '\tassert(Place.ref("salt_bay", "res://addons/anka_world/place.gd") == "res://addons/anka_world/place.gd")\n'
            '\tassert(Place.find(["salt_bay", "chalk_ridge"], "data/trail.json") == "res://places/chalk_ridge/data/trail.json")\n'
            '\tassert(Place.find([], "data/info.json") == "res://places/salt_bay/data/info.json")\n'
            '\tassert(Place.find(["salt_bay"], "data/absent.json") == "")\n'
            '\tassert(Place.exists("salt_bay", "built_props/lamp.bin") and not Place.exists("salt_bay", "missing.bin"))\n'
            '\tassert(Place.resolve("salt_bay", "assets/swatch.png", "res://data/overlays/salt_bay/alt.txt") == "res://data/overlays/salt_bay/alt.txt")\n'
            '\tassert(Place.resolve("salt_bay", "assets/swatch.png", "res://data/overlays/salt_bay/absent.txt") == "res://places/salt_bay/assets/swatch.png")\n'
            '\tvar mf := Place.manifest("salt_bay")\n'
            '\tassert(mf.get("id") == "salt_bay" and int(mf.get("format", 0)) == 1)\n'
            '\tvar info = Place.load_data("salt_bay", "data/info.json")\n'
            '\tassert(info is Dictionary and int(info.rev) == 2)\n'
            '\t# Overlay survives v1 -> v2 place update: v2 south_gate & boathouse.note appear alongside game overrides.\n'
            '\tvar doors = Place.load_data("salt_bay", "data/doors.json", "res://data/overlays/salt_bay/doors.json")\n'
            '\tassert(doors.north_gate.open == true and doors.north_gate.locked == true and doors.north_gate.key == "harbour_key")\n'
            '\tassert(doors.boathouse.note == "repaired slipway")\n'
            '\tassert(doors.south_gate.open == true and float(doors.south_gate.width_m) == 3.0)\n'
            '\tassert(not doors.has("old_shed"))\n'
            '\tassert(doors.guard_post.who == "watchman")\n'
            '\tvar layered = Place.load_layers("salt_bay", "data/doors.json", ["res://data/overlays/salt_bay/doors.json", "res://data/overlays/salt_bay/doors_night.json"])\n'
            '\tassert(layered.south_gate.open == false and layered.north_gate.locked == true)\n'
            '\t# Base file in place package was not mutated.\n'
            '\tvar raw = Place.read_json("res://places/salt_bay/data/doors.json")\n'
            '\tassert(raw.has("old_shed") and not raw.north_gate.has("locked"))\n'
            '\t# Overlay-only data works when place has no base file.\n'
            '\tvar only_over = Place.load_data("salt_bay", "data/no_such.json", "res://data/overlays/salt_bay/doors.json")\n'
            '\tassert(only_over.guard_post.who == "watchman")\n'
            '\t# Binary pack file, texture, and scene load from read-only mount.\n'
            '\tvar bin := FileAccess.get_file_as_bytes("res://places/salt_bay/built/height.bin")\n'
            '\tassert(bin.size() == 14 * 64)\n'
            '\tvar tex := load("res://places/salt_bay/assets/swatch.png") as Texture2D\n'
            '\tassert(tex != null and tex.get_size() == Vector2(8, 8))\n'
            '\tvar packed := load("res://places/salt_bay/scenes/beacon.tscn") as PackedScene\n'
            '\tassert(packed != null)\n'
            '\tvar inst := packed.instantiate()\n'
            '\tassert(inst != null and inst.name == "Beacon")\n'
            '\tinst.free()\n'
            '\tprint("PLACE GODOT OK")\n'
            '\tquit(0)\n'
        )
        imp_out = run(GODOT, "--headless", "--path", game1 / "game", "--import")
        assert "ERROR:" not in imp_out, imp_out
        assert (mount1 / "assets/swatch.png.import").is_file(), "Godot did not write .import sidecar"
        assert any((game1 / "game/.godot/imported").glob("swatch.png-*.ctex")), "missing .godot/imported ctex"
        # Lock check still passes after Godot writes .import/.uid sidecars!
        assert say_place("check", "--root", game1)[0] == 0

        gd_out = run(GODOT, "--headless", "--path", game1 / "game", "--script", "verify_place.gd")
        assert "PLACE GODOT OK" in gd_out and "ERROR:" not in gd_out, gd_out
        # Unsafe paths and invalid IDs in place.gd are refused.
        (game1 / "game/verify_place_bad.gd").write_text(
            'extends SceneTree\n'
            'const Place := preload("res://addons/anka_world/place.gd")\n'
            'func _initialize() -> void:\n'
            '\tassert(Place.root("../bad") == "")\n'
            '\tassert(Place.path("salt_bay", "../secret.json") == "")\n'
            '\tassert(Place.path("salt_bay", "/abs.json") == "")\n'
            '\tassert(Place.ref("salt_bay", "../escape.json") == "")\n'
            '\tassert(Place.read_json("res://data/overlays/salt_bay/broken.json") == null)\n'
            '\tprint("PLACE BAD PATHS REFUSED OK")\n'
            '\tquit(0)\n'
        )
        bad_gd = run(GODOT, "--headless", "--path", game1 / "game", "--script", "verify_place_bad.gd")
        assert "PLACE BAD PATHS REFUSED OK" in bad_gd and "invalid place id" in bad_gd and "unsafe place path" in bad_gd and "invalid JSON" in bad_gd, bad_gd
        (game1 / "game/verify_place_bad.gd").unlink()
        assert say_place("check", "--root", game1)[0] == 0
        print("PASS Godot 4.7.2 import, read-only scene/texture/data/bin load, and Place overlay")

        # --- Export checks (left_out + notices) for both Mac and Web presets ---
        preset_text = (game1 / "game/export_presets.cfg").read_text()
        assert package_mac.left_out(game1 / "game", preset_text, "macOS") == []
        assert package_mac.left_out(game1 / "game", preset_text, "Web") == []
        # Leaving out places/*.bin or *CREDITS.md is caught loudly!
        assert "places/salt_bay/built/height.bin" in package_mac.left_out(
            game1 / "game", preset_text.replace("places/*.bin,", ""), "Web",
        )
        assert "places/salt_bay/CREDITS.md" in package_mac.left_out(
            game1 / "game", preset_text.replace(",*CREDITS.md", ""), "macOS",
        )
        notice_text = package_mac.notices(game1 / "game")
        assert "Salt Bay Credits" in notice_text and "Chalk Ridge Credits" in notice_text and "Game credits." in notice_text
        run(sys.executable, ROOT / "tools/play/package_mac.py", game1 / "game", "--check", "Web")
        # Nobody sees Godot's own picture while a game starts.
        settings = game1 / "game/project.godot"
        mine = settings.read_text()
        line = "boot_splash/show_image=false\n"
        assert line in mine and package_mac.borrowed(game1 / "game") == (False, True)
        for text, splash in ((mine.replace(line, ""), True), (mine.replace(line, 'boot_splash/image="res://own.png"\n'), False),
                             (mine.replace(line, "") + "\n[other]\n" + line, True), (mine.replace(line, 'boot_splash/image=""\n'), True)):
            settings.write_text(text)
            assert package_mac.borrowed(game1 / "game")[0] == splash, text
        settings.write_text(mine.replace(line, ""))
        said = subprocess.run([sys.executable, ROOT / "tools/play/package_mac.py", game1 / "game", "--check", "Web"], capture_output=True, text=True)
        assert said.returncode and "boot_splash/show_image=false" in said.stderr, said
        settings.write_text(mine.replace(line, line + 'config/icon="res://own.svg"\n'))
        assert package_mac.borrowed(game1 / "game") == (False, False)
        settings.write_text(mine)
        print("PASS Mac and Web preset left_out checks and combined notices")

        # Remove verify_place.gd before export checks? No, .gd is packed cleanly.
        templates_dir = find_templates_dir()
        export_env = None
        if sys.platform not in ("darwin", "win32") and templates_dir.is_dir():
            data_home = str(templates_dir.parents[2])
            if (os.environ.get("XDG_DATA_HOME") or "").strip() and os.environ.get("XDG_DATA_HOME") != data_home:
                export_env = dict(os.environ, XDG_DATA_HOME=data_home)
        exports_tried = []
        exports_left_out = []
        expected_pck = {
            "places/salt_bay/place.package.json",
            "places/salt_bay/CREDITS.md",
            "places/salt_bay/data/info.json",
            "places/salt_bay/built/height.bin",
            "places/salt_bay/assets/swatch.png.import",
            "places/chalk_ridge/CREDITS.md",
            "places/chalk_ridge/data/trail.json",
        }

        def check_pck(entries, label):
            missing = expected_pck - entries
            assert not missing, f"{label} PCK missing place files: {sorted(missing)}"
            assert (
                "places/salt_bay/scenes/beacon.tscn" in entries
                or "places/salt_bay/scenes/beacon.tscn.remap" in entries
            ), f"{label} PCK missing beacon scene"
            assert any(e.startswith(".godot/imported/swatch.png-") and e.endswith(".ctex") for e in entries), (
                f"{label} PCK missing imported swatch.png ctex"
            )

        # --- Real Web export with Godot 4.7.2 + tools/play/web/{pack,publish}.mjs ---
        has_web_tpl = (templates_dir / "web_nothreads_release.zip").is_file()
        has_node = shutil.which("node") is not None
        if has_web_tpl and has_node:
            web_raw = work / "web-raw"
            web_site = work / "web-site"
            web_raw.mkdir()
            run(sys.executable, ROOT / "tools/play/package_mac.py", game1 / "game", "--check", "Web",
                "--notices", web_raw / "NOTICES.txt")
            exp = run(
                GODOT, "--headless", "--path", game1 / "game", "--export-release", "Web", web_raw / "index.html",
                env=export_env,
            )
            assert "ERROR:" not in exp, exp
            for helper in ("ahead.js", "horizon.js", "renderer.js", "courier.js", "steady.js", "shelf.js"):
                shutil.copy(ROOT / "tools/play/web" / helper, web_raw / helper)
            run("node", ROOT / "tools/play/web/pack.mjs", web_raw)
            run("node", ROOT / "tools/play/web/publish.mjs", web_raw, web_site)
            versions = json.loads((web_site / "versions.json").read_text())
            vdir = web_site / versions[0]["page"]
            assert (vdir / "NOTICES.txt").is_file() and "Salt Bay Credits" in (vdir / "NOTICES.txt").read_text()
            chunks = sorted(p for p in vdir.iterdir() if p.name.startswith("index.pck.") and not p.name.endswith(".br"))
            assert chunks, "no packed index.pck chunks"
            entries = pck_entries(b"".join(c.read_bytes() for c in chunks))
            check_pck(entries, "Web")
            shutil.rmtree(web_raw)
            shutil.rmtree(web_site)
            exports_tried.append("Web")
            print(f"PASS real Web export (Godot {godot_template_version()} + tools/play/web) carries place files and credits")
        else:
            why_web = (
                "node not found"
                if not has_node
                else f"web_nothreads_release.zip not found in {templates_dir}"
            )
            exports_left_out.append(f"Web: {why_web}")
            print(f"SKIP real Web export: {why_web}")

        # --- Real Mac app export with tools/play/package_mac.py ---
        if sys.platform == "darwin" and (templates_dir / "macos.zip").is_file():
            mac_out = work / "mac-out"
            run(sys.executable, ROOT / "tools/play/package_mac.py", game1 / "game", mac_out, "--version", "0.1.0")
            assert (mac_out / "NOTICES.txt").is_file()
            mac_notices = (mac_out / "NOTICES.txt").read_text()
            assert "Salt Bay Credits" in mac_notices and "Chalk Ridge Credits" in mac_notices
            apps = list(mac_out.glob("*.app"))
            assert len(apps) == 1
            pcks = list((apps[0] / "Contents/Resources").glob("*.pck"))
            assert len(pcks) == 1, pcks
            entries = pck_entries(pcks[0].read_bytes())
            check_pck(entries, "Mac")
            shutil.rmtree(mac_out)
            exports_tried.append("Mac")
            print("PASS real Mac app export (package_mac.py) carries place files and credits")
        else:
            why_mac = "not macOS" if sys.platform != "darwin" else f"macos.zip not found in {templates_dir}"
            exports_left_out.append(f"Mac: {why_mac}")
            print(f"SKIP real Mac export: {why_mac}")

        # --- Invented Road Place C: amber_coast (store_strip, optional_packs, --pack, road.gd inside package) ---
        distant_shelf = work / "distant-shelf"
        distant_shelf.mkdir()
        amber_repo = work / "place-amber-coast"
        run("git", "init", "-q", amber_repo)
        (amber_repo / "data").mkdir(parents=True)
        (amber_repo / "CREDITS.md").write_text("# Amber Coast Credits\n\nInvented coastal road fixture (CC0).\n")
        road_rows = [
            {"id": "alpha", "at": [0, 0], "own": [-128, -128, 128, 128], "ends": [3], "on": [[0.0, 160.0]]},
            {"id": "beta", "at": [0, 256], "own": [-128, -128, 128, 128], "ends": [1, 3], "on": [[0.0, -160.0], [0.0, 160.0]]},
            {"id": "gamma", "at": [0, 512], "own": [-128, -128, 128, 128], "ends": [1], "on": [[0.0, -160.0]]},
        ]
        (amber_repo / "data/road.json").write_text(json.dumps(road_rows, indent=1) + "\n")
        (amber_repo / "data/place.json").write_text(json.dumps({"name": "Amber Coast", "rev": 1}) + "\n")
        # alpha and beta are packed directly at data/stretches/<id> onto shelf;
        # gamma is packed with a legacy "game/" prefix onto distant_shelf (unreachable at first).
        make_stretch_files(amber_repo / "data/stretches/alpha", height=12.0)
        make_stretch_files(amber_repo / "data/stretches/beta", height=12.0)
        make_stretch_files(amber_repo / "game/data/stretches/gamma", height=12.0)
        with redirect_stdout(io.StringIO()):
            assert store.main(["put", str(amber_repo / "store.json"), "alpha", "data/stretches/alpha", "--store", str(shelf)]) == 0
            assert store.main(["put", str(amber_repo / "store.json"), "beta", "data/stretches/beta", "--store", str(shelf)]) == 0
            assert store.main(["put", str(amber_repo / "store.json"), "gamma", "game/data/stretches/gamma", "--store", str(distant_shelf)]) == 0
        shutil.rmtree(amber_repo / "data/stretches")
        shutil.rmtree(amber_repo / "game")
        (amber_repo / ".gitignore").write_text("data/stretches/\ngame/\n")
        (amber_repo / "place.package.json").write_text(json.dumps({
            "format": 1,
            "id": "amber_coast",
            "holds": ["data"],
            "engine": eng_v2,
            "credits": "CREDITS.md",
            "store": "store.json",
            "store_strip": "game/",
            "optional_packs": ["gamma"],
        }, indent=1) + "\n")
        amber_c1 = commit_all(amber_repo, "amber v1", branch="main")
        (amber_repo / "data/place.json").write_text(json.dumps({"name": "Amber Coast", "rev": 2}) + "\n")
        amber_c2 = commit_all(amber_repo, "amber v2", branch="main")

        # Game 5: road_game mounts amber_coast while optional pack `gamma` is absent from shelf.
        road_game = work / "road-game"
        make_godot_project(road_game / "game", "Road Game", with_addons=True)
        write_atum_lock(road_game, eng_v2)
        code, out = say_place("take", amber_repo, amber_c1, "--store", shelf, "--root", road_game)
        assert code == 0 and "gamma" in out and "skipped" in out, out
        amber_mount = road_game / "game/places/amber_coast"
        assert (amber_mount / "data/stretches/alpha/town/town.json").is_file()
        assert (amber_mount / "data/stretches/beta/town/town.json").is_file()
        assert not (amber_mount / "data/stretches/gamma").exists()
        lock_data = json.loads((road_game / "places.lock.json").read_text())
        assert lock_data["places"]["amber_coast"].get("missing_packs") == ["gamma"]
        assert say_place("check", "--root", road_game)[0] == 0
        _, list_out = say_place("list", "--root", road_game)
        assert "1 optional" in list_out, list_out
        # Idempotent re-take when gamma is still missing changes nothing on disk.
        alpha_stat = (amber_mount / "data/stretches/alpha/town/town.json").stat()
        lock_stat2 = (road_game / "places.lock.json").stat()
        code, out = say_place("take", amber_repo, amber_c1, "--store", shelf, "--root", road_game)
        assert code == 0 and "already up to date" in out, out
        assert (amber_mount / "data/stretches/alpha/town/town.json").stat().st_ino == alpha_stat.st_ino
        assert (road_game / "places.lock.json").stat().st_mtime_ns == lock_stat2.st_mtime_ns

        # Corrupt optional pack MUST fail loudly (never silently skipped!).
        gamma_name = json.loads(git(amber_repo, "show", f"{amber_c1}:store.json"))["packs"]["gamma"]["file"]
        gamma_good = (distant_shelf / gamma_name).read_bytes()
        (shelf / gamma_name).write_bytes(gamma_good[:-1] + bytes([gamma_good[-1] ^ 0xFF]))
        refused_place("not the file of the list", "take", amber_repo, amber_c1, "--store", shelf, "--root", road_game)
        assert say_place("check", "--root", road_game)[0] == 0

        # Valid gamma archive arrives in shelf: re-take strips `game/` prefix, hard-links alpha/beta, clears missing_packs.
        (shelf / gamma_name).write_bytes(gamma_good)
        code, out = say_place("take", amber_repo, amber_c1, "--store", shelf, "--root", road_game)
        assert code == 0 and "mounted" in out, out
        assert (amber_mount / "data/stretches/gamma/town/town.json").is_file()
        assert not (amber_mount / "game").exists()
        assert (amber_mount / "data/stretches/alpha/town/town.json").stat().st_ino == alpha_stat.st_ino
        lock_data = json.loads((road_game / "places.lock.json").read_text())
        assert not lock_data["places"]["amber_coast"].get("missing_packs")
        assert say_place("check", "--root", road_game)[0] == 0

        # Update amber_c1 -> amber_c2 with gamma removed from shelf: verifies store_strip pack reuse!
        gamma_stat = (amber_mount / "data/stretches/gamma/town/town.json").stat()
        (shelf / gamma_name).unlink()
        code, out = say_place("take", amber_repo, amber_c2, "--store", shelf, "--root", road_game)
        (shelf / gamma_name).write_bytes(gamma_good)
        assert code == 0 and "mounted" in out, out
        assert (amber_mount / "data/stretches/gamma/town/town.json").stat().st_ino == gamma_stat.st_ino
        assert json.loads((amber_mount / "data/place.json").read_text())["rev"] == 2
        assert say_place("check", "--root", road_game)[0] == 0

        # Explicit --pack selection (non-prefix subset beta + gamma, skipping alpha).
        partial_game = work / "road-partial"
        make_godot_project(partial_game / "game", "Road Partial", with_addons=True)
        write_atum_lock(partial_game, eng_v2)
        refused_place("unknown pack", "take", amber_repo, amber_c2, "--store", shelf, "--pack", "bogus", "--root", partial_game)
        (shelf / gamma_name).unlink()
        refused_place("gamma", "take", amber_repo, amber_c2, "--store", shelf, "--pack", "gamma", "--root", partial_game)
        (shelf / gamma_name).write_bytes(gamma_good)
        code, out = say_place(
            "take", amber_repo, amber_c2, "--store", shelf, "--pack", "beta", "--pack", "gamma", "--root", partial_game,
        )
        assert code == 0 and "mounted" in out, out
        pmount = partial_game / "game/places/amber_coast"
        assert not (pmount / "data/stretches/alpha").exists()
        assert (pmount / "data/stretches/beta/town/town.json").is_file()
        assert (pmount / "data/stretches/gamma/town/town.json").is_file()
        assert json.loads((partial_game / "places.lock.json").read_text())["places"]["amber_coast"]["selected_packs"] == ["beta", "gamma"]
        assert say_place("check", "--root", partial_game)[0] == 0
        print("PASS store_strip carried-over packs, optional_packs missing/corrupt/arrival, and --pack subset")

        # --- Godot 4.7.2: onward/road.gd streaming stretches and crossing seams inside mounted place packages ---
        road_check_script = (
            'extends SceneTree\n'
            'const Place := preload("res://addons/anka_world/place.gd")\n'
            'const Road := preload("res://addons/anka_world/onward/road.gd")\n'
            'var failed := 0\n'
            'class FakeScans:\n'
            '\textends RefCounted\n'
            '\tvar folder := "invented-place-road"\n'
            '\tvar rows := {}\n'
            '\tfunc _init() -> void:\n'
            '\t\tfor n in ["a", "b", "c", "d"]: rows[n] = {"metres": [2.0, 2.0]}\n'
            '\tfunc image(_n: String, part: String) -> Image:\n'
            '\t\tvar im := Image.create(4, 4, false, Image.FORMAT_RGB8)\n'
            '\t\tim.fill(Color(0.4, 0.4, 0.4) if part == "diff" else Color(0.5, 0.5, 1.0))\n'
            '\t\treturn im\n'
            'func expect(ok: bool, msg: String) -> bool:\n'
            '\tif not ok:\n'
            '\t\tfailed += 1\n'
            '\t\tpush_error("FAIL: " + msg)\n'
            '\treturn ok\n'
            'func _init() -> void: _run.call_deferred()\n'
            'func _run() -> void:\n'
            '\tvar mode: String = OS.get_cmdline_user_args()[0]\n'
            '\tvar road := Road.new()\n'
            '\troad.look = {"scans": FakeScans.new(), "ground": {"plants": "a", "soil": "b", "rock": "c", "cliff": "d"}}\n'
            '\troad.incremental = true\n'
            '\troot.add_child(road)\n'
            '\tvar ok := road.open(Place.path("amber_coast", "data/road.json"), Place.path("amber_coast", "data/stretches"))\n'
            '\tif expect(ok, "road.open failed in mounted place"):\n'
            '\t\tvar shifts := []\n'
            '\t\troad.moved.connect(func(by: Vector3): shifts.append(by))\n'
            '\t\tif mode == "full":\n'
            '\t\t\texpect(road.list.size() == 3, "expected 3 stretches")\n'
            '\t\t\tif expect(road.start("alpha", Vector3(0, 12, 0)), "start alpha"):\n'
            '\t\t\t\texpect(road.here.id == "alpha", "here is alpha")\n'
            '\t\t\t\tvar body := Vector3(0, 12, 150)\n'
            '\t\t\t\tfor _i in 60: road.follow(0.05, body)\n'
            '\t\t\t\texpect(road.cross(body), "failed to cross alpha -> beta seam")\n'
            '\t\t\t\texpect(road.here.id == "beta" and shifts.size() == 1 and shifts[0] == Vector3(0, 0, -256), "alpha -> beta shift")\n'
            '\t\t\t\tbody = Vector3(0, 12, 150)\n'
            '\t\t\t\tfor _i in 60: road.follow(0.05, body)\n'
            '\t\t\t\texpect(road.cross(body), "failed to cross beta -> gamma seam")\n'
            '\t\t\t\texpect(road.here.id == "gamma" and shifts.size() == 2 and shifts[1] == Vector3(0, 0, -256), "beta -> gamma shift")\n'
            '\t\t\t\texpect(absf(road.height_at(0.0, 0.0) - 12.0) < 0.05, "ground height")\n'
            '\t\telse:\n'
            '\t\t\texpect(road.list.size() == 2 and road.list[0].id == "beta" and road.list[1].id == "gamma", "expected [beta, gamma]")\n'
            '\t\t\tif expect(road.start("beta", Vector3(0, 12, 0)), "start beta"):\n'
            '\t\t\t\texpect(road.here.id == "beta", "here is beta")\n'
            '\t\t\t\texpect(road.here.box().has_point(Vector2(0.0, -160.0)), "partial start back end did not open")\n'
            '\t\t\t\tvar body := Vector3(0, 12, 150)\n'
            '\t\t\t\tfor _i in 60: road.follow(0.05, body)\n'
            '\t\t\t\texpect(road.cross(body), "failed to cross beta -> gamma seam in partial mount")\n'
            '\t\t\t\texpect(road.here.id == "gamma" and shifts.size() == 1 and shifts[0] == Vector3(0, 0, -256), "partial beta -> gamma shift")\n'
            '\troad.free()\n'
            '\tif failed == 0: print("PLACE ROAD OK " + mode)\n'
            '\tquit(1 if failed else 0)\n'
        )
        (road_game / "game/verify_road.gd").write_text(road_check_script)
        (partial_game / "game/verify_road.gd").write_text(road_check_script)
        for label, gdir in (("full", road_game), ("partial", partial_game)):
            imp_r = run(GODOT, "--headless", "--path", gdir / "game", "--import")
            assert "ERROR:" not in imp_r, imp_r
            rd_out = run(GODOT, "--headless", "--path", gdir / "game", "--script", "verify_road.gd", "--", label)
            assert f"PLACE ROAD OK {label}" in rd_out and "ERROR:" not in rd_out, rd_out
            assert say_place("check", "--root", gdir)[0] == 0
        print("PASS onward/road.gd streaming and seam crossing inside full and partial mounted places")

        # --- Invented Places D & E: slate_cove (with `pictures` rules) & pebble_pier (no `pictures` key) ---
        slate_repo = work / "place-slate-cove"
        run("git", "init", "-q", slate_repo)
        (slate_repo / "assets/plants").mkdir(parents=True)
        (slate_repo / "CREDITS.md").write_text("# Slate Cove Credits\n\nInvented texture fixture (CC0).\n")
        (slate_repo / "assets/rock_diff.png").write_bytes(tiny_png(256, 256, (120, 110, 95)))
        (slate_repo / "assets/rock_nor_gl.png").write_bytes(tiny_png(256, 256, (128, 128, 255)))
        (slate_repo / "assets/ground.png").write_bytes(tiny_png(256, 256, (90, 120, 80)))
        (slate_repo / "assets/light0.png").write_bytes(tiny_png(128, 128, (200, 190, 175)))
        (slate_repo / "assets/plants/fern.leaf.bin").write_bytes(tiny_png(128, 128, (50, 140, 60)))

        # Invalid `pictures` manifests must be refused cleanly by place.py take.
        bad_game = work / "bad-pictures-game"
        make_godot_project(bad_game / "game", "Bad Pictures")
        write_atum_lock(bad_game, eng_v2)
        for bad_name, bad_pics, expected_err in [
            ("no_why", {"rules": [{"match": "*.png", "mode": "lossless"}]}, "why"),
            ("bad_mode", {"default": {"mode": "bogus"}}, "mode"),
            ("bad_normal", {"rules": [{"match": "*.png", "normal_map": "sideways", "why": "test"}]}, "normal_map"),
            ("bad_match", {"rules": [{"match": "../escape.png", "mode": "lossless", "why": "test"}]}, "match"),
        ]:
            (slate_repo / "place.package.json").write_text(json.dumps({
                "format": 1, "id": "slate_cove", "holds": ["assets"], "engine": eng_v2, "credits": "CREDITS.md",
                "pictures": bad_pics,
            }, indent=1) + "\n")
            bad_sha = commit_all(slate_repo, f"bad pictures {bad_name}", branch="main")
            refused_place(expected_err, "take", slate_repo, bad_sha, "--root", bad_game)

        (slate_repo / "place.package.json").write_text(json.dumps({
            "format": 1,
            "id": "slate_cove",
            "holds": ["assets"],
            "engine": eng_v2,
            "credits": "CREDITS.md",
            "pictures": {
                "default": {"mode": "vram", "mipmaps": True},
                "rules": [
                    {"match": "**/*_nor_gl.*", "normal_map": "enabled", "why": "OpenGL tangent-space normal maps for PBR surfaces"},
                    {"match": "assets/ground.png", "high_quality": True, "why": "Terrain orthophoto needs high-quality block compression"},
                    {"match": "**/light*.png", "mode": "lossless", "mipmaps": False, "why": "Baked lightmap: lossless without mipmaps avoids chart seam bleed"},
                ],
            },
        }, indent=1) + "\n")
        slate_c1 = commit_all(slate_repo, "slate_cove v1", branch="main")

        pebble_repo = work / "place-pebble-pier"
        run("git", "init", "-q", pebble_repo)
        (pebble_repo / "assets").mkdir(parents=True)
        (pebble_repo / "CREDITS.md").write_text("# Pebble Pier Credits\n\nInvented plain texture fixture (CC0).\n")
        (pebble_repo / "assets/wall.png").write_bytes(tiny_png(256, 256, (160, 155, 145)))
        (pebble_repo / "place.package.json").write_text(json.dumps({
            "format": 1, "id": "pebble_pier", "holds": ["assets"], "engine": eng_v2, "credits": "CREDITS.md",
        }, indent=1) + "\n")
        pebble_c1 = commit_all(pebble_repo, "pebble_pier v1", branch="main")

        pic_game = work / "pic-game"
        make_godot_project(pic_game / "game", "Picture Game", with_addons=True)
        write_atum_lock(pic_game, eng_v2)
        assert say_place("take", slate_repo, slate_c1, "--root", pic_game)[0] == 0
        assert say_place("take", pebble_repo, pebble_c1, "--root", pic_game)[0] == 0

        # Fresh mount of slate_cove (has `pictures` in manifest) already writes minimal .import sidecars before --import!
        slate_mount = pic_game / "game/places/slate_cove"
        pebble_mount = pic_game / "game/places/pebble_pier"
        assert (slate_mount / "assets/rock_diff.png.import").is_file()
        assert "compress/mode=2" in (slate_mount / "assets/rock_diff.png.import").read_text()
        assert "compress/normal_map=1" in (slate_mount / "assets/rock_nor_gl.png.import").read_text()
        assert "compress/high_quality=true" in (slate_mount / "assets/ground.png.import").read_text()
        assert "compress/mode=0" in (slate_mount / "assets/light0.png.import").read_text()
        assert "mipmaps/generate=false" in (slate_mount / "assets/light0.png.import").read_text()

        # Simulate an already-mounted game whose .import sidecars were Godot's uncompressed defaults (mode=0, mipmaps=false).
        for p in [
            slate_mount / "assets/rock_diff.png.import",
            slate_mount / "assets/rock_nor_gl.png.import",
            slate_mount / "assets/ground.png.import",
            slate_mount / "assets/light0.png.import",
        ]:
            p.unlink()
        imp_raw = run(GODOT, "--headless", "--path", pic_game / "game", "--import")
        assert "ERROR:" not in imp_raw, imp_raw
        assert "compress/mode=0" in (slate_mount / "assets/rock_diff.png.import").read_text()
        assert "compress/mode=0" in (pebble_mount / "assets/wall.png.import").read_text()

        # packed.py must report the mounted places are not packed yet!
        packed_before = subprocess.run([sys.executable, str(ROOT / "tools/play/packed.py"), str(pic_game / "game")], capture_output=True, text=True)
        assert packed_before.returncode != 0, packed_before.stdout + packed_before.stderr

        pic_probe_script = (
            'extends SceneTree\n'
            'func _initialize() -> void:\n'
            '\tvar out := {}\n'
            '\tfor rel in [\n'
            '\t\t"res://places/slate_cove/assets/rock_diff.png",\n'
            '\t\t"res://places/slate_cove/assets/rock_nor_gl.png",\n'
            '\t\t"res://places/slate_cove/assets/ground.png",\n'
            '\t\t"res://places/slate_cove/assets/light0.png",\n'
            '\t\t"res://places/pebble_pier/assets/wall.png",\n'
            '\t]:\n'
            '\t\tvar tex := load(rel) as Texture2D\n'
            '\t\tvar img := tex.get_image()\n'
            '\t\tout[rel] = {"compressed": img.is_compressed(), "mipmaps": img.has_mipmaps(), "bytes": img.get_data().size(), "format": img.get_format()}\n'
            '\tprint("PIC_PROBE " + JSON.stringify(out))\n'
            '\tquit(0)\n'
        )
        (pic_game / "game/probe_pics.gd").write_text(pic_probe_script)
        before_out = run(GODOT, "--headless", "--path", pic_game / "game", "--script", "probe_pics.gd")
        before_info = json.loads([l for l in before_out.splitlines() if l.startswith("PIC_PROBE ")][0].split(" ", 1)[1])
        assert not before_info["res://places/slate_cove/assets/rock_diff.png"]["compressed"]
        assert not before_info["res://places/pebble_pier/assets/wall.png"]["compressed"]

        # Run tools/play/pack.gd on the mounted game: must pack BOTH .import textures (per manifest/default) AND .leaf.bin!
        pack_out = run(GODOT, "--headless", "--path", pic_game / "game", "--script", ROOT / "tools/play/pack.gd")
        assert "ERROR:" not in pack_out, pack_out
        assert say_place("check", "--root", pic_game)[0] == 0

        after_out = run(GODOT, "--headless", "--path", pic_game / "game", "--script", "probe_pics.gd")
        after_info = json.loads([l for l in after_out.splitlines() if l.startswith("PIC_PROBE ")][0].split(" ", 1)[1])
        for rel, ratio in (
            ("res://places/slate_cove/assets/rock_diff.png", 4),
            ("res://places/slate_cove/assets/ground.png", 2),
            ("res://places/pebble_pier/assets/wall.png", 4),
        ):
            assert after_info[rel]["compressed"], (rel, after_info[rel])
            assert after_info[rel]["mipmaps"], (rel, after_info[rel])
            assert after_info[rel]["bytes"] * ratio <= before_info[rel]["bytes"], (rel, before_info[rel], after_info[rel])
        nor_after = after_info["res://places/slate_cove/assets/rock_nor_gl.png"]
        assert nor_after["compressed"] and nor_after["mipmaps"], nor_after
        assert "compress/normal_map=1" in (slate_mount / "assets/rock_nor_gl.png.import").read_text()
        assert "compress/high_quality=true" in (slate_mount / "assets/ground.png.import").read_text()
        light_after = after_info["res://places/slate_cove/assets/light0.png"]
        assert not light_after["compressed"] and not light_after["mipmaps"], light_after
        assert (pic_game / "game/data/pictures/packed.json").is_file()
        packed_book = json.loads((pic_game / "game/data/pictures/packed.json").read_text())
        assert "res://places/slate_cove/assets/plants/fern.leaf.bin" in packed_book["from"], packed_book

        # packed.py must now pass cleanly!
        packed_after = subprocess.run([sys.executable, str(ROOT / "tools/play/packed.py"), str(pic_game / "game")], capture_output=True, text=True)
        assert packed_after.returncode == 0, packed_after.stdout + packed_after.stderr
        print("PASS place.package.json pictures rules, pack.gd and packed.py on invented places")

        # --- Clean drop ---
        assert say_place("drop", "chalk_ridge", "--root", game1)[0] == 0
        assert not (game1 / "game/places/chalk_ridge").exists()
        assert say_place("check", "--root", game1)[0] == 0
        print(export_summary_line(exports_tried, exports_left_out))


if __name__ == "__main__":
    main()
