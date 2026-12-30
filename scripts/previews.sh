#!/bin/bash
# Refresh the manual and self-contained download page using the app's own UI.
set -euo pipefail
cd "$(dirname "$0")/.."
web=".build/site-images"
mkdir -p "$web"
screens=(live{,-dark}{,-split}{,-en} opened{,-dark}{,-split}{,-en} library{,-dark}{,-split}{,-en})
manual=(idle{,-dark}{,-en} live live-en opened library library-en setup checked search folded)
birds=(bird-{0,1,2}{,-dark})
SPARROW_SNAPSHOT_SCALE=2 ./scripts/render.sh "${screens[@]}" "${manual[@]}" "${birds[@]}" site-icon

# Use smaller images for the manual. Retain both wide and narrow window
# layouts on the page so a phone does not have to shrink a desktop screenshot.
for name in "${manual[@]}"; do
    dest=$name
    if [ "$name" = opened ]; then dest=transcript; fi
    sips -Z 1024 -s dpiWidth 72 -s dpiHeight 72 ".build/$name.png" --out "docs/$dest.png" >/dev/null
done
# An optional local sharp install can encode the screenshots much more
# compactly. With just the macOS command line tools use JPEG and PNG.
webp=0
if command -v node >/dev/null && node -e 'require("sharp")' >/dev/null 2>&1; then
    webp=1
fi
asset() {
    local file="$1" name="$2" width="$3" type="$4"
    if [ "$webp" = 1 ]; then
        node -e '
          const [source, dest, width] = process.argv.slice(1)
          require("sharp")(source).resize({ width: Number(width) })
            .webp({ quality: 84, effort: 5 }).toFile(dest)
            .catch(error => { console.error(error); process.exitCode = 1 })
        ' "$file" "$web/$name.webp" "$width"
    elif [ "$type" = jpg ]; then
        sips -Z "$width" -s format jpeg -s formatOptions 74 "$file" --out "$web/$name.jpg" >/dev/null
    else
        sips -Z "$width" "$file" --out "$web/$name.png" >/dev/null
    fi
}
for name in "${screens[@]}"; do
    case "$name" in
        *-split*) width=900 ;;
        *) width=1600 ;;
    esac
    asset ".build/$name.png" "$name" "$width" jpg
done
for name in "${birds[@]}"; do
    asset ".build/$name.png" "$name" 300 png
done
sips -Z 96 .build/site-icon.png --out "$web/icon.png" >/dev/null
sips -Z 48 .build/site-icon.png --out "$web/favicon.png" >/dev/null

# Each marker immediately precedes the URL it owns. Updating screenshots
# does not publish a build or change its release checksum.
python3 - "$webp" <<'PY'
from base64 import b64encode
from pathlib import Path
import re
import sys

page = Path("site/index.html")
folder = Path(".build/site-images")
markers = re.compile(r'(data-asset="([a-zA-Z0-9-]+)" (?:src|href|srcset)=")[^"]*"')


def inline(match):
    name = match[2]
    if name in {"icon", "favicon"}:
        ext = "png"
    elif sys.argv[1] == "1":
        ext = "webp"
    else:
        ext = "png" if name.startswith("bird-") else "jpg"
    mime = "jpeg" if ext == "jpg" else ext
    data = b64encode((folder / f"{name}.{ext}").read_bytes()).decode("ascii")
    return f'{match[1]}data:image/{mime};base64,{data}"'


html, count = markers.subn(inline, page.read_text())
if not count:
    raise SystemExit("No embedded image markers found")
page.write_text(html)
print(f"Updated {count} embedded images")
PY
