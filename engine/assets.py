"""Pinned HF artifacts and the offline tensor index used by this build."""
import hashlib
import os
import sys
import traceback
from pathlib import Path

ASR_FILE = "cohere-transcribe-2.0-Q6_K.gguf"
ASR_SIZE = 1838045568
SPEAKER_DIR = "community-1"
INDEX = "community-1/tensors.json"
PINNED = {
    ASR_FILE: "917dce43b6fa76512bb33d1beb80b67e626e578b0fb7791639bf3de2ffb08f09",
    "community-1/segmentation/pytorch_model.bin": "7ad24338d844fb95985486eb1a464e32d229f6d7a03c9abe60f978bacf3f816e",
    "community-1/embedding/pytorch_model.bin": "6f10ff60898a1d185fa22e1d11e0bfa8a92efec811f11bca48cb8cafebefd929",
    "community-1/plda/plda.npz": "9b77bcd840692710dd3496f62ecfeed8d8e5f002fd991b785079b244eab7d255",
    "community-1/plda/xvec_transform.npz": "325f1ce8e48f7e55e9c8aa47e05d2766b7c48c4b25b8de8dd751e7a4cc5fbe8f",
    "community-1/config.yaml": "5ce2bfa9a938dc132cec1172592d65173cbb8f444ea1e4133f10f9391de155be",
    "community-1/embedding/README.md": "fa9e5105ae95edb231d841476cdb91eef4be0621c372ed4f7d3421294b5f8ad7",
    "community-1/plda/README.md": "e1316dbbeb3261431478d48ceebbd4bba395c3587e7b80c254dbab00f1209d0a",
    INDEX: "acf039a229c98c7bb6b51a8d8466fe5257d7d90ba316ecfb25466a2781324d34",
}


def say(korean: str, english: str) -> str:
    """The app passes the language it is showing."""
    return english if os.environ.get("SPARROW_LANGUAGE") == "en" else korean


def trace(exc: BaseException):
    """For the local log: where it failed, never the message, which could hold content."""
    frames = traceback.extract_tb(exc.__traceback__)[-6:]
    where = " < ".join(f"{Path(f.filename).name}:{f.lineno}" for f in reversed(frames))
    print(f"sparrow: {type(exc).__name__} at {where}", file=sys.stderr, flush=True)


class ModelError(Exception):
    """An actionable, safe-to-display message with no system paths or meeting data."""


def check(path: Path, expected: str):
    try:
        with path.open("rb") as f:
            if hashlib.file_digest(f, "sha256").hexdigest() == expected:
                return
    except OSError:
        pass
    raise ModelError(say(f"내장 파일 {path.name}을 확인할 수 없습니다. Sparrow Hopping ZIP을 다시 풀어 주세요.",
                         f"Couldn't verify the built-in file {path.name}. Unzip Sparrow Hopping again."))


def validate(root: Path, full: bool = False):
    # Always validate the tensor index *before* using its shapes and strides.
    # Only the optional full check needs to read every byte of the 1.84 GB GGUF.
    for name, digest in PINNED.items():
        if name != ASR_FILE or full:
            check(root / name, digest)
        elif not (root / name).is_file() or (root / name).stat().st_size != ASR_SIZE:
            raise ModelError(say("Cohere 음성 인식 파일이 없거나 불완전합니다. Sparrow Hopping ZIP을 다시 풀어 주세요.",
                                 "The Cohere speech recognition file is missing or incomplete. Unzip Sparrow Hopping again."))
