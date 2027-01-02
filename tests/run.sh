#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
# Six parts that share nothing run beside each other, each in a folder of its own. `tests/run.sh streets` runs one.
# A new part goes into .github/workflows/native.yml too, which runs them on separate machines.
parts='picture things streets country light copies'
if [ -z "${ANKA_PART:-}" ]; then
  for p in "$@"; do
    case " $parts " in *" $p "*) ;; *) echo "No part called $p. There are: $parts"; exit 1;; esac
  done
  [ $# = 0 ] || parts=$*
  # The impact trials use no fixtures from the rest of things. Give them
  # their own process group and work folder, including for a named run.
  case " $parts " in *" things "*) parts="impact $parts" ;; esac
  logs=$(mktemp -d)
  ids=
  # Each part leads a group of processes, so that whatever it has started ends with it.
  halt() { for id in $ids; do kill -s "$1" -- "-$id" 2>/dev/null || kill -s "$1" "$id" 2>/dev/null || :; done; }
  trap 'halt TERM; wait; rm -rf "$logs"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM HUP
  for p in $parts; do
    ANKA_PART=$p python3 -c 'import os, sys; os.setpgrp(); os.execvp(sys.argv[1], sys.argv[1:])' sh tests/run.sh >"$logs/$p" 2>&1 & ids="$ids $!"
  done
  bad=0
  set -- $parts
  for id in $ids; do
    said=
    wait "$id" || said=failed
    # Whatever printed an error has not passed, whoever printed it and however it ended.
    if grep -q 'ERROR:' "$logs/$1"; then said=failed; fi
    cat "$logs/$1"
    [ -z "$said" ] || { bad=1; echo "FAILED: $1"; }
    shift
  done
  ids=
  exit $bad
fi
part() { [ "$1" = "$only" ]; }
only=$ANKA_PART
began=$(date +%s)
work=$(mktemp -d)
log="$work/smoke.log"
# A Godot that hangs is ended after four minutes, and says where it was.
printf '#!/bin/sh\nexec python3 "%s/tests/limited.py" 240 "%s" "$@"\n' "$PWD" "${GODOT:-godot}" >"$work/godot"
chmod +x "$work/godot"
export GODOT="$work/godot"
light=
# An early end stops the test beside it before its folder goes.
drive=
ride=
ruins=
trap 'for id in $light $drive $ride $ruins; do kill "$id" 2>/dev/null || :; wait "$id" 2>/dev/null || :; done; rm -rf "$work"; echo "-- $only: $(($(date +%s) - began)) s"' EXIT
trap 'exit 143' INT TERM HUP
# The longest test needs no Godot, so it runs beside the others.
if part light && python3 -c 'import numpy, PIL, embreex' 2>/dev/null; then
  mkdir "$work/light"
  python3 tests/roomlight.py "$work/light" >"$work/light.log" 2>&1 & light=$!
fi
if part copies; then
if python3 -c 'import numpy, scipy, shapely, meshoptimizer' 2>/dev/null; then
  python3 tests/light_copies.py
else
  echo 'SKIP light copies: numpy, scipy, shapely or meshoptimizer is not installed'
fi
fi
if part picture; then
for test in prints shutter story_shell keys; do
  "${GODOT:-godot}" --headless --path . --quit-after 60 --script "tests/anka_$test.gd" -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  cat "$log"
  grep -qi "^ANKA $test OK" "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
done
"${GODOT:-godot}" --headless --path . --script tests/anka_screens.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA SCREENS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --script tests/anka_journal.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA JOURNAL OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --script tests/anka_touch.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA TOUCH OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
if ! "${GODOT:-godot}" --headless --path . --quit-after 30 --script res://tests/smoke.gd -- "$work" >"$log" 2>&1; then
  cat "$log"; exit 1
fi
cat "$log"
! grep -q 'ERROR:' "$log" || exit 1
grep -q '^PASS ' "$log"
"${GODOT:-godot}" --headless --no-header --path . --script res://tests/measure.gd -- "$work" >"$work/report.json"
python3 - "$work/report.json" <<'PYTHON'
import json, sys
chart = json.load(open(sys.argv[1]))["chart.png"]
assert chart["samples"] == 15 and chart["mean_y"] == 102
assert chart["p5_y"] == 0 and chart["p95_y"] == 255
print("PASS capture folder and chart measurements")
PYTHON
"${GODOT:-godot}" --headless --path . --quit-after 300 --script res://tests/anka_lighting.gd >"$work/lighting.log" 2>&1 || { cat "$work/lighting.log"; exit 1; }
cat "$work/lighting.log"
grep -q '^anka lighting ok' "$work/lighting.log"
if grep -q 'ERROR:' "$work/lighting.log"; then exit 1; fi
python3 - "$work" <<'PYTHON'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
sample = dict(hour=14, rain=0, calls=1, tier="test", lab=dict(
    eye_m=[0, 1, 2], forward=[0, 0, -1], up=[0, 1, 0], fov_degrees=60,
    pixels=[20, 10], display=json.loads((root / "report.json").read_text())["chart.png"]))
