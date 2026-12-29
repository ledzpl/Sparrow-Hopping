"""Build-time only: get the pinned model files and refuse anything with another hash."""
import argparse
import os
import shutil
import sys
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from engine.assets import ASR_FILE, INDEX, PINNED, SPEAKER_DIR, ModelError, check

HUB = "https://huggingface.co"
ASR = f"{HUB}/handy-computer/cohere-transcribe-2.0-gguf/resolve/c5ee570b152bafdede71a08da15a10526d889209/"
SPEAKERS = f"{HUB}/pyannote/speaker-diarization-community-1/resolve/3533c8cf8e369892e6b79ff1bf80f7b0286a54ee/"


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
    opener = urllib.request.build_opener(SameHost)
    for name, digest in PINNED.items():
        if name == INDEX:
            continue  # build.sh makes this one.
        target = args.target / name
        try:
            check(target, digest)
            print("있음  ", name)
            continue
        except ModelError:
            pass
        target.parent.mkdir(parents=True, exist_ok=True)
        part = target.with_name(target.name + ".part")
        if args.models_from:
            shutil.copy(args.models_from / name, part)
        else:
            url = ASR + name if name == ASR_FILE else SPEAKERS + name.removeprefix(SPEAKER_DIR + "/")
            request = urllib.request.Request(url)
            if name != ASR_FILE and (token := os.environ.get("HF_TOKEN")):
                request.add_header("Authorization", f"Bearer {token}")
            with opener.open(request, timeout=60) as source, part.open("wb") as file:
                shutil.copyfileobj(source, file, 1 << 20)
        check(part, digest)
        part.replace(target)
        print("확인함", name)


if __name__ == "__main__":
    main()
