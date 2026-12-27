#!/bin/sh
# build.sh WORK [layout|fast|kept] builds the VF 7 from saved measurements.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
[ -n "${1:-}" ] || { sed -n 2p "$0"; exit 1; }
mkdir -p "$1"
work=$(cd "$1" && pwd)
atum=$(cd "${ATUM:-$here/../../..}" && pwd)
case "${2:-}" in
    layout) mode=layout ;;
    fast) mode=preview ;;
    ""|kept) mode=release; : "${ASSET:=$atum/assets/cars/vinfast_vf7}" ;;
    *) echo "Expected layout, fast, kept, or no argument" >&2; exit 1 ;;
esac
# Keep the established output convention, and only install verified files.
set -- "$here" "$work" "$mode"
if [ "$mode" != layout ] && [ -n "${ASSET:-}" ]; then
    mkdir -p "$ASSET"
    set -- "$@" --install "$(cd "$ASSET" && pwd)"
fi
cd "$atum"
exec "${PYTHON:-python3}" -m tools.vehicles.build "$@"
