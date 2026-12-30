#!/bin/bash
# Independent parts run at the same time.  --fast  leaves out everything that needs the models.
set -euo pipefail
cd "$(dirname "$0")/.."
fast="${1:-}"
logs="$(mktemp -d)"
trap 'rm -rf -- "$logs"' EXIT
mkdir -p .build/module-cache
export HANJARI_RESOURCES="${HANJARI_RESOURCES:-$PWD/Sparrow Hopping.app/Contents/Resources}"
export HANJARI_SAMPLE="${HANJARI_SAMPLE:-$HOME/Library/Application Support/Hanjari/venv-1/lib/python3.13/site-packages/pyannote/audio/sample/sample.wav}"
export VECLIB_MAXIMUM_THREADS=4 OMP_NUM_THREADS=4
python="$HANJARI_RESOURCES/python/bin/python3.13"
flags=(-swift-version 5 -target arm64-apple-macos14.0 -module-cache-path .build/module-cache)
core=(mac/{AppName,Language,VoiceBook,Meeting,Diagnostics,Feeder,Engine,Recording,Library,Migration,KeyBackup,Inputs,Audio,Player,Session}.swift)

swift_test() {  # name, sources and arguments of the finished program
    swiftc "${flags[@]}" "${core[@]}" tests/Sample.swift "tests/$2.swift" -o ".build/$1"
    ".build/$1" "${@:3}"
}
python_light() { "$python" -B -m unittest tests.test_alignment tests.test_worker tests.test_fetch_models; }
python_models() { "$python" -B -m unittest tests.test_models; }
interface() { ./scripts/test-interface.sh; }
native() { swift_test native-tests NativeTests; }
bridge() { swift_test bridge-tests Bridge "$python"; }
session() { swift_test session-tests SessionTests; }
bundled() {
    swiftc "${flags[@]}" "${core[@]}" tests/BundledTests.swift -o .build/bundled-tests
    ./scripts/offline.sh .build/bundled-tests "$HANJARI_RESOURCES"
}

failed=0
together() {
    local names=("$@") pids=() i
    for i in "${!names[@]}"; do
        ( set -e; "${names[$i]}" ) >"$logs/${names[$i]}" 2>&1 &
        pids+=($!)
    done
    for i in "${!names[@]}"; do
        if wait "${pids[$i]}"; then echo "통과  ${names[$i]}"; else
            failed=1
            echo "실패  ${names[$i]}"
            grep -v "compile_pipeline" "$logs/${names[$i]}" | tail -40
        fi
    done
}
together python_light interface native bridge session
# These load the models, so not next to the timing in the tests above.
[ "$fast" = "--fast" ] || together python_models bundled
exit "$failed"