for key in ("original", "repeat", "eye_m", "hour", "rain", "tier", "blank"):
    view = json.loads(json.dumps(sample))
    if key == "eye_m":
        view["lab"]["eye_m"][0] += 0.01
    elif key == "blank":
        view["lab"]["display"]["black_fraction"] = 1
    elif key == "repeat":
        view["calls"] = 2
    elif key != "original":
        view[key] = 99
    (root / (key + ".json")).write_text(json.dumps({"view": view}))
PYTHON
compare() {
  "${GODOT:-godot}" --headless --no-header --path . --script tests/compare.gd -- "$work/original.json" "$work/$1.json"
}
compare repeat >"$work/delta.json"
python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))["view"]["calls"] == 1' "$work/delta.json"
for field in eye_m hour rain tier blank; do
  if compare "$field" >"$log" 2>&1; then cat "$log"; exit 1; fi
  if grep 'ERROR:' "$log"; then exit 1; fi
  grep -q "Rejected view / $field" "$log"
done
echo 'PASS camera registration and invalid frame rejection'
"${GODOT:-godot}" --headless --path . --quit-after 6 --script tests/viewport.gd >"$log" 2>&1
cat "$log"
grep -q '^PASS viewport configuration' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_environment.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^anka environment passed' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_vegetation.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA VEGETATION OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_flashes.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^anka flashes ok' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_shore.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA SHORE OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_access.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA ACCESS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 30 --script tests/shelter.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^PASS rotated roof' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 180 --script tests/anka_sea_mist.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA SEA MIST OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
if python3 -c 'import numpy, PIL' 2>/dev/null; then
  python3 tests/evening_light_data.py "$work/evening_light" | grep '^EVENING LIGHT DATA OK'
  "${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_evening_light.gd -- "$work/evening_light" >"$log" 2>&1 || { cat "$log"; exit 1; }
  cat "$log"
  grep -q '^ANKA EVENING LIGHT OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
else
  echo 'SKIP evening light: numpy or Pillow is not installed'
fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script res://tests/anka_architecture.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^Anka architecture passed' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --script res://tests/anka_dusk.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^anka_dusk passed' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_room.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA ROOM OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_people.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA PEOPLE OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --script tests/anka_performer.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PERFORMER OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_passes.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PASSES OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --script tests/anka_visitors.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA VISITORS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 200 --script tests/anka_cast.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA CAST OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --fixed-fps 60 --quit-after 1500 --script tests/anka_person.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PERSON OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_person_contacts.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PERSON CONTACTS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_person_talk.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PERSON TALK OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_person_walk.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PERSON WALK OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_person_seat.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PERSON SEAT OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_standin.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA STANDIN OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_gestures_two.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA GESTURES TWO OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --script tests/anka_gathering.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA GATHERING OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
fi
if part things; then
"${GODOT:-godot}" --headless --path . --quit-after 300 --script res://tests/anka_fighting.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q "^ANKA FIGHTING OK" "$log"
if grep -q "ERROR:" "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --fixed-fps 60 --path . --quit-after 3000 --script res://tests/anka_fights.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q "^ANKA FIGHTS OK" "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then exit 1; fi
if command -v node >/dev/null; then
  node tests/stream.mjs
  node tests/page.mjs
  node tests/web_integrity.mjs
  node tests/web_speed.mjs
  node tests/web_phone.mjs
  node tests/web_phone_speed.mjs
  node tests/web_packs.mjs
