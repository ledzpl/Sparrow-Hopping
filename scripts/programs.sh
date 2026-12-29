#!/bin/bash
# List every program and library in a folder by its contents, not its name.
set -euo pipefail
find "$1" -type f -print0 | xargs -0 file --mime-type --no-pad -F '|' |
    sed -nE 's/( \(for architecture [^)]*\))?\| *application\/x-mach-binary$//p' | sort -u
