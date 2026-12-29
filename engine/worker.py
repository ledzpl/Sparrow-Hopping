"""Append microphone samples while re-decoding overlapping windows, then reconcile once."""

from __future__ import annotations

import os
import tempfile
import threading
from dataclasses import dataclass
from typing import BinaryIO, Callable

from .alignment import Transcript
from .assets import say, trace
from .models import RATE

HOP = 3 * RATE
WINDOW = 18 * RATE
MAX_ADVANCE = 9 * RATE


@dataclass(frozen=True)
class Job:
    start: int
    end: int
    final: bool


def next_job(previous: int, available: int, eof: bool) -> Job | None:
    if eof:
        return Job(0, available, True)
    if available - previous < HOP:
        return None
    # Coalesce stale requests on a slow machine, while keeping at least
    # nine seconds of common context and never skipping unanalysed speech.
    end = min(available, previous + MAX_ADVANCE)
    # A whole-second endpoint lets consecutive calls reuse the same 10 s
    # Community-1 windows. The final pass still includes every last sample.
    end -= end % RATE
    return Job(max(0, end - WINDOW), end, False)


def tail_job(previous: int, end: int) -> Job | None:
    """Finish the last live sentence before an expensive global pass."""
    if end > WINDOW and 0 < end - previous <= MAX_ADVANCE:
        return Job(end - WINDOW, end, False)
    return None


class Capture:
    def __init__(self, source: BinaryIO, file: BinaryIO):
        self.source = source
        self.file = file
        self.changed = threading.Condition()
        self.available = 0
        self.ended = False
        self.error: Exception | None = None

    def collect(self):
        offset = 0
        try:
            # Buffered stdin.read can wait for an entire block, even when we
            # already have precisely 3 s of audio waiting for the first update.
            read = getattr(self.source, "read1", self.source.read)
            while data := read(8192):
                view = memoryview(data)
                while view:
                    n = os.pwrite(self.file.fileno(), view, offset)
                    if not n:
                        raise OSError("Short PCM write")
                    offset += n
                    view = view[n:]
                with self.changed:
                    self.available = offset // 4
                    self.changed.notify()
            if offset % 4:
                raise ValueError("Incomplete Float32 sample")
        except Exception as exc:
            self.error = exc
        finally:
            with self.changed:
                self.ended = True
                self.changed.notify()

    def wait(self, previous: int) -> Job:
        with self.changed:
            self.changed.wait_for(lambda: self.ended or self.available >= previous + HOP)
            if self.error:
                raise self.error
            return next_job(previous, self.available, self.ended)


def record(models, source: BinaryIO, emit: Callable):
    previous = 0
    transcript = Transcript(limit=getattr(models, "limit", 0))
    # POSIX TemporaryFile is unlinked immediately. The speaking profiles and
    # the transcript stay in memory here. The client may keep the vector of a
    # speaker the user has named, and an explicit TXT export.
    with tempfile.TemporaryFile(mode="w+b", buffering=0) as file:
        capture = Capture(source, file)
        thread = threading.Thread(target=capture.collect, name="Microphone", daemon=True)
        thread.start()
        emit("ready")
        failures = 0
        while True:
            job = capture.wait(previous)
            if job.final:
                thread.join()
                emit("finishing")
                tail = tail_job(previous, job.end)
                if tail:
                    try:
                        last = models.run(file, tail.start, tail.end)
                        draft = transcript.update(last, tail.start // 16, tail.end // 16)
                    except Exception as exc:
                        trace(exc)
                        # The independent full pass can still recover the tail.
                        emit("warning", message=say("마지막 발언은 전체 분석 결과에서 확인해 주세요.",
                                                    "Check the last remarks in the final transcript."))
                    else:
                        emit("transcript", rows=draft, through=tail.end // 16,
                             voices=transcript.tracker.profiles())
            try:
                if job.final:
                    window = models.run(file, job.start, job.end, final=True,
                                        progress=lambda done: emit("progress", through=done))
                else:
                    window = models.run(file, job.start, job.end)
                if job.final and not window.words and transcript.words:
                    emit("error", message=say("전체 구간을 다시 분석하지 못해 실시간 기록을 유지했습니다.",
                                              "Couldn't analyze the full recording again, so the live transcript was kept."))
                    return
                items = transcript.update(window, job.start // 16, job.end // 16, job.final)
                failures = 0
            except Exception as exc:
                trace(exc)
                failures += 1
                if job.final:
                    emit("error", message=say("최종 분석에 실패했습니다. 표시된 실시간 기록을 저장할 수 있습니다.",
                                              "The final analysis failed. You can still save the live transcript shown."))
                    return
                # Never stop the recording over live text. The final pass still
                # hears everything, including what these windows missed.
                if failures < 3:
                    emit("warning", message=say("일부 구간의 분석을 재시도하고 있습니다.",
                                                "Retrying the analysis of one part."))
                else:
                    emit("warning", message=say("실시간 표시가 늦어지고 있습니다. 녹음은 계속되며 종료 후 전체를 다시 분석합니다.",
                                                "Live text is delayed. Recording continues, and everything is analyzed again at the end."))
            else:
                emit("final" if job.final else "transcript", rows=items, through=job.end // 16,
                     voices=transcript.tracker.profiles())
            if job.final:
                return
            previous = job.end