fi
"${GODOT:-godot}" --headless --path . --script tests/anka_scripts.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA SCRIPTS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --script res://tests/anka_browser.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA BROWSER OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --script res://tests/anka_trip.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA TRIP OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --script res://tests/anka_line.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA LINE OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 30 --script res://tests/anka_campaign.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA CAMPAIGN OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 30 --script res://tests/anka_walker.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA WALKER OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then cat "$log"; exit 1; fi
python3 tests/story_check.py
"${GODOT:-godot}" --headless --path . --quit-after 30000 --script res://tests/anka_story_host.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA STORY HOST OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 30000 --script res://tests/anka_story_mechanics.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA STORY MECHANICS OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script res://tests/anka_rooms.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA ROOMS OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --script res://tests/anka_parking.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PARKING OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script res://tests/anka_pullout.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PULLOUT OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script res://tests/anka_wayside.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA WAYSIDE OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script res://tests/anka_corridor.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA CORRIDOR OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script res://tests/anka_save_migrations.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA SAVE MIGRATIONS OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script res://tests/anka_manoeuvre.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA MANOEUVRE OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 100 --script tests/anka_display.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA DISPLAY OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 100 --script tests/anka_phone_display.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA PHONE DISPLAY OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_craft.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA CRAFT OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_player.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PLAYER OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_looks.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA LOOKS OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_gestures.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA GESTURES OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_vehicle.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^anka vehicle passed' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/ground_shade.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^GROUND SHADE OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_car.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA CAR OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
mkdir "$work/compat-car"
"${GODOT:-godot}" --headless --rendering-method gl_compatibility --path . --quit-after 600 --script tests/anka_car.gd -- "$work/compat-car" >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA CAR OK gl_compatibility$' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/vf_series.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^VF SERIES OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/special_contact.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^SCOOTER CONTACT OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_bike.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA BIKE OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_two_wheels.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA TWO WHEELS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_horses.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA HORSES OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_climbing.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA CLIMBING OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_bow.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA BOW OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_everyday.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA EVERYDAY OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 6000 --script tests/anka_tuck.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA TUCK OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 6000 --script tests/anka_footpath.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA FOOTPATH OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 6000 --script tests/anka_cruise.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA CRUISE OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_panels.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PANELS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_cable.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA CABLE OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
fi
if part impact; then
for case_id in impact_response impact_audio bending released eruption landing panes fragments repair street_flight panel_damage furniture store heat severe_damage debris_budget vehicle_store mechanical skin structure5 response5 after5 street6 shop6 dynamics6 cut6 living6 impact7 occupants7 materials7 bays7 controls7 pairs8 suspension8 restraints8 junction8 debris8 pairs9 mechanics9 occupants9 fragments9 pileup9 metal10 glass10 parts10 cooling10 wreck10 ride11 shell11 bay11 debris11 weight11 sections12 engine12 wheel12 skid12 frame12; do
  "${GODOT:-godot}" --headless --fixed-fps 60 --path . --quit-after 1900 --script "tests/anka_$case_id.gd" >"$log" 2>&1 || { cat "$log"; exit 1; }
  cat "$log"
  grep -q '^ANKA .* OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
done
for run in full slow brake driver contact; do
  "${GODOT:-godot}" --headless --fixed-fps 60 --path . --quit-after 1100 --script tools/impact/block.gd -- test "$run" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA BLOCK OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
done
for version in four five; do
  for trial in parking pillar crossing shop fuel queue return; do
    "${GODOT:-godot}" --headless --fixed-fps 60 --path . --quit-after 760 tools/impact/crash_lab.tscn -- "$trial" check "$version" >"$log" 2>&1 || { cat "$log"; exit 1; }
    grep '^ANKA TRIAL OK' "$log" || { cat "$log"; exit 1; }
    if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  done
done
for shot in blast wall roll; do
  "${GODOT:-godot}" --headless --fixed-fps 30 --path . --quit-after 300 --script tools/impact/stunts.gd -- "$shot" new "$work" test >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA STUNT OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
done
for shot in window timber freight house stop convoy flight; do
  case "$shot" in window|timber|freight|house) reel=district ;; *) reel=road ;; esac
  "${GODOT:-godot}" --headless --fixed-fps 30 --path . --quit-after 420 --script "tools/impact/$reel.gd" -- "$shot" new "$work" test >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA .* OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
done
fi
if part things; then
for case_id in spatial gameplay regard guards staging scenes camera cutaway steam; do
  "${GODOT:-godot}" --headless --path . --quit-after 120 --script "tests/anka_$case_id.gd" >"$log" 2>&1 || { cat "$log"; exit 1; }
  cat "$log"
  grep -iq "^ANKA $case_id OK" "$log"
  if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then exit 1; fi
done
"${GODOT:-godot}" --headless --rendering-method gl_compatibility --path . --quit-after 120 --script tests/anka_cutaway.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep -q '^ANKA CUTAWAY OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_contact.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^anka contact passed' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_audio.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA AUDIO OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 1500 --script tests/anka_acoustics.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA ACOUSTICS OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_room_sound.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
cat "$log"
grep -q '^ANKA ROOM SOUND OK' "$log"
if grep -Ei 'ERROR:|leaked|RID.*in use' "$log"; then exit 1; fi
if python3 -c 'import numpy' 2>/dev/null; then
  python3 tests/sound_bank.py
else
  echo 'SKIP sound bank: numpy is not installed'
