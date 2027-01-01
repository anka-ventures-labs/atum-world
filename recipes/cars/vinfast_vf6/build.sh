#!/bin/sh
# build.sh WORK [measure PHOTOGRAPHS]: the finished files go to ASSET or WORK/asset. PYTHON as in tools/vehicles/README.md.
# With `measure` first the cameras and lines, from the folder that holds the pictures of photographs.json.
set -e
here=$(cd "$(dirname "$0")" && pwd); [ -n "$1" ] || { sed -n 2,3p "$0"; exit 1; }
mkdir -p "$1"; cd "$1"; export WORK=$PWD; py=${PYTHON:-python3}
if [ "$2" = measure ]; then
  "$py" "$here/measure/prep.py" "$3"; "$py" "$here/measure/ba.py" small.json "$here/measured"; "$py" "$here/measure/centred.py" small big; "$py" "$here/measure/lines.py" big
fi
"$py" "$here/body.py"
# Keep this recipe's original sampler. Setting BLENDER still selects Cycles.
if [ -z "${BLENDER:-}" ] && [ -z "${ATUM_OCCLUSION:-}" ]; then
  export ATUM_OCCLUSION=cpu
fi
"$py" "$here/export.py"
"$py" "$here/check.py" body.pkl
cd "$here/../../.." && "$py" -m tools.vehicles.far --match-contact --far-limit .00065 "${ASSET:-$WORK/asset}"
