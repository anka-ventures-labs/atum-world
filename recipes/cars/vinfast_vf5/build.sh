#!/bin/sh
# build.sh WORK: build the VF 5 in ASSET or WORK/asset from the saved measurements.
# Herio has its own build.sh and needs this car first.
set -e
here=$(cd "$(dirname "$0")" && pwd)
[ -n "$1" ] || { sed -n 2p "$0"; exit 1; }
mkdir -p "$1"
WORK=$(cd "$1" && pwd)
export WORK CAR=vinfast_vf5 ASSET="${ASSET:-$WORK/asset}"
py=${PYTHON:-python3}
cd "$WORK"
"$py" "$here/body.py"
"$py" "$here/export.py"
"$py" "$here/cabin.py"
"$py" "$here/check.py" "$ASSET"
cd "$here/../../.."
"$py" -m tools.vehicles.far --match-contact --far-limit .00065 "$ASSET"
