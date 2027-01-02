#!/usr/bin/env python3
"""Verify GAME_PLAYBOOK.md references only real files, folders, tool --flags, and name.gd functions.

    python3 tests/game_playbook.py
    python3 tests/game_playbook.py --file path/to/doc.md
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

LINK_RE = re.compile(r"\[[^\]]*\]\(([^)\s]+)\)")
BACKTICK_RE = re.compile(r"`([^`\n]+)`")
GD_FUNC_DEF_RE = re.compile(r"^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(", re.M)
GD_EXTENDS_RE = re.compile(r'^\s*extends\s+"([^"]+\.gd)"', re.M)
FLAG_RE = re.compile(r"(?<![A-Za-z0-9_-])(--[a-z][a-z0-9-]*)")
CALL_RE = re.compile(r"\b([A-Za-z_]\w*)\.([A-Za-z_]\w*)\s*\(")
BARE_CALL_RE = re.compile(r"\b([a-z_][a-z0-9_]*)\s*\(")
PATH_PREFIXES = ("addons/", "tools/", "starter/", "tests/", "assets/", "docs/", "recipes/", "atum/tools/")
ROOT_DOCS = {"AGENTS.md", "PLAYBOOK.md", "GAME_PLAYBOOK.md", "LESSONS.md", "SOURCES.md", "README.md", "CHANGELOG.md", "LICENSE"}
GODOT_CLI_FLAGS = {
    "--headless", "--path", "--script", "--import", "--resolution", "--quit-after",
    "--fixed-fps", "--rendering-method", "--check-only", "--no-header", "--audio-driver",
}
BUILTIN_GD_METHODS = {"new", "connect", "emit", "call", "add_child", "free", "queue_free"}

# Map short module/receiver names used in GAME_PLAYBOOK.md to their .gd file under ROOT.
RECEIVER_TO_GD = {
    "Place": "addons/anka_world/place.gd",
    "Mounted": "addons/anka_world/place/mounted.gd",
    "Climb": "addons/anka_world/walking/climb.gd",
    "climb": "addons/anka_world/walking/climb.gd",
    "ground": "addons/anka_world/walking/ground.gd",
    "walker": "addons/anka_world/walking/walker.gd",
    "ride": "addons/anka_world/streets/ride.gd",
    "view": "addons/anka_world/camera/view.gd",
    "Astride": "addons/anka_world/people/astride.gd",
    "astride": "addons/anka_world/people/astride.gd",
    "Mount": "addons/anka_world/horses/mount.gd",
    "mount": "addons/anka_world/horses/mount.gd",
    "Rider": "addons/anka_world/horses/rider.gd",
    "Host": "addons/anka_world/fighting/host.gd",
    "host": "addons/anka_world/fighting/host.gd",
    "Pursuit": "addons/anka_world/stealth/pursuit.gd",
    "pursuit": "addons/anka_world/stealth/pursuit.gd",
    "Hunt": "addons/anka_world/stealth/hunt.gd",
    "Guard": "addons/anka_world/stealth/guard.gd",
    "Look": "addons/anka_world/interface/look.gd",
    "Panel_": "addons/anka_world/display/panel.gd",
    "voices": "addons/anka_world/audio/voices.gd",
    "Words": "addons/anka_world/people/words.gd",
    "Keys": "addons/anka_world/interface/keys.gd",
    "Touch": "addons/anka_world/interface/touch.gd",
    "touch": "addons/anka_world/interface/touch.gd",
    "Walker": "addons/anka_world/lab/walker.gd",
    "Line": "addons/anka_world/journey/line.gd",
    "StepHost": "addons/anka_world/journey/step_host.gd",
    "Cinema": "addons/anka_world/staging/cinema.gd",
    "cinema": "addons/anka_world/staging/cinema.gd",
    "face_light": "addons/anka_world/camera/face_light.gd",
    "rig": "addons/anka_world/lighting/light_rig.gd",
    "Screen": "addons/anka_world/interface/screen.gd",
    "StoryGame": "addons/anka_world/story/story_game.gd",
    "story_game": "addons/anka_world/story/story_game.gd",
}


def expand_braces(token: str) -> list[str]:
    m = re.search(r"\{([^{}]+)\}", token)
    if not m:
        return [token]
    prefix, suffix = token[:m.start()], token[m.end():]
    out: list[str] = []
    for part in m.group(1).split(","):
        out.extend(expand_braces(prefix + part.strip() + suffix))
    return out


def normalize_repo_path(raw: str) -> str | None:
    tok = raw.strip().strip(".,;:'\"()[]")
    if not tok or "://" in tok or tok.startswith("#") or "<" in tok or ">" in tok:
        return None
    if tok.startswith("atum-world/"):
        tok = tok[len("atum-world/"):]
    if tok.startswith("atum/tools/"):
        tok = tok[len("atum/"):]
    if tok == "engine.py":
        return "tools/play/engine.py"
    if tok in ROOT_DOCS:
        return tok
    if tok.startswith(PATH_PREFIXES):
        return tok
    # Relative addon module paths like `story/story_game.gd`, `walking/climb.gd`, `weather/wet.gd`
    if "/" in tok and not tok.startswith(("game/", "res://", "user://", "/", "../", "build/", "http")):
        head = tok.split("/", 1)[0]
        if (ROOT / "addons/anka_world" / head).is_dir():
            return "addons/anka_world/" + tok
        if head == "web" and (ROOT / "tools/play" / tok).exists():
            return "tools/play/" + tok
    return None


def path_exists(rel: str) -> bool:
    if "*" in rel:
        parent = ROOT / Path(rel).parent
        if not parent.is_dir():
            return False
        pat = Path(rel).name
        return any(parent.glob(pat)) or any(parent.rglob(pat))
    if (ROOT / rel).exists():
        return True
    # Generated story-game files live under starter/story/ in this repository.
    if rel in ("tests/story.gd", "tests/checks.json") and (ROOT / "starter/story" / rel).exists():
        return True
    return False


def gd_functions(gd_path: Path, seen: set[Path] | None = None) -> set[str]:
    seen = seen or set()
    gd_path = gd_path.resolve()
    if gd_path in seen or not gd_path.is_file():
        return set()
    seen.add(gd_path)
    text = gd_path.read_text(encoding="utf-8", errors="replace")
    funcs = set(GD_FUNC_DEF_RE.findall(text))
    m = GD_EXTENDS_RE.search(text)
    if m:
        base = m.group(1)
        if base.startswith("res://"):
            base_path = ROOT / base[len("res://"):]
        else:
            base_path = (gd_path.parent / base).resolve()
        funcs |= gd_functions(base_path, seen)
    return funcs


def tool_source_for_command(line: str) -> Path | None:
    # Match our tool invocation on a shell line.
    for m in re.finditer(r"([A-Za-z0-9_./-]+\.(?:py|mjs|gd))\b", line):
        cand = m.group(1)
        if cand.endswith("engine.py"):
            return ROOT / "tools/play/engine.py"
        norm = normalize_repo_path(cand)
        if norm and (ROOT / norm).is_file():
            return ROOT / norm
    return None


def check_playbook(doc_path: Path) -> list[str]:
    text = doc_path.read_text(encoding="utf-8")
    errors: list[str] = []

    # Strip "Not here yet" section so intentionally unbuilt future ideas aren't flagged as missing files.
    main_text = re.split(r"^##\s+\d+\.\s+Not here yet\b", text, maxsplit=1, flags=re.M)[0]

    # 1. Check all markdown links [text](target).
    for lineno, line in enumerate(main_text.splitlines(), 1):
        for m in LINK_RE.finditer(line):
            target = m.group(1)
            if "://" in target or target.startswith("#"):
                continue
            file_part = target.split("#", 1)[0]
            if not file_part:
                continue
            if not path_exists(file_part):
                errors.append(f"line {lineno}: broken link target `{file_part}`")

    # 2. Check file/folder paths in backticks and shell blocks, plus --flags of our tools.
    in_fence = False
    fence_lang = ""
    story_main_text = (ROOT / "starter/story/game/main.gd").read_text(encoding="utf-8")
    for lineno, line in enumerate(main_text.splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith("```"):
            if not in_fence:
                in_fence = True
                fence_lang = stripped[3:].strip().lower()
            else:
                in_fence = False
                fence_lang = ""
            continue

        if in_fence:
            if fence_lang in ("sh", "bash", "shell", ""):
                # Split shell commands on &&, ||, ;
                for seg in re.split(r"\s*(?:&&|\|\||;)\s*", stripped):
                    if not seg or seg.startswith("#"):
                        continue
                    tool_src = tool_source_for_command(seg)
                    # Check any repo paths in the command.
                    for tok in seg.split():
                        for exp in expand_braces(tok):
                            norm = normalize_repo_path(exp)
                            if norm and not path_exists(norm):
                                errors.append(f"line {lineno}: missing path `{norm}` in command `{seg}`")
                    # Check --flags on our tools.
                    if tool_src is not None:
                        src_text = tool_src.read_text(encoding="utf-8", errors="replace")
                        before_user, sep, after_user = seg.partition(" -- ")
                        for flag in FLAG_RE.findall(before_user):
                            if flag in GODOT_CLI_FLAGS:
                                continue
                            if flag not in src_text:
                                errors.append(f"line {lineno}: unknown flag `{flag}` for `{tool_src.relative_to(ROOT)}`")
                        if sep and tool_src.name == "draw.py":
                            for flag in FLAG_RE.findall(after_user):
                                if flag not in story_main_text:
                                    errors.append(f"line {lineno}: unknown capture flag `{flag}` (not in starter/story/game/main.gd)")
            continue

        # Prose / table lines: inspect backticked snippets.
        gd_files_on_line: list[Path] = []
        for m in LINK_RE.finditer(line):
            fp = m.group(1).split("#", 1)[0]
            if fp.endswith(".gd") and (ROOT / fp).is_file():
                gd_files_on_line.append(ROOT / fp)

        for bt in BACKTICK_RE.findall(line):
            # Check paths inside backticks (including `a/b.gd`, `tools/play/x.py --flag`, etc.)
            parts = bt.split()
            for tok in parts:
                if tok.startswith("--"):
                    continue
                if "(" in tok:
                    continue
                for exp in expand_braces(tok):
                    norm = normalize_repo_path(exp)
                    if norm:
                        if not path_exists(norm):
                            errors.append(f"line {lineno}: missing path `{norm}` (from `{bt}`)")
                        elif norm.endswith(".gd") and (ROOT / norm).is_file():
                            gd_files_on_line.append(ROOT / norm)

            # Check inline `--flag` against the tool named inside the same backtick, or across all known tools.
            if "--" in bt:
                tool_src = tool_source_for_command(bt)
                if tool_src is not None:
                    src_text = tool_src.read_text(encoding="utf-8", errors="replace")
                    for flag in FLAG_RE.findall(bt):
                        if flag in GODOT_CLI_FLAGS:
                            continue
                        if flag not in src_text and flag not in story_main_text:
                            errors.append(f"line {lineno}: unknown flag `{flag}` for `{tool_src.relative_to(ROOT)}` (in `{bt}`)")
                else:
                    for flag in FLAG_RE.findall(bt):
                        if flag in GODOT_CLI_FLAGS:
                            continue
                        known_any = flag in story_main_text or any(
                            flag in (ROOT / p).read_text(encoding="utf-8", errors="replace")
                            for p in ("starter/new.py", "tools/play/draw.py", "tools/story/check.py", "tools/play/engine.py",
                                      "tools/play/place.py", "tools/play/lint.py", "tools/play/check.py",
                                      "tools/play/package_mac.py", "tools/play/web/pack.mjs", "tools/play/web/publish.mjs")
                        )
                        if not known_any:
                            errors.append(f"line {lineno}: unknown flag `{flag}` (in `{bt}`)")

            # Check Receiver.func() calls in backticks.
            for cm in CALL_RE.finditer(bt):
                recv, fn = cm.group(1), cm.group(2)
                if fn in BUILTIN_GD_METHODS:
                    continue
                gd_rel = RECEIVER_TO_GD.get(recv)
                if gd_rel:
                    funcs = gd_functions(ROOT / gd_rel)
                    if fn not in funcs:
                        errors.append(f"line {lineno}: `{gd_rel}` has no function `{fn}()` (in `{bt}`)")

            # Check bare `func()` calls against .gd files on the line and StoryGame hooks.
            if not CALL_RE.search(bt):
                for bm in BARE_CALL_RE.finditer(bt):
                    fn = bm.group(1)
                    if fn in BUILTIN_GD_METHODS or fn in ("func", "if", "for", "while", "var"):
                        continue
                    targets = list(gd_files_on_line)
                    targets.append(ROOT / "addons/anka_world/story/story_game.gd")
                    if not any(fn in gd_functions(t) for t in targets):
                        names = ", ".join(str(t.relative_to(ROOT)) for t in dict.fromkeys(targets))
                        errors.append(f"line {lineno}: function `{fn}()` not found in [{names}] (in `{bt}`)")

    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--file", type=Path, default=ROOT / "GAME_PLAYBOOK.md")
    args = parser.parse_args()
    errors = check_playbook(args.file)
    if errors:
        print(f"FAIL {args.file}: {len(errors)} error(s):", file=sys.stderr)
        for e in errors:
            print("  -", e, file=sys.stderr)
        return 1
    print(f"PASS game_playbook ({args.file.name}: files, folders, tool flags and .gd functions verified)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
