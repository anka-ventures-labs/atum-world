#!/bin/sh
# build.sh WORK [fast|near]: the scooter from its measured lines, in the outside folder WORK. PYTHON and BLENDER as in tools/vehicles/README.md, ASSET for another
# place than assets/bikes/vinfast_klara_s. The pictures are needed only to measure again (marks.py, lines.py, cover.py) and to look (check.py): PHOTOS names their folder.
set -e
here=$(cd "$(dirname "$0")" && pwd)
[ -n "$1" ] || { sed -n 2,3p "$0"; exit 1; }
engine=$(cd "$here/../../.." && pwd)
export ASSET=${ASSET:-"$engine/assets/bikes/${here##*/}"}
mkdir -p "$1" "$ASSET"
export WORK=$(cd "$1" && pwd)
export ASSET=$(cd "$ASSET" && pwd)
P=${PYTHON:-python3}
cd "$here"
echo "== body"
"$P" body.py none
# The rest of the bike imports the steering assembly for its wheel and
# brake sections. Keep the module alive and build that assembly once.
echo "== head and rest"
"$P" -c 'import head; head.write_head(); import rest; rest.write_rest()' none
"$P" export.py "${2:-}"
if [ "${2:-}" != fast ] && [ "${2:-}" != near ]; then
    cd "$engine"
    "$P" -m tools.vehicles.far --match-contact "$ASSET"
fi
