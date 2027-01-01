#!/bin/sh
# build.sh WORK [mesh]: the car from its measurements, in the outside folder WORK.
# Needs PYTHON with tools/vehicles' packages plus opencv, and Blender, both described in
# the engine's tools/vehicles/README.md. "mesh" stops before the traced light.
set -e
here=$(cd "$(dirname "$0")" && pwd)
export ATUM_WORLD=$(cd "$here/../../.." && pwd)
export PYTHONPATH="$ATUM_WORLD/tools${PYTHONPATH:+:$PYTHONPATH}"
export ASSET=${ASSET:-$ATUM_WORLD/assets/cars/model_y}
[ -n "$1" ] || { sed -n 2,5p "$0"; exit 1; }
mkdir -p "$1" "$ASSET"
export ASSET=$(cd "$ASSET" && pwd)
cd "$1"
cp "$here"/*.py "$here"/measured/* .
run() { echo "== $*"; "${PYTHON:-python3}" "$@"; }
run mirror.py          # the door mirror, carved from its outlines
run details.py         # the body: p2.npz
run cabin.py           # dash, doors, wheel, headliner: cab.npz
run tub.py             # floor, rear and boot
run seats.py           # seats and bench
if [ "${2:-}" = mesh ]; then exit 0; fi
# The cabin reads the exterior finishes and uses the installed fabric
# scans. Seed missing files in an isolated release, leaving existing ones.
source_asset="$ATUM_WORLD/assets/cars/model_y"
if [ ! -f "$ASSET/sheet.json" ]; then
    cp "$source_asset/sheet.json" "$ASSET/sheet.json"
fi
mkdir -p "$ASSET/scans"
for scan in "$source_asset"/scans/*.scan.bin; do
    if [ ! -f "$ASSET/scans/${scan##*/}" ]; then
        cp "$scan" "$ASSET/scans/"
    fi
done
run export.py p2.npz body.glb
run cabexport.py       # writes cabin.glb.bin and sheet.json into the asset
cp body.glb "$ASSET/body.glb.bin"
cd "$ATUM_WORLD"
run -m tools.vehicles.far --match-contact --far-limit .00065 "$ASSET"
