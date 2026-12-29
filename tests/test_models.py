"""Exercise the bundled CPU backend without the developer venv or a microphone."""
import hashlib
import itertools
import json
import os
import plistlib
import subprocess
import sys
import tempfile
import unittest
import wave
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import MagicMock

import numpy as np

from engine.alignment import Transcript, Turn, rows
from engine.assets import ASR_FILE, INDEX, PINNED, ModelError, check, validate
from engine.community import reconstruct
from engine.models import LANGUAGES, LocalModels, RATE
from engine.networks import FRAMES, CHUNK

ROOT = Path(os.environ.get("HANJARI_RESOURCES", "Sparrow Hopping.app/Contents/Resources")).resolve()
MODELS = ROOT / "models"
SAMPLE = Path(os.environ.get("HANJARI_SAMPLE", ""))


class AssetTests(unittest.TestCase):
    def test_app_identity_and_files(self):
        contents = ROOT.parent
        info = plistlib.loads((contents / "Info.plist").read_bytes())
        for key in ("CFBundleName", "CFBundleDisplayName"):
            self.assertEqual(info[key], "Sparrow Hopping")
        self.assertEqual(info["CFBundleIdentifier"], "watson.sparrow.hopping")
        self.assertTrue(info["LSMultipleInstancesProhibited"])
        signed = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", str(contents.parent)], capture_output=True, check=True)
        granted = plistlib.loads(signed.stdout)
        self.assertTrue(granted["com.apple.security.app-sandbox"])
        self.assertTrue(granted["com.apple.security.device.audio-input"])
        self.assertFalse([name for name in granted if "network" in name])
        self.assertTrue(os.access(contents / "MacOS" / info["CFBundleExecutable"], os.X_OK))
        self.assertTrue((ROOT / info["CFBundleIconFile"]).is_file())

    def test_only_allowlisted_model_assets_are_included(self):
        files = {str(p.relative_to(MODELS)) for p in MODELS.rglob("*") if p.is_file()}
        self.assertEqual(files, set(PINNED))
        self.assertFalse(any(f.is_symlink() for f in ROOT.rglob("*")))
        index = json.loads((MODELS / INDEX).read_text())
        self.assertEqual([len(index[k]) for k in ("segmentation", "embedding")], [54, 182])
        validate(MODELS, full=True)

    def test_damaged_checkpoint_is_rejected_without_private_directory(self):
        with tempfile.TemporaryDirectory() as d:
            artifact = Path(d) / "tensor"
            artifact.write_bytes(b"damaged")
            with self.assertRaises(ModelError) as error:
                check(artifact, hashlib.sha256(b"original").hexdigest())
            self.assertIn("tensor", str(error.exception))
            self.assertNotIn(d, str(error.exception))

    def test_unavailable_model_is_named_in_control_stream(self):
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / ASR_FILE).write_bytes(b"GGUF")
            proc = subprocess.run([str(ROOT / "python/bin/python3.13"), "-IB", str(ROOT / "engine/main.py"),
                                   "check", d], cwd=d, env={"HOME": d, "PATH": "/usr/bin:/bin"},
                                  capture_output=True, text=True, timeout=30)
            self.assertEqual(proc.returncode, 1)
            events = [json.loads(line) for line in proc.stdout.splitlines()]
            self.assertEqual(events[-1]["event"], "error")
            self.assertIn(ASR_FILE, events[-1]["message"])
            self.assertNotIn(d, proc.stdout)
            self.assertNotIn("RuntimeError", proc.stdout)

    def test_runtime_is_relocatable_and_has_no_download_client(self):
        code = """
import importlib.util, importlib.metadata, sys, sysconfig
from pathlib import Path
base = Path(sys.executable).resolve().parents[1]
assert Path(sys.prefix).resolve() == base
assert Path(sysconfig.get_config_var("BINDIR")).resolve() == base / "bin"
assert all(Path(p).resolve().is_relative_to(base) for p in sys.path)
for module in ['torch', 'pyannote', 'huggingface_hub', 'pip']:
    assert importlib.util.find_spec(module) is None, module
for module in ['numpy', 'scipy', 'transcribe_cpp', 'transcribe_cpp_native']:
    assert Path(importlib.util.find_spec(module).origin).resolve().is_relative_to(base)
assert len(importlib.metadata.entry_points(group="transcribe_cpp.native")) == 1
"""
        with tempfile.TemporaryDirectory() as d:
            subprocess.run([str(ROOT / "python/bin/python3.13"), "-IB", "-c", code],
                           env={"HOME": d, "PATH": "/usr/bin:/bin", "PYTHONPATH": "/no-such-dir"},
                           cwd=d, check=True, timeout=20)


