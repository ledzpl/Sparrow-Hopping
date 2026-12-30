#!/bin/bash
# Refresh the pictures in the README using the app's own UI.
set -euo pipefail
cd "$(dirname "$0")/.."
screens=(idle{,-dark}{,-en} live live-en opened library library-en setup checked search folded)
SPARROW_SNAPSHOT_SCALE=2 ./scripts/render.sh "${screens[@]}"
for name in "${screens[@]}"; do
    dest=$name
    if [ "$name" = opened ]; then dest=transcript; fi
    sips -Z 1024 -s dpiWidth 72 -s dpiHeight 72 ".build/$name.png" --out "docs/$dest.png" >/dev/null
done
