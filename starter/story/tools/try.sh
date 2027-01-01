#!/bin/sh
cd "$(dirname "$0")/.." || exit 1
for one in python3.13 python3.12 python3.14 python3; do
  if command -v "$one" >/dev/null; then exec "$one" atum/tools/play/try.py "$@"; fi
done
echo "Python is missing"
exit 1
