#!/bin/sh
# Builds the VF e34 in a folder of your choice:  PYTHON=... BLENDER=... sh recipes/cars/vinfast_vfe34/build.sh ~/vfe34-build
# Leaves vinfast_vfe34/ and, building on it, vinfast_vfe34_taxi/, Hanoi's cyan taxi: its folder holds only the parts and colours that differ. The taxi is built whole in
# whole_taxi/ first, for its shade. SAMPLES sets how fine that is traced. Needs no photograph.
set -e
HERE=$(cd "$(dirname "$0")" && pwd); export WORK=$(mkdir -p "$1" && cd "$1" && pwd)
export PYTHONPATH="$HERE:$HERE/measure${PYTHONPATH:+:$PYTHONPATH}"
P=${PYTHON:-python3}
"$P" "$HERE/shape.py"
assemble() {
  "$P" "$HERE/body.py"
  "$P" "$HERE/export.py" "$@"
}
export TAXI=0 ASSET="$WORK/vinfast_vfe34"
assemble

# The whole car casts shadows. Only the variant and its paint neighbours need a new trace.
set -- frames_black frames_paint caps_black body_decal body_signal
export TAXI=1 ASSET="$WORK/whole_taxi"
assemble variant "$@"
cd "$HERE/../../.."
"$P" -m tools.vehicles.variant "$WORK/whole_taxi" "$WORK/vinfast_vfe34" "$WORK/vinfast_vfe34_taxi" "$@" --without caps_paint
"$P" -m tools.vehicles.far --match-contact --far-limit .0012 --far-tread --priority-lamp beam "$WORK/vinfast_vfe34" "$WORK/vinfast_vfe34_taxi"
