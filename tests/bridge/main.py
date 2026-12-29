"""Test-only model fixture. Exercise the real worker and protocol over a pipe."""
import os
import sys
from array import array
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from engine.alignment import Turn, Word, Window
from engine.main import main


class FixtureModels:
    def __init__(self, root, limit, language):
        assert limit == 3 and language == "ja"
        assert os.environ.get("HF_HUB_OFFLINE") == "1"
        assert os.environ.get("PYANNOTE_METRICS_ENABLED") == "0"

    def __enter__(self):
        print("native library noise", flush=True)
        return self

    def __exit__(self, *args):
        return None

    def run(self, file, start, end, final=False, progress=None):
        if progress:
            progress(end // 16)
        pcm = array("f", os.pread(file.fileno(), 4 * (end - start), start * 4))
        assert len(pcm) == end - start
        assert 0.12 <= max(pcm) < 0.28
        assert min(pcm) < -0.12
        first, second = ("a", "b") if end < 90000 else ("b", "a")
        words = [Word(100, 840, "회의를"), Word(850, 2300, "시작할게요.")]
        turns = [Turn(100, 2500, first)]
        if end >= 90000:
            turns.append(Turn(3350, 5500, second))
            words.append(Word(3480, 5470, "좋습니다."))
        return Window(words, turns, [], {})


with patch("engine.models.LocalModels", FixtureModels):
    raise SystemExit(main())
