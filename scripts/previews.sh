#!/bin/bash
# Refresh the pictures in the README using the app's own UI.
set -euo pipefail
cd "$(dirname "$0")/.."
screens=({idle,idle-dark,listening-active,live,opened,library,library-list,setup,checked,search,folded}{,-en})
SPARROW_SNAPSHOT_SCALE=2 ./scripts/render.sh "${screens[@]}"
for name in "${screens[@]}"; do
    dest=${name/#opened/transcript}
    dest=${dest/#listening-active/listening}
    sips -Z 1024 -s dpiWidth 72 -s dpiHeight 72 ".build/$name.png" --out "docs/$dest.png" >/dev/null
done
