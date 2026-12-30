#!/bin/bash
# Prepare everything build.sh needs in .runtime/, from pinned versions and checked hashes.
# The pyannote files need a Hugging Face account that accepted their terms: set HF_TOKEN,
# or copy models that are already on this Mac with  --models-from FOLDER
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${HF_TOKEN:-}" ]; then
    echo "HF_TOKEN이 설정되지 않았습니다. pyannote 모델을 새로 내려받을 때만 HF_TOKEN이 필요합니다." >&2
fi
command -v uv >/dev/null || { echo "uv가 필요합니다.  https://docs.astral.sh/uv" >&2; exit 1; }
uv python install 3.13.18
uv venv --quiet --allow-existing --managed-python --python 3.13.18 .runtime/venv
uv pip install --quiet --python .runtime/venv/bin/python --require-hashes --only-binary :all: -r engine/requirements.lock
.runtime/venv/bin/python -I -B scripts/fetch_models.py .runtime/models "$@"
echo "준비 완료.  ./scripts/build.sh 를 실행하세요."
