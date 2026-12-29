"""Offline GGUF speech recognition and Community-1 inference, one session per meeting."""
from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from dataclasses import replace
from pathlib import Path

from .alignment import Window, Word, unheard
from .assets import ASR_FILE, SPEAKER_DIR, ModelError, say, trace, validate

RATE = 16000
# What the bundled Cohere model was trained on. None lets it decide by itself.
LANGUAGES = ("ko", "en", "ja", "zh", "fr", "de", "it", "es", "pt", "el", "nl", "pl", "vi", "ar")


def unspaced(text: str) -> str | None:
    """The language of text written without spaces, which is Chinese or Japanese."""
    letters = [c for c in text if c.isalpha()]
    kana = sum("\u3040" <= c <= "\u30ff" for c in letters)
    han = sum("\u3400" <= c <= "\u9fff" for c in letters)
    if 2 * (kana + han) <= len(letters):
        return None
    return "ja" if kana else "zh"


def read_asr(output, offset: int, length: int) -> list[Word]:
    def word(item, untimed=False):
        start = min(length - 1, max(0, int(item.t0_ms)))
        end = max(start + 1, min(length, int(item.t1_ms)))
        return Word(offset + start, offset + end, " ".join(item.text.split()), untimed=untimed)
    result = [word(w) for w in output.words if w.text.strip()]
    # The timestamp head can fail on one piece of a long recording. Preserve
    # that piece's text without assigning the entire piece to one speaker.
    for segment in output.segments:
        if not segment.n_words and segment.text.strip():
            mid = lambda w: segment.t0_ms <= w.middle - offset < segment.t1_ms
            if not any(mid(w) for w in result):
                result.append(word(segment, untimed=True))
    if not result and output.text.strip():
        result.append(Word(offset, offset + length, " ".join(output.text.split()), untimed=True))
    return sorted(result, key=lambda w: w.start)


def quiet_cuts(pcm, target: int = 28 * RATE, reach: int = 5 * RATE) -> list[int]:
    """Split a long recording at its quietest moments, about every 28 seconds."""
    import numpy as np
    step = RATE // 100
    cuts = [0]
    while len(pcm) - cuts[-1] > target + reach:
        a = cuts[-1] + target - reach
        block = np.asarray(pcm[a:a + 2 * reach]).reshape(-1, step)
        power = np.convolve(np.einsum("ij,ij->i", block, block), np.ones(20), "same")
        # The rolling sum is too low at both ends, where part of it is missing.
        cuts.append(a + (10 + int(np.argmin(power[10:-10]))) * step)
    return cuts + [len(pcm)]


