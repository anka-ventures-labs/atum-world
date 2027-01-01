#!/bin/sh
# build.sh [WORK] [quick|kept]. ASSET names the output folder. BLENDER traces the shade.
set -e
here=$(cd "$(dirname "$0")" && pwd)
export ENGINE="$(cd "$here/../../.." && pwd)"
export ASSET="${ASSET:-$ENGINE/assets/cars/vinfast_vf9}"
case "$ASSET" in /*) ;; *) ASSET=$PWD/$ASSET ;; esac
case "${1:-}" in
  ""|quick|kept) WORK=${WORK:-$(mktemp -d)} ;;
  *) WORK=$1; shift ;;
esac
mkdir -p "$WORK"
WORK=$(cd "$WORK" && pwd)
export WORK TMP_BAKE="${TMP_BAKE:-$WORK/bake}"
cd "$here"
"${PYTHON:-python3}" export.py "$@"
cd "$ENGINE"
"${PYTHON:-python3}" -m tools.vehicles.far --match-contact --far-limit .00065 "$ASSET"
