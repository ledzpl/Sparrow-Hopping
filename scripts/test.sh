#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/module-cache
export HANJARI_RESOURCES="${HANJARI_RESOURCES:-$PWD/Sparrow Hopping.app/Contents/Resources}"
export HANJARI_SAMPLE="${HANJARI_SAMPLE:-$HOME/Library/Application Support/Hanjari/venv-1/lib/python3.13/site-packages/pyannote/audio/sample/sample.wav}"
export VECLIB_MAXIMUM_THREADS=4 OMP_NUM_THREADS=4
python="$HANJARI_RESOURCES/python/bin/python3.13"
"$python" -B -m unittest discover -s tests -v
./scripts/test-interface.sh
flags=(-swift-version 5 -target arm64-apple-macos14.0 -module-cache-path .build/module-cache)
swiftc "${flags[@]}" mac/AppName.swift mac/Language.swift mac/VoiceBook.swift mac/Meeting.swift mac/Recording.swift mac/Library.swift mac/Inputs.swift mac/Audio.swift tests/Sample.swift tests/NativeTests.swift -o .build/native-tests
.build/native-tests
swiftc "${flags[@]}" mac/AppName.swift mac/Language.swift mac/VoiceBook.swift mac/Meeting.swift mac/Engine.swift mac/Recording.swift mac/Library.swift mac/Inputs.swift mac/Audio.swift tests/Bridge.swift -o .build/bridge-tests
.build/bridge-tests "$python"
swiftc "${flags[@]}" mac/AppName.swift mac/Language.swift mac/VoiceBook.swift mac/Meeting.swift mac/Engine.swift mac/Recording.swift mac/Library.swift mac/Inputs.swift mac/Audio.swift mac/Player.swift mac/Session.swift tests/Sample.swift tests/SessionTests.swift -o .build/session-tests
.build/session-tests
swiftc "${flags[@]}" mac/AppName.swift mac/Language.swift mac/VoiceBook.swift mac/Meeting.swift mac/Engine.swift mac/Recording.swift mac/Library.swift mac/Inputs.swift mac/Audio.swift mac/Player.swift mac/Session.swift tests/BundledTests.swift -o .build/bundled-tests
./scripts/offline.sh .build/bundled-tests "$HANJARI_RESOURCES"
