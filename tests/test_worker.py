import io
import os
import tempfile
import threading
import unittest
from array import array
from queue import Queue

from engine.alignment import Turn, Window, Word
from engine.worker import Capture, HOP, Job, MAX_ADVANCE, RATE, WINDOW, next_job, record, tail_job


class ControlledSource:
    def __init__(self):
        self.queue = Queue()

    def read(self, _):
        return self.queue.get(timeout=3)


class Models:
    def __init__(self, fail_end=False):
        self.calls = []
        self.fail_end = fail_end

    def run(self, file, start, end, final=False, progress=None):
        self.calls.append((start, end))
        size = (end - start) * 4
        assert len(os.pread(file.fileno(), size, start * 4)) == size
        if self.fail_end and len(self.calls) == 2:
            raise RuntimeError("failure")
        if end == 0:
            return Window([], [], [], {})
        return Window([Word(10, 420, "안녕하세요.")], [Turn(0, 3000, "test")], [], {})


class WorkerTests(unittest.TestCase):
    def test_schedule_and_coalescing(self):
        self.assertIsNone(next_job(0, HOP - 1, False))
        self.assertEqual(next_job(0, HOP, False), Job(0, HOP, False))
        late = next_job(WINDOW, 30 * RATE, False)
        self.assertEqual(late.end, WINDOW + MAX_ADVANCE)
        self.assertEqual(late.start, MAX_ADVANCE)
        self.assertEqual(next_job(WINDOW, 30 * RATE + 1, True), Job(0, 30 * RATE + 1, True))

    def test_capture_partial_frames_and_tempfile(self):
        src = ControlledSource()
        data = array("f", [.12] * (3 * RATE + 10)).tobytes()
        src.queue.put(data[:15])
        src.queue.put(data[15:])
        src.queue.put(b"")
        with tempfile.TemporaryFile(buffering=0) as audio:
            capture = Capture(src, audio)
            capture.collect()
            self.assertTrue(capture.ended)
            self.assertEqual(capture.available, 3 * RATE + 10)
            self.assertEqual(os.pread(audio.fileno(), len(data), 0), data)
            self.assertEqual(os.fstat(audio.fileno()).st_nlink, 0)

    def test_long_recording_flushes_last_sentence_before_final_pass(self):
        self.assertIsNone(tail_job(3 * RATE, 4 * RATE))
        self.assertIsNone(tail_job(20 * RATE, 20 * RATE))
        self.assertIsNone(tail_job(20 * RATE, 40 * RATE))
        self.assertEqual(tail_job(39 * RATE, 40 * RATE), Job(22 * RATE, 40 * RATE, False))
        src, models, events = ControlledSource(), Models(), []
        def emit(event, **data):
            events.append(event)
            if event == "ready":
                src.queue.put(b"\0" * (4 * MAX_ADVANCE))
            elif event == "transcript" and data["through"] == 9000:
                src.queue.put(b"\0" * (4 * MAX_ADVANCE))
            elif event == "transcript" and data["through"] == 18000:
                src.queue.put(b"\0" * (4 * RATE))
                src.queue.put(b"")
        record(models, src, emit)
        self.assertEqual(events[-3:], ["finishing", "transcript", "final"])
        self.assertEqual(models.calls[-2:], [(RATE, 19 * RATE), (0, 19 * RATE)])

    def test_capture_partial_frame_rejected(self):
        with self.assertRaisesRegex(ValueError, "Float32"):
            record(Models(), io.BytesIO(b"\x00\x01\x02"), lambda *a, **kw: None)

    def test_no_audio(self):
        events = []
        record(Models(), io.BytesIO(), lambda name, **data: events.append((name, data)))
        self.assertEqual([e for e, _ in events], ["ready", "finishing", "final"])
        self.assertEqual(events[-1][1]["rows"], [])

    def test_eof_reprocesses_all_including_very_short_tail(self):
        src = ControlledSource()
        models = Models()
        events = []

        def emit(event, **data):
            events.append(event)
            if event == "ready":
                src.queue.put(b"\0" * 4 * HOP)
            elif event == "transcript":
                self.assertEqual(data["rows"][0]["text"], "안녕하세요.")
                src.queue.put(b"\0" * 4 * 113)
                src.queue.put(b"")

        record(models, src, emit)
        self.assertEqual(events, ["ready", "transcript", "finishing", "final"])
        self.assertEqual(models.calls, [(0, HOP), (0, HOP + 113)])

    def test_audio_continues_during_inference(self):
        src = ControlledSource()
        ready = threading.Event()

        class DelayedModels(Models):
            def run(self, file, start, end, **options):
                if not self.calls:
                    src.queue.put(b"\0" * (4 * RATE * 40))
                    src.queue.put(b"")
                    assert ready.wait(3)
                return super().run(file, start, end, **options)

        class SignallingSource:
            def read(self, count):
                item = src.read(count)
                if not item:
                    ready.set()
                return item

        models = DelayedModels()
        src.queue.put(b"\0" * (4 * HOP))
        record(models, SignallingSource(), lambda *a, **kw: None)
        self.assertEqual(models.calls[-1], (0, 43 * RATE))

    def test_failed_final_preserves_previous_result(self):
        src = ControlledSource()
        events = []

        def emit(event, **data):
            events.append(event)
            if event == "ready":
                src.queue.put(b"\0" * 4 * HOP)
            elif event == "transcript":
                src.queue.put(b"")

        record(Models(fail_end=True), src, emit)
        self.assertEqual(events, ["ready", "transcript", "finishing", "error"])

    def test_repeated_live_failures_never_stop_the_recording(self):
        src, events = ControlledSource(), []

        class LiveFails(Models):
            def run(self, file, start, end, final=False, progress=None):
                if not final:
                    raise RuntimeError("bad passage")
                progress(end // 16)
                return super().run(file, start, end)

        def emit(event, **data):
            events.append(event)
            if event in ("ready", "warning"):
                src.queue.put(b"\0" * 4 * HOP if len(events) <= 6 else b"")

        models = LiveFails()
        record(models, src, emit)
        self.assertEqual(events, ["ready"] + ["warning"] * 6 + ["finishing"] + ["warning"] * (len(events) - 10)
                         + ["progress", "final"])
        self.assertEqual(models.calls, [(0, 6 * HOP)])
