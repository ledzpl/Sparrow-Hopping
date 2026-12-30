"""Build-time only: get the pinned model files and refuse anything with another hash."""
import argparse
import os
import shutil
import sys
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from engine.assets import ASR_FILE, INDEX, PINNED, SPEAKER_DIR, ModelError, check

HUB = "https://huggingface.co"
ASR = f"{HUB}/handy-computer/cohere-transcribe-2.0-gguf/resolve/c5ee570b152bafdede71a08da15a10526d889209/"
SPEAKER_PAGE = f"{HUB}/pyannote/speaker-diarization-community-1"
SPEAKERS = f"{SPEAKER_PAGE}/resolve/3533c8cf8e369892e6b79ff1bf80f7b0286a54ee/"
ACCESS_HELP = (
    f"모델 약관에 동의하세요. {SPEAKER_PAGE}\n"
    "해당 계정의 읽기 토큰을 HF_TOKEN 환경 변수로 설정하고 다시 실행하세요.\n"
    "이미 받은 모델이 있으면 --models-from 옵션으로 모델 폴더를 지정하세요."
)


class SameHost(urllib.request.HTTPRedirectHandler):
    """The file host behind a redirect must not receive the token."""
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new and not newurl.startswith(HUB + "/"):
            new.remove_header("Authorization")
        return new


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("target", type=Path)
    parser.add_argument("--models-from", type=Path)
    args = parser.parse_args()
    token = os.environ.get("HF_TOKEN", "").strip()
    opener = urllib.request.build_opener(SameHost)
    # Check gated files before starting the 1.8 GB public download.
    for name in sorted(PINNED, key=lambda name: name == ASR_FILE):
        if name == INDEX:
            continue  # build.sh makes this one.
        digest = PINNED[name]
        target = args.target / name
        try:
            check(target, digest)
            print("있음  ", name)
            continue
        except ModelError:
            pass
        if name != ASR_FILE and not args.models_from and not token:
            raise SystemExit(f"{name} 다운로드에 HF_TOKEN이 필요합니다.\n{ACCESS_HELP}")
        target.parent.mkdir(parents=True, exist_ok=True)
        part = target.with_name(target.name + ".part")
        if args.models_from:
            shutil.copy(args.models_from / name, part)
        else:
            url = ASR + name if name == ASR_FILE else SPEAKERS + name.removeprefix(SPEAKER_DIR + "/")
            request = urllib.request.Request(url)
            if name != ASR_FILE:
                request.add_header("Authorization", f"Bearer {token}")
            try:
                with opener.open(request, timeout=60) as source, part.open("wb") as file:
                    shutil.copyfileobj(source, file, 1 << 20)
            except urllib.error.HTTPError as error:
                if name != ASR_FILE and error.code in (401, 403):
                    raise SystemExit(f"pyannote 모델 접근이 거부되었습니다 (HTTP {error.code}).\n{ACCESS_HELP}") from None
                raise
        check(part, digest)
        part.replace(target)
        print("확인함", name)


if __name__ == "__main__":
    main()