class LocalModels:
    def __init__(self, directory: Path, limit: int = 0, language: str | None = None):
        self.directory = directory
        self.limit = limit
        self.language = language
        self.resources = ExitStack()
        self.fallback = None

    def __enter__(self):
        validate(self.directory)
        try:
            import numpy as np
            import transcribe_cpp
            from .community import Community
        except (ImportError, OSError) as exc:
            raise ModelError(say("앱의 음성 처리 라이브러리를 불러올 수 없습니다. Apple Silicon용 ZIP을 다시 풀어 주세요.",
                                 "Couldn't load the app's speech libraries. Unzip the Apple silicon version again.")) from exc
        self.np = np
        self.truncated = transcribe_cpp.OutputTruncated
        try:
            self.diarize = Community(self.directory / SPEAKER_DIR, self.limit)
        except Exception as exc:
            raise ModelError(say("pyannote의 화자 구분 엔진을 시작할 수 없습니다. 내장 모델 점검을 실행해 주세요.",
                                 "Couldn't start the pyannote speaker engine. Run the built-in model check.")) from exc
        try:
            self._open(transcribe_cpp.Model)
            self.pool = self.resources.enter_context(ThreadPoolExecutor(max_workers=1))
        except Exception as exc:
            self.resources.close()
            raise ModelError(say("Cohere 음성 인식 엔진을 시작할 수 없습니다. 메모리 여유를 확보한 뒤 내장 모델을 점검해 주세요.",
                                 "Couldn't start the Cohere speech engine. Free up memory, then check the built-in models.")) from exc
        return self

    def _open(self, load, backends=("metal", "cpu")):
        """The GPU gives the same words several times faster. The CPU always works."""
        for backend in backends:
            model = None
            try:
                model = load(str(self.directory / ASR_FILE), backend=backend)
                self.session = model.session(n_threads=6)
            except Exception:
                if model:
                    model.close()
                if backend == backends[-1]:
                    raise
                continue
            self.resources.callback(model.close)
            self.resources.callback(self.session.close)
            self.fallback = (lambda: self._to_cpu(load, model)) if backend != "cpu" else None
            return

    def _to_cpu(self, load, model):
        # Two copies of the model at once may not fit in memory.
        self.session.close()
        model.close()
        self._open(load, ("cpu",))

    def __exit__(self, *args):
        self.resources.close()

    def verify(self):
        """Exercise the three neural nets without a mic, user recording or cache entry."""
        from .networks import CHUNK, FRAMES
        pcm = self.np.zeros(CHUNK, dtype=self.np.float32)
        try:
            masks = self.diarize.segment(pcm)
            if masks.shape != (FRAMES, 3):
                raise ValueError("segmentation dimensions")
            # Even on silence, force one mask to run the embedding network.
            masks[:, 0] = 1
            vectors = self.diarize.embed(pcm, masks)
            if not self.np.isfinite(vectors).all() or not self.np.any(vectors[0]):
                raise ValueError("speaker vector")
        except Exception as exc:
            raise ModelError(say("pyannote의 발화 구간 또는 화자 특징 계산에 실패했습니다. 앱을 다시 풀어 주세요.",
                                 "pyannote could not process the speech. Unzip the app again.")) from exc
        try:
            self._transcribe(pcm[:3 * RATE], 0)
        except Exception as exc:
            raise ModelError(say("Cohere의 단어 시각 계산에 실패했습니다. 다른 앱을 닫고 다시 시도해 주세요.",
                                 "Cohere could not time the words. Close other apps and try again.")) from exc

    def _hear(self, pcm, language):
        return self.session.run(pcm, language=language, timestamps="word", transcript_style="verbatim")

    def _transcribe(self, pcm, offset):
        try:
            output = self._hear(pcm, self.language)
            # Without a language the model times a whole Chinese or Japanese
            # sentence as one word, too coarse to tell speakers apart.
            if not self.language and (found := unspaced(output.text)):
                output = self._hear(pcm, found)
        except self.truncated as exc:
            # Retry a shorter piece instead of accepting a truncated meeting.
            # Below that, keep what was heard. One odd sound must not cost
            # the rest of the recording.
            if len(pcm) < 4 * RATE:
                partial = getattr(exc, "partial_result", None)
                return read_asr(partial, offset, len(pcm) // 16) if partial else []
            mid = (len(pcm) // 32) * 16
            return self._transcribe(pcm[:mid], offset) + self._transcribe(pcm[mid:], offset + mid // 16)
        except Exception as exc:
            trace(exc)
            # A GPU can fail in the middle of a meeting. Go on with the CPU.
            if not self.fallback:
                raise
            self.fallback()
            return self._transcribe(pcm, offset)
        return read_asr(output, offset, len(pcm) // 16)

    def _transcribe_all(self, pcm, offset, progress):
        words = []
        cuts = quiet_cuts(pcm)
        for a, b in zip(cuts, cuts[1:]):
            piece = pcm[a:b]
            if b - a >= RATE // 10 and max(-float(piece.min()), float(piece.max())) >= 0.0001:
                words += self._transcribe(piece, offset + a // 16)
            if progress:
                progress(offset + b // 16)
        return words

    def _fill(self, pcm, offset, words, turns):
        """Listen again to speech that was left out, usually in another language."""
        tried = set()
        for _ in range(3):
            holes = [h for h in unheard(words, turns) if h not in tried]
            if not holes:
                break
            tried.update(holes)
            for a, b in holes:
                first, last = max(0, a - offset - 100), b - offset + 100
                found = self._transcribe(pcm[first * 16:last * 16], offset + first)
                words = words + [w for w in found if a <= w.middle < b]
            words.sort(key=lambda w: w.start)
        return words

    def run(self, stream, start: int, end: int, final: bool = False, progress=None):
        count = end - start
        if count < RATE // 10:
            return Window([], [], [], {})
        # Map just this window. The recorder only appends after the mapped range.
        pcm = self.np.memmap(stream, dtype="<f4", mode="c", offset=start * 4, shape=(count,))
        low, high = float(pcm.min()), float(pcm.max())
        if not self.np.isfinite((low, high)).all():
            raise ValueError("Non-finite audio samples")
        if max(abs(low), abs(high)) < 0.0001:
            return Window([], [], [], {})
        offset = start // 16
        future = self.pool.submit(self.diarize, pcm, start, not final)
        try:
            words = (self._transcribe_all(pcm, offset, progress) if final
                     else self._transcribe(pcm, offset))
        finally:
            turns, overlaps, vectors = future.result()
        # The turns reach back to the start of the meeting, this sound does not.
        words = self._fill(pcm, offset, words, [replace(t, start=max(offset, t.start)) for t in turns if t.end > offset])
        # A speaker miss is not a reason to drop recognized text. The aligner
        # retains it under "unknown" instead of guessing a participant.
        return Window(words, turns, overlaps, vectors, whole=not final)
