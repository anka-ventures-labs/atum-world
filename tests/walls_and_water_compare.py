#!/usr/bin/env python3
"""Compare two directories of rendered PNGs pixel-by-pixel (mean abs diff / 255, max diff, p99 diff).

    python3 tests/walls_and_water_compare.py DIR_A DIR_B [--max-mean 1.0] [--expect-diff-min 0.2]
"""
import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image


def compare_pair(a_path: Path, b_path: Path) -> tuple[float, float, int]:
    a = np.asarray(Image.open(a_path).convert("RGB"), dtype=np.float32)
    b = np.asarray(Image.open(b_path).convert("RGB"), dtype=np.float32)
    if a.shape != b.shape:
        raise ValueError(f"Shape mismatch: {a_path} {a.shape} vs {b_path} {b.shape}")
    diff = np.abs(a - b)
    return float(diff.mean()), float(np.percentile(diff, 99)), int(diff.max())


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("dir_a", type=Path)
    ap.add_argument("dir_b", type=Path)
    ap.add_argument("--max-mean", type=float, default=1.0, help="Maximum allowed mean absolute diff per channel (0..255)")
    ap.add_argument("--expect-diff-min", type=float, default=None, help="If set, fail unless at least one image differs by >= this mean (for fault injection)")
    args = ap.parse_args()

    a_files = {p.name: p for p in sorted(args.dir_a.glob("*.png"))}
    b_files = {p.name: p for p in sorted(args.dir_b.glob("*.png"))}
    common = sorted(set(a_files) & set(b_files))
    if not common:
        sys.exit(f"FAIL: no common PNGs between {args.dir_a} and {args.dir_b}")

    worst_mean = 0.0
    max_observed = 0.0
    failures = []
    for name in common:
        mean_d, p99_d, max_d = compare_pair(a_files[name], b_files[name])
        worst_mean = max(worst_mean, mean_d)
        max_observed = max(max_observed, mean_d)
        print(f"  {name:24s} mean={mean_d:6.3f}/255  p99={p99_d:6.2f}  max={max_d:3d}")
        if args.expect_diff_min is None and mean_d > args.max_mean:
            failures.append(f"{name}: mean diff {mean_d:.3f}/255 > {args.max_mean:.3f}")

    if args.expect_diff_min is not None:
        if max_observed < args.expect_diff_min:
            sys.exit(f"FAIL fault not detected: max mean diff {max_observed:.3f}/255 < {args.expect_diff_min:.3f}")
        print(f"FAULT CAUGHT: max mean diff = {max_observed:.3f}/255 (>= {args.expect_diff_min:.3f})")
        return

    if failures:
        sys.exit("FAIL pixel comparison:\n  " + "\n  ".join(failures))
    print(f"PASS pixel comparison ({len(common)} images, worst mean={worst_mean:.3f}/255 <= {args.max_mean:.3f})")


if __name__ == "__main__":
    main()