class InferenceTests(unittest.TestCase):
    def test_korean_forward_and_empty_audio(self):
        with LocalModels(MODELS, language="ko") as model, tempfile.TemporaryFile() as stream:
            import transcribe_cpp
            with transcribe_cpp.Model(str(MODELS / ASR_FILE), backend="cpu") as asr:
                self.assertEqual(set(asr.capabilities.languages), set(LANGUAGES))
                self.assertTrue(asr.capabilities.supports_language_detect)
            model.verify()
            self.assertEqual(len(model.diarize.cache), 0)
            stream.write(bytes(RATE * 3 * 4))
            stream.flush()
            self.assertFalse(model.run(stream, 0, RATE * 3).words)
            self.assertEqual(model.diarize(np.zeros(CHUNK, dtype="f")), ([], [], {}))
            stream.seek(0)
            stream.write(np.array([np.nan], dtype="f").tobytes())
            stream.flush()
            with self.assertRaisesRegex(ValueError, "Non-finite"):
                model.run(stream, 0, RATE * 3)

    def test_shorter_retry_keeps_offsets_and_language(self):
        class Truncated(Exception):
            pass
        model = LocalModels(MODELS, language="ko")
        model.truncated = Truncated
        model.session = MagicMock()
        item = SimpleNamespace(text="네.", t0_ms=10, t1_ms=140)
        output = SimpleNamespace(words=[item], segments=[], text="네.")
        model.session.run.side_effect = [Truncated, output, output]
        result = model._transcribe(np.zeros(RATE * 8, dtype="f"), 1200)
        self.assertEqual([word.start for word in result], [1210, 5210])
        self.assertEqual(model.session.run.call_args.kwargs,
                         dict(language="ko", timestamps="word", transcript_style="verbatim"))

    def test_other_languages_chosen_and_detected(self):
        """With voices that come with macOS, where they are installed."""
        cases = [("Anna", "de", "Heute legen wir den Zeitplan für die nächste Woche fest.", "Zeitplan"),
                 ("Kyoko", "ja", "今日の会議では来週の予定を決めます。", "会議"),
                 ("Tingting", "zh", "今天的会议我们来决定下周的日程。", "会议"),
                 ("Samantha", "en", "Today we will decide the schedule for next week.", "schedule")]
        with tempfile.TemporaryDirectory() as folder:
            clips = []
            for voice, language, text, word in cases:
                path = Path(folder) / f"{language}.wav"
                subprocess.run(["say", "-v", voice, "-o", str(path), "--data-format=LEI16@16000", text],
                               capture_output=True, timeout=30)
                if path.is_file() and path.stat().st_size > 20000:
                    with wave.open(str(path)) as reader:
                        clips.append((language, word, np.frombuffer(reader.readframes(reader.getnframes()), "<i2").astype("f") / 32768))
            if not clips:
                self.skipTest("No system voices")
            for chosen in (True, False):
                with LocalModels(MODELS) as model:
                    for language, word, pcm in clips:
                        with self.subTest(language=language, chosen=chosen):
                            model.language = language if chosen else None
                            words = model._transcribe(pcm, 0)
                            self.assertIn(word, rows(words)[0]["text"])
                            # Fine enough to change speakers inside the sentence.
                            self.assertGreaterEqual(len(words), 6)

    def test_two_languages_in_one_recording(self):
        """Whichever language is chosen, the sentence in the other one is kept."""
        with tempfile.TemporaryDirectory() as folder:
            clips = []
            for i, (voice, text) in enumerate([("Yuna", "오늘 회의에서는 다음 주 일정을 정하겠습니다."),
                                               ("Samantha", "Can we move the launch to next Thursday?")]):
                path = Path(folder) / f"{i}.wav"
                subprocess.run(["say", "-v", voice, "-o", str(path), "--data-format=LEI16@16000", text],
                               capture_output=True, timeout=30)
                if not path.is_file() or path.stat().st_size < 20000:
                    self.skipTest("No system voices")
                with wave.open(str(path)) as reader:
                    clips += [np.frombuffer(reader.readframes(reader.getnframes()), "<i2").astype("f") / 32768,
                              np.zeros(RATE // 2, dtype="f")]
        for order in (clips, clips[2:] + clips[:2]):
            pcm = np.concatenate(order)
            with LocalModels(MODELS) as model, tempfile.TemporaryFile() as stream:
                stream.write(pcm.tobytes())
                stream.flush()
                for language in ("ko", "en", None):
                    with self.subTest(language=language, korean_first=order is clips):
                        model.language = language
                        text = " ".join(w.text for w in model.run(stream, 0, len(pcm)).words)
                        self.assertIn("회의", text)
                        self.assertIn("launch", text)

    def test_long_recording_is_cut_where_it_is_quiet(self):
        import numpy as np
        from engine.models import RATE, quiet_cuts
        pcm = np.full(70 * RATE, .2, dtype="f")
        pcm[30 * RATE:30 * RATE + 8000] = 0
        cuts = quiet_cuts(pcm)
        self.assertEqual((cuts[0], cuts[-1]), (0, len(pcm)))
        self.assertTrue(30 * RATE < cuts[1] < 30 * RATE + 8000)
        self.assertTrue(all(0 < b - a <= 33 * RATE for a, b in zip(cuts, cuts[1:])))
        self.assertEqual(quiet_cuts(pcm[:20 * RATE]), [0, 20 * RATE])

    def test_truncated_sound_keeps_partial_text(self):
        class Truncated(Exception):
            partial_result = SimpleNamespace(words=[], segments=[], text="라라라")
        model = LocalModels(MODELS)
        model.truncated = Truncated
        model.session = MagicMock()
        model.session.run.side_effect = Truncated
        self.assertEqual([w.text for w in model._transcribe(np.zeros(RATE * 3, dtype="f"), 0)], ["라라라"])

    def test_gpu_failure_continues_on_the_cpu(self):
        item = SimpleNamespace(text="네.", t0_ms=10, t1_ms=140)
        output = SimpleNamespace(words=[item], segments=[], text="네.")
        opened = []

        def load(path, backend):
            opened.append(backend)
            loaded = MagicMock()
            loaded.session.return_value.run.side_effect = [RuntimeError("GPU")] if backend == "metal" else [output]
            return loaded
        model = LocalModels(MODELS)
        model.truncated = MemoryError
        model._open(load)
        self.assertEqual([w.text for w in model._transcribe(np.zeros(RATE, dtype="f"), 0)], ["네."])
        self.assertEqual(opened, ["metal", "cpu"])

    def test_gpu_model_is_released_before_the_cpu_model_loads(self):
        open_models, most = [], []

        class Fake:
            def __init__(self, backend):
                self.backend = backend
                open_models.append(self)
                most.append(len(open_models))
            def session(self, **_):
                if self.backend == "metal" and refuse:
                    raise RuntimeError("no session")
                return self.Session()
            def close(self):
                if self in open_models:
                    open_models.remove(self)
            class Session:
                def close(self):
                    pass

        for refuse in (True, False):
            open_models.clear()
            most.clear()
            model = LocalModels(MODELS)
            model._open(lambda path, backend: Fake(backend))
            if not refuse:
                model.fallback()
            self.assertEqual([m.backend for m in open_models], ["cpu"])
            self.assertEqual(max(most), 1)
            self.assertIsNone(model.fallback)
            model.resources.close()
            self.assertEqual(open_models, [])

    def test_reconstruction_exclusive_and_simultaneous_with_absolute_offset(self):
        masks = np.zeros((1, FRAMES, 3), dtype=np.uint8)
        masks[0, :100, 0] = 1
        masks[0, 80:180, 1] = 1
        centers = np.eye(2)
        turns, overlaps, vectors = reconstruct([0], masks, [[0, 1, -1]], centers, 15 * RATE, 3 * RATE)
        self.assertEqual([t.label for t in turns], ["0", "1"])
        self.assertEqual(turns[0].start, 15000)
        self.assertEqual(turns[1].end, 18000)
        self.assertEqual(turns[0].end, turns[1].start)
        self.assertEqual(overlaps[0][1], turns[1].start)
        self.assertLess(overlaps[0][0], overlaps[0][1])
        np.testing.assert_array_equal(vectors["1"], [0, 1])

    @unittest.skipUnless(SAMPLE.is_file() and SAMPLE.with_suffix(".rttm").is_file(), "Optional pyannote reference")
    def test_two_real_speakers_and_overlap(self):
        with wave.open(str(SAMPLE)) as reader:
            self.assertEqual((reader.getframerate(), reader.getnchannels(), reader.getsampwidth()), (RATE, 1, 2))
            pcm = np.frombuffer(reader.readframes(reader.getnframes()), dtype="<i2").astype("f") / 32768
        with LocalModels(MODELS, language="en") as model, tempfile.TemporaryFile() as stream:
            stream.write(pcm.tobytes())
            stream.flush()
            window = model.run(stream, 0, len(pcm))
            self.assertEqual(len(model.diarize.cache), 21)
            # Full windows can be reused, the padded tail must never replace them.
            fresh = model.diarize(pcm[12 * RATE:30 * RATE], 12 * RATE)
            self.assertEqual(len(model.diarize.cache), 21)
            self.assertEqual(len(fresh[2]), 2)
            self.assertTrue(all(12000 <= t.start < t.end <= 30000 for t in fresh[0]))
            # Live text sees everything up to the end of its window, with the same result.
            whole = model.diarize(pcm[12 * RATE:30 * RATE], 12 * RATE, True)
            self.assertEqual((whole[0], whole[1]), (window.turns, window.simultaneous))
            model.diarize.limit = 1
            self.assertEqual(len(model.diarize(pcm)[2]), 1)
        self.assertEqual(len(window.embeddings), 2)
        self.assertGreaterEqual(len(window.words), 65)
        self.assertTrue(window.simultaneous)
        self.assertTrue(all(t.end <= u.start for t, u in zip(window.turns, window.turns[1:])))
        self.assertAlmostEqual(window.turns[0].start, 6690, delta=130)
        rows = Transcript().update(window, 0, 30000, final=True)
        self.assertEqual({r["speaker"] for r in rows}, {"s1", "s2"})
        self.assertTrue(any(r["overlap"] for r in rows))
        self.assertFalse(any(r["pending"] for r in rows))
        reference = []
        for line in SAMPLE.with_suffix(".rttm").read_text().splitlines():
            fields = line.split()
            start, duration = float(fields[3]), float(fields[4])
            reference.append(Turn(round(start * 1000), round((start + duration) * 1000), fields[7]))
        pairs = []
        for t in range(10, 30000, 20):
            actual = [r.label for r in reference if r.start <= t < r.end]
            if len(actual) == 1:
                found = next((r.label for r in window.turns if r.start <= t < r.end), None)
                pairs.append((found, actual[0]))
        speakers = {r.label for r in reference}
        scores = []
        for order in itertools.permutations(speakers):
            mapping = dict(zip(window.embeddings, order))
            scores.append(sum(mapping.get(p) == r for p, r in pairs) / len(pairs))
        self.assertGreater(max(scores), 0.9)
        print(f"\nTwo-speaker reference, non-overlap speech frames matched {max(scores):.1%}")
