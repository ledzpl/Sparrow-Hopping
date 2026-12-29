#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/module-cache
swiftc -swift-version 5 -module-cache-path .build/module-cache -target arm64-apple-macos14.0 \
    -whole-module-optimization -Onone $(find mac -name '*.swift' ! -name 'App.swift' -print) \
    tests/Sample.swift tests/InterfaceTests.swift -o .build/interface-tests
.build/interface-tests