fi
if python3 -c 'import numpy, scipy, shapely, mapbox_earcut, meshoptimizer' 2>/dev/null; then
  python3 tests/vehicle_tools.py
  python3 tests/vehicle_meshes.py
  python3 tests/arch_clearance.py
  python3 -m tools.vehicles.arches assets/cars/*/ --report "$work/arches.json"
  python3 tests/fleet_release.py
  python3 tests/traffic_contact.py
  python3 -m tools.vehicles.fleet --report "$work/fleet.json"
  python3 tests/vf_series.py
  python3 tests/common_cars_tools.py
  python3 tests/common_cars.py
  python3 tests/special_surfaces.py
  python3 tests/special_rolling.py
  python3 tests/special_fairings.py
  python3 tests/body_panels.py
  python3 tests/vehicle_build.py
  python3 tests/vf7.py
  python3 tests/two_wheels.py "$work"
  python3 tests/adopt_car.py
  python3 tests/plates.py
  python3 tests/seat_person.py
  python3 tests/stand_person.py
  python3 tests/measured.py
else
  echo 'SKIP vehicle tools: numpy, scipy, shapely, mapbox_earcut or meshoptimizer is not installed'
fi
if python3 -c 'import numpy, PIL' 2>/dev/null; then
  python3 tests/person_maps.py "$work"
  python3 tests/look.py "$work"
  python3 tests/light_parts.py "$work"
else
  echo 'SKIP character maps and the look of photographs: numpy and Pillow are not installed'
fi
if python3 -c 'import numpy, PIL, meshoptimizer' 2>/dev/null; then
  python3 tests/crowd.py "$work" | grep '^PASS crowd'
else
  echo 'SKIP crowd: numpy, Pillow or meshoptimizer is not installed'
fi
if python3 -c 'import numpy, shapely, mapbox_earcut, PIL' 2>/dev/null; then
  python3 tests/fronts.py "$work" | grep '^PASS'
  "${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_fronts.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA FRONTS OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
  python3 tests/walls_and_water_data.py "$work/walls_and_water" | grep '^WALLS AND WATER DATA OK'
  "${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_walls_and_water.gd -- "$work/walls_and_water" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA WALLS AND WATER OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  if python3 -c 'import cv2, scipy' 2>/dev/null; then python3 tests/fronts_read.py "$work" | grep '^PASS'; else echo 'SKIP fronts from a photograph: cv2 or scipy is not installed'; fi
else
  echo 'SKIP fronts: numpy, shapely, mapbox_earcut or Pillow is not installed'
fi
python3 tests/polyhaven.py
python3 tests/shadow.py
if python3 -c 'import numpy, scipy, PIL' 2>/dev/null; then
  python3 tests/relief.py
  python3 tests/sprigs.py
else
  echo 'SKIP relief and sprigs: numpy, scipy or Pillow is not installed'
fi
if python3 -c 'import numpy, scipy, shapely, mapbox_earcut, PIL' 2>/dev/null; then
  python3 tests/lot.py
  python3 tests/yards.py
  python3 tests/venue.py "$work/venue"
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_venue.gd -- "$work/venue" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA VENUE OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  if python3 -c 'import rasterio' 2>/dev/null; then python3 tests/worn.py; python3 tests/kerbs.py; else echo 'SKIP the surface of roads and their kerbs: rasterio is not installed'; fi
else
  echo 'SKIP car parks: numpy, scipy, shapely, mapbox_earcut or Pillow is not installed'
fi
"${GODOT:-godot}" --headless --path . --quit-after 100 --script tests/vf7.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^VF 7 RIG OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_rookery.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA ROOKERY OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --script tests/anka_far_vehicles.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA FAR VEHICLES OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_lot.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA LOT OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_kerb.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA KERB OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_signals.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA SIGNALS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_crossers.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA CROSSERS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_worn.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA WORN OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_pictures.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PICTURES OK' "$log"
python3 tests/packed.py
python3 tests/try_place.py
if grep -q 'ERROR:' "$log"; then exit 1; fi
if python3 -c 'import numpy, scipy' 2>/dev/null; then
  python3 tests/stones.py
  python3 tests/crowns.py
  python3 tests/ground.py
else
  echo 'SKIP stones and ground: numpy or scipy is not installed'
fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_stones.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA STONES OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/assets.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ASSETS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script res://tests/anka_handling.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA HANDLING OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script res://tests/anka_weapons.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA WEAPONS OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script res://tests/anka_blades.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA BLADES OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 3000 --script res://tests/anka_thrown.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA THROWN OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
"${GODOT:-godot}" --headless --path . --fixed-fps 60 --quit-after 90000 --script res://tests/anka_reacting.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA REACTING OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
# Faster than the clock, or two minutes of falling bricks would take two minutes.
"${GODOT:-godot}" --headless --path . --fixed-fps 60 --quit-after 90000 --script res://tests/anka_breaking.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA BREAKING OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
for one in aim scope impact report jolt belt flip hands; do
  "${GODOT:-godot}" --headless --path . --quit-after 6000 --script "res://tests/anka_$one.gd" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep "^ANKA $(echo "$one" | tr a-z A-Z) OK" "$log"
  if grep 'ERROR:' "$log"; then exit 1; fi
done
python3 tests/weapon_roster.py
if python3 -c 'import numpy, PIL, scipy' 2>/dev/null; then
  python3 tests/hand_poses.py >"$log" 2>&1 || { cat "$log"; exit 1; }
  tail -1 "$log"
  python3 tests/weapon_dress.py "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  if grep 'ERROR:' "$log"; then exit 1; fi
  grep -E '^(PASS|SKIP) ' "$log"
else
  echo 'SKIP weapon model: numpy, Pillow or scipy is not installed'
fi
if python3 -c 'import numpy' 2>/dev/null; then
  python3 tests/solids.py "$work"
  "${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/solids.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA SOLIDS OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
else
  echo 'SKIP solids: numpy is not installed'
fi
if python3 -c 'import numpy' 2>/dev/null; then
  python3 tests/walking.py "$work"
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_walking.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA WALKING OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
else
  echo 'SKIP walking: numpy is not installed'
fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_footing.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA FOOTING OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
if python3 -c 'import numpy' 2>/dev/null; then
  python3 tests/measuring.py "$work"
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_measuring.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA MEASURING OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
else
  echo 'SKIP measuring: numpy is not installed'
fi
if python3 -c 'import numpy, shapely, mapbox_earcut, PIL' 2>/dev/null; then
  python3 tests/fronts.py "$work" | grep '^PASS'
  "${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_fronts.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA FRONTS OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
  if python3 -c 'import cv2, scipy' 2>/dev/null; then python3 tests/fronts_read.py "$work" | grep '^PASS'; else echo 'SKIP fronts from a photograph: cv2 or scipy is not installed'; fi
else
  echo 'SKIP fronts: numpy, shapely, mapbox_earcut or Pillow is not installed'
fi
if python3 -c 'import numpy' 2>/dev/null; then
  python3 tests/far_blocks.py "$work/far_blocks" | grep '^PASS'
  "${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_far_blocks.gd -- "$work/far_blocks" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA FAR BLOCKS OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
else
  echo 'SKIP far blocks: numpy is not installed'
fi
if python3 -c 'import numpy, scipy, shapely, mapbox_earcut, PIL' 2>/dev/null; then
  python3 tests/suspension.py
  python3 tests/houses.py "$work" | grep '^PASS'
  python3 tests/kerb_corner.py | grep '^PASS'
  python3 tests/bounds.py "$work" | grep '^BOUNDS OK'
  python3 tests/lone_houses.py "$work" | grep '^PASS'
  "${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_houses.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA HOUSES OK' "$log"
  if grep 'ERROR:' "$log" | grep -v 'are not whole'; then exit 1; fi
else
  echo 'SKIP houses: numpy, scipy, shapely, mapbox_earcut or Pillow is not installed'
fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_pictures.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PICTURES OK' "$log"
if grep -q 'ERROR:' "$log"; then exit 1; fi
if python3 -c 'import numpy, PIL' 2>/dev/null; then
  python3 tests/outlook.py "$work"
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_outlook.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA OUTLOOK OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
else
  echo 'SKIP outlook: numpy or Pillow is not installed'
fi
fi
if part streets; then
"${GODOT:-godot}" --headless --path . --script tests/anka_solid_jumps.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA SOLID JUMPS OK' "$log" || { cat "$log"; exit 1; }
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --script tests/anka_pavement.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PAVEMENT OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 60 --script tests/anka_directions.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA DIRECTIONS OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
if python3 -c 'import numpy, shapely, mapbox_earcut, PIL' 2>/dev/null && [ -d tools/streets/node_modules ]; then
  python3 tests/streets.py "$work"
  "${GODOT:-godot}" --headless --path . --script tests/anka_bodies.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA BODIES OK' "$log" || { cat "$log"; exit 1; }
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  python3 tests/streets_sources.py build
  python3 tests/grounds.py
  python3 tests/view_poses.py
  python3 tests/frontages.py
  "${GODOT:-godot}" --headless --path . --quit-after 120 --script tests/anka_gardens.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep "^GARDEN FURNITURE OK" "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  python3 tests/shores.py
  "${GODOT:-godot}" --headless --path . --quit-after 120 --script tests/anka_rail.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep "^ANKA RAIL OK" "$log"
  if grep -q "ERROR:" "$log"; then exit 1; fi
  python3 tests/finish.py "$work"
  python3 tests/town_checks.py "$work"
  "${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_finish.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA FINISH OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
  "${GODOT:-godot}" --headless --path . --script tests/anka_driver.gd -- "$work" 2 town_right >"$work/right.log" 2>&1 & drive=$!
  "${GODOT:-godot}" --headless --path . --script tests/anka_ride.gd -- "$work" >"$work/ride.log" 2>&1 & ride=$!
  "${GODOT:-godot}" --headless --fixed-fps 60 --path . --script tests/anka_blows.gd -- "$work/town_right" "$work/town_left" "$work/town_high" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA BLOWS OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  "${GODOT:-godot}" --headless --fixed-fps 60 --path . --script tests/anka_wrecks.gd -- "$work/town_right" "$work/town_left" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA WRECKS OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  python3 tests/fronts.py "$work" town_right town_left town_close
  "${GODOT:-godot}" --headless --fixed-fps 60 --path . --quit-after 1600 --script tests/anka_panes.gd -- "$work/dressed" "$work/town_right" "$work/town_left" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA PANES OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  for town in town_right town_left town_high; do
    "${GODOT:-godot}" --headless --fixed-fps 60 --path . --quit-after 1600 --script tests/anka_street_flight.gd -- "$work/$town" >"$log" 2>&1 || { cat "$log"; exit 1; }
    grep '^ANKA STREET FLIGHT OK' "$log"
    if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  done
  "${GODOT:-godot}" --headless --fixed-fps 60 --path . --script tests/anka_ruins.gd -- "$work/dressed" "$work/town_close" "$work/town_high" >"$work/ruins.log" 2>&1 & ruins=$!
  "${GODOT:-godot}" --headless --fixed-fps 60 --path . --script tests/anka_ruins.gd -- "$work/dressed" "$work/town_right" "$work/town_left" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA RUINS OK' "$log"
  wait "$ruins" || { ruins=; cat "$work/ruins.log"; exit 1; }
  ruins=
  grep '^ANKA RUINS OK' "$work/ruins.log"
  if grep 'ERROR:' "$work/ruins.log"; then exit 1; fi
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_underfoot.gd -- "$work/town_right" "$work/town_left" "$work/town_high" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA UNDERFOOT OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  python3 tests/kerb_street.py "$work"
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_standing.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA STANDING OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  python3 tests/street_furniture.py "$work/street_furniture"
  "${GODOT:-godot}" --headless --fixed-fps 60 --path . --quit-after 600 --script tests/anka_street_furniture.gd -- "$work/street_furniture" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA STREET FURNITURE OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  python3 tests/bank.py "$work"
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_bank.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA BANK OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  "${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_bits.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA BITS OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  "${GODOT:-godot}" --headless --path . --quit-after 3000 --script tests/anka_streets.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA STREETS OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
  wait "$ride" || { ride=; cat "$work/ride.log"; exit 1; }
  ride=
  grep '^ANKA RIDE OK' "$work/ride.log"
  if grep 'ERROR:' "$work/ride.log"; then exit 1; fi
  "${GODOT:-godot}" --headless --path . --script tests/anka_take_ride.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA TAKE RIDE OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  # The starter in a town, with the shared car and sounds.
  play="$work/play"
  mkdir -p "$play/addons" "$play/assets/cars" "$play/assets/sounds"
  cp -R starter/place/game/. starter/place/tests/start.gd "$play"
  cp -R "$work/town_left" "$play/data/town"
  echo '[{"at": [40, 12], "yaw": 0.3, "car": "vw_t1"}]' >"$play/data/parked.json"
  echo '[{"at": [42, 16], "yaw": 0.3, "who": "f17"}]' >"$play/data/people.json"
  echo '{"people": [{"at": [44, 16], "yaw": 0.3, "who": "lookout/m16"}], "things": [{"what": "parasol", "at": [44, 17]}]}' >"$play/data/gathering.json"
  ln -s "$PWD/addons/anka_world" "$play/addons/anka_world"
  ln -s "$PWD/assets/cars/model_y" "$play/assets/cars/model_y"
  ln -s "$PWD/assets/cars/vw_t1" "$play/assets/cars/vw_t1"
  ln -s "$PWD/assets/sounds/everyday" "$play/assets/sounds/everyday"
  # Dressed, with people and scooters in its streets.
  mkdir -p "$play/assets/people" "$play/assets/bikes"
  python3 -m tools.finish.dress "$play/data/town" "$play/data/finish" tropical_city >"$log"
  ln -s "$PWD/assets/finish" "$play/assets/finish"
  ln -s "$PWD/assets/people/walkers" "$play/assets/people/walkers"
  ln -s "$PWD/assets/bikes/vinfast_evo200" "$play/assets/bikes/vinfast_evo200"
  ln -s "$PWD/assets/people/lookout" "$play/assets/people/lookout"
  "${GODOT:-godot}" --headless --path "$play" --quit-after 3000 --script start.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^START OK, on foot and at the wheel' "$log"
  if grep -A3 'ERROR:' "$log"; then exit 1; fi
  # The same town measured at the wheel and on foot.
  echo '[{"id": "a", "car": [40, 12], "way": [0, -1], "hour": 10}, {"id": "b", "at": [42, 1.6, 16], "look": [42, 1.6, 0], "hour": 20}]' >"$play/data/drive.json"
  for t in numbers cpu; do
    [ -e /proc/self/stat ] || [ "$t" = numbers ] || continue
    "${GODOT:-godot}" --headless --path "$play" --script "$PWD/tools/play/$t.gd" -- --settle 2 --seconds 0.1 --frames 5 >"$log" 2>&1 || { cat "$log"; exit 1; }
    grep -E '^(NUMBERS|CPU) DONE' "$log"
    if grep -A3 -E 'ERROR:|left out' "$log"; then exit 1; fi
  done
  "${GODOT:-godot}" --headless --path . --script tests/anka_street_life.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA STREET LIFE OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
  wait "$drive" || { drive=; cat "$work/right.log"; exit 1; }
  drive=
  "${GODOT:-godot}" --headless --path . --script tests/anka_driver.gd -- "$work" 2 town_left,town_high >"$log" 2>&1 || { cat "$log"; exit 1; }
  for l in "$log" "$work/right.log"; do
    grep '^ANKA DRIVER OK' "$l"
    if grep -q 'ERROR:' "$l"; then exit 1; fi
  done
else
  echo 'SKIP streets: numpy, shapely, mapbox_earcut or Pillow is not installed, or npm ci --prefix tools/streets was not run'
fi
fi
if part country; then
python3 tests/shader_names.py
python3 tests/shader_places.py
python3 tests/shader_pictures.py
"${GODOT:-godot}" --headless --path . --quit-after 2400 --script tests/anka_far_land.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA FAR LAND OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
if python3 -c 'import numpy, PIL' 2>/dev/null; then
  python3 tests/far_country_data.py "$work/far_country" | grep '^FAR COUNTRY DATA OK'
  "${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_far_country.gd -- "$work/far_country" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA FAR COUNTRY OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
else
  echo 'SKIP far country: numpy or Pillow is not installed'
fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_middle.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA MIDDLE OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
python3 tests/circles.py
if python3 -c 'import numpy, shapely' 2>/dev/null; then
  python3 tests/land_profile.py "$work/profile"
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_profile.gd -- "$work/profile" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA PROFILE OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  if python3 -c 'import scipy' 2>/dev/null; then
    python3 tests/profile_land.py "$work/scenery"
    "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_profile_land.gd -- "$work/scenery" >"$log" 2>&1 || { cat "$log"; exit 1; }
    grep '^ANKA PROFILE LAND OK' "$log"
    if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
    python3 tests/profile_drive.py "$work/drive-survey"
    "${GODOT:-godot}" --headless --path . --quit-after 2400 --script tests/anka_profile_drive.gd -- "$work/drive-survey" >"$log" 2>&1 || { cat "$log"; exit 1; }
    grep '^ANKA PROFILE DRIVE OK' "$log"
    if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  else
    echo 'SKIP profile scenery: scipy is not installed'
  fi
else
  echo 'SKIP profile: numpy or shapely is not installed'
fi
if python3 -c 'import numpy, scipy, shapely, mapbox_earcut, PIL, cv2' 2>/dev/null && [ -d tools/streets/node_modules ]; then
  python3 tests/planted_borders.py
  python3 tests/planting.py "$work" >"$work/plants.log" 2>&1 & light=$!
  python3 tests/scanned_plants.py "$work" >"$work/scanned.log" 2>&1 || { cat "$work/scanned.log"; exit 1; }
  grep '^PASS' "$work/scanned.log"
  python3 tests/along.py "$work/along"
  python3 tests/scattered.py
  python3 tests/traced.py "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^traced: all good' "$log"
  python3 tests/homes.py "$work"
  for one in sheet homes; do
    "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_$one.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
    grep '^ANKA [A-Z]* OK' "$log"
    if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  done
  python3 tests/laser_trees.py | grep '^LASER TREES OK'
  python3 tests/falls.py "$work"
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_falls.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA FALLS OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  python3 tests/swell.py "$work"
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_swell.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA SWELL OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  python3 tests/kerbside.py
  GODOT="${GODOT:-godot}" python3 tests/roadside.py | grep '^ROADSIDE OK'
  python3 tests/road.py "$work" >"$work/roads.log" 2>&1 & drive=$!
  python3 tests/country.py "$work"
  wait "$drive" || { drive=; cat "$work/roads.log"; exit 1; }
  drive=
  grep '^PASS' "$work/roads.log"
  wait "$light" || { light=; cat "$work/plants.log"; exit 1; }
  light=
  grep '^PASS' "$work/plants.log"
  for t in planting hedges country; do
    "${GODOT:-godot}" --headless --path . --quit-after 600 --script "tests/anka_$t.gd" -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
    if grep -q 'ERROR:' "$log" || ! grep -E '^ANKA (PLANTING|HEDGES|COUNTRY) OK' "$log"; then cat "$log"; exit 1; fi
  done
  "${GODOT:-godot}" --headless --path . --script tests/anka_onward.gd -- "$work" road_south road_east >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep -E '^(PASS|ANKA ONWARD OK)' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  # A stretch that cannot be read says so, and that is all that goes wrong.
  "${GODOT:-godot}" --headless --path . --script tests/anka_onward.gd -- "$work" broken road_south >"$log" 2>&1 || { sed 's/ERROR:/error/' "$log"; exit 1; }
  grep -E '^ANKA ROAD ENDS OK' "$log"
  if grep -q 'SCRIPT ERROR' "$log"; then cat "$log"; exit 1; fi
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_underfoot.gd -- "$work/coast_right/town" "$work/coast_left/town" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA UNDERFOOT OK' "$log"
  if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_coast_sound.gd -- "$work" "$work/coast_right" "$work/coast_left" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep -E '^ANKA COAST SOUND OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
  for t in land thicket; do
    "${GODOT:-godot}" --headless --path . --script tests/anka_quit.gd -- $t >"$log" 2>&1 || { cat "$log"; exit 1; }
    grep -q '^ANKA QUIT OK' "$log"
    if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  done
  echo 'PASS quitting while others work'
else
  echo 'SKIP country: numpy, scipy, shapely, mapbox_earcut, Pillow or opencv is not installed, or npm ci --prefix tools/streets was not run'
fi
fi
if part light; then
python3 tests/game_playbook.py
python3 tests/store.py
python3 tests/place.py
python3 tests/mounted_place.py
python3 tests/starter.py
python3 tests/example_salt_watch.py
python3 tools/play/lint.py --include-addons .
python3 tests/play_tools.py
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_sloped_lawn.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA SLOPED LAWN OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_sky_compatibility.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA SKY COMPATIBILITY OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_web_budgets.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA WEB BUDGETS OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
"${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_profile_exclusions.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
grep '^ANKA PROFILE EXCLUSIONS OK' "$log"
if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
# CI installs the drivers. Let draw.py report missing dependencies there instead of passing without pictures.
if [ "$(uname)" = Darwin ] || [ "${GITHUB_ACTIONS:-}" = true ] || { command -v xvfb-run >/dev/null && ls /usr/share/vulkan/icd.d/lvp_icd*.json >/dev/null 2>&1; }; then
  for way in forward_plus gl_compatibility; do
    python3 tools/play/draw.py --path . --rendering-method "$way" --resolution 320x200 --script tests/anka_sloped_lawn.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
    grep "^ANKA SLOPED LAWN OK $way\$" "$log" || { cat "$log"; exit 1; }
    if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
    python3 tools/play/draw.py --path . --rendering-method "$way" --resolution 320x200 --script tests/anka_sky_compatibility.gd >"$log" 2>&1 || { cat "$log"; exit 1; }
    grep "^ANKA SKY COMPATIBILITY OK $way\$" "$log" || { cat "$log"; exit 1; }
    if grep -q 'ERROR:' "$log"; then cat "$log"; exit 1; fi
  done
else
  echo 'SKIP grass on a hill and the sky, drawn: xvfb or mesa-vulkan-drivers is not installed'
fi
if [ -n "$light" ]; then
  wait "$light" || { light=; cat "$work/light.log"; exit 1; }
  light=
  cat "$work/light.log"
  "${GODOT:-godot}" --headless --path . --quit-after 300 --script tests/anka_roomlight.gd -- "$work/light" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA ROOM LIGHT OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
else
  echo 'SKIP room light: numpy, Pillow or embreex is not installed'
fi
if python3 -c 'import numpy, PIL' 2>/dev/null; then
  python3 tests/interior.py "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep -E '^(PASS|SKIP) ' "$log"
  "${GODOT:-godot}" --headless --path . --quit-after 600 --script tests/anka_interior.gd -- "$work" >"$log" 2>&1 || { cat "$log"; exit 1; }
  grep '^ANKA INTERIOR OK' "$log"
  if grep -q 'ERROR:' "$log"; then exit 1; fi
else
  echo 'SKIP interiors: numpy or Pillow is not installed'
fi
fi
