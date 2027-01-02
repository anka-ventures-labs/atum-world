#!/usr/bin/env python3
"""Check starter/examples/salt_watch: story checker, GDScript lint, and self-playing test."""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXAMPLE = ROOT / "starter/examples/salt_watch"


def run(*cmd: object, cwd: Path | None = None) -> str:
    proc = subprocess.run([str(c) for c in cmd], cwd=cwd, capture_output=True, text=True, check=False)
    out = proc.stdout + proc.stderr
    assert proc.returncode == 0, f"Command failed ({proc.returncode}): {cmd}\n{out}"
    return out


def main() -> int:
    assert EXAMPLE.is_dir(), f"Missing example: {EXAMPLE}"
    total_bytes = sum(p.stat().st_size for p in EXAMPLE.rglob("*") if p.is_file())
    assert total_bytes < 300_000, f"Example exceeds 300 KB budget: {total_bytes} bytes"

    # 1. Static story check (--strict).
    said = run(sys.executable, ROOT / "tools/story/check.py", EXAMPLE / "game/data/manifest.json", "--strict")
    assert "0 errors, 0 warnings" in said, said

    # 2. Copy into a temp workspace with addons/anka_world linked, then lint + play through.
    godot = os.environ.get("GODOT", "godot")
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp) / "salt_watch"
        shutil.copytree(EXAMPLE, work)
        (work / "game/addons").mkdir(parents=True, exist_ok=True)
        os.symlink(ROOT / "addons/anka_world", work / "game/addons/anka_world")

        lint_out = run(sys.executable, ROOT / "tools/play/lint.py", work)
        assert "LINT OK" in lint_out, lint_out

        env = {**os.environ, "GODOT": godot}
        proc = subprocess.run(
            [sys.executable, str(ROOT / "tools/play/check.py"), str(work / "tests/checks.json")],
            capture_output=True,
            text=True,
            env=env,
            check=False,
        )
        out = proc.stdout + proc.stderr
        assert proc.returncode == 0 and "1 checks passed" in out, out

    print(f"PASS example salt_watch ({total_bytes / 1024:.1f} KiB, checker, lint, self-playing test)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
