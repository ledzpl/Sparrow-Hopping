"""Optional real-time check with local Korean preview audio and simulated room noise.

Run with the app's Python. No microphone, user files or network connection.
"""
import json
import subprocess
import sys
import tempfile
import threading
import time
import wave
from pathlib import Path

import numpy as np

ROOT = Path(sys.executable).resolve().parents[2]
PREVIEWS = Path("/System/Library/AssetsV2/com_apple_MobileAsset_TTSAXResourceModelAssets")
RATE = 16000


def fixture(temp):
    clips = []
    for name in ("Minsu", "Jina", "Yuna"):
        path = next(PREVIEWS.glob(f"*/AssetData/Contents/com.apple.voice.enhanced.ko-KR.{name}.caf"), None)
        if path is None:
            raise SystemExit("This optional check needs macOS Korean enhanced voice previews.")
        target = temp / (name + ".wav")
        subprocess.run(["/usr/bin/afconvert", "-f", "WAVE", "-d", "LEI16@16000", str(path), str(target)],
                       check=True)
        with wave.open(str(target)) as audio:
            assert audio.getnchannels() == 1 and audio.getframerate() == RATE
            data = np.frombuffer(audio.readframes(audio.getnframes()), dtype="<i2").astype("f") / 32768
        target.unlink()
        assert 4 * RATE <= len(data) <= 5 * RATE
        clips.append(np.pad(data, (0, 5 * RATE - len(data))))
    speech = np.concatenate([clips[i] for i in (0, 1, 2, 1, 0, 2)])
    speech *= np.repeat(np.array([0.42, 0.56, 0.31, 0.42, 0.56, 0.35], dtype="f"), 5 * RATE)
    room = speech.copy()
    for delay, gain in [(193, .16), (390, .07), (832, .043), (1601, .026)]:
        room[delay:] += gain * speech[:-delay]
    room += np.random.default_rng(3327).normal(scale=0.003, size=len(room)).astype("f")
    return room


def replay(child, pcm, start):
    for end in range(1600, len(pcm) + 1, 1600):
        time.sleep(max(0, start + end / RATE - time.monotonic()))
        child.stdin.write(pcm[end - 1600:end].tobytes())
        child.stdin.flush()
    child.stdin.close()


def check(temp):
    pcm = fixture(temp)
    cmd = [sys.executable, "-IBu", str(ROOT / "engine/main.py"), "live", str(ROOT / "models"), "--language", "ko"]
    env = {"TMPDIR": str(temp), "HOME": str(temp), "PATH": "/usr/bin:/bin"}
    with subprocess.Popen(cmd, cwd=temp, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL) as child:
        updates = []
        final = None
        for line in child.stdout:
            report = json.loads(line)
            if report["event"] == "ready":
                start = time.monotonic()
                thread = threading.Thread(target=replay, args=(child, pcm, start), daemon=True)
                thread.start()
            elif report["event"] in ("transcript", "final"):
                elapsed = time.monotonic() - start
                seconds = report["through"] / 1000
                labels = [row["speaker"] for row in report["rows"]]
                print(f"{report['event']}  input {seconds:2.0f}s  elapsed {elapsed:.2f}s  {labels}", flush=True)
                if report["event"] == "transcript":
                    updates.append(seconds)
                else:
                    final = report
            elif report["event"] in ("warning", "error"):
                print(report)
        assert child.wait(timeout=10) == 0
        assert not list(temp.iterdir())
        assert len(updates) >= 2 and final and final["through"] == 30000
        assert [row["speaker"] for row in final["rows"]] == ["s1", "s2", "s3", "s2", "s1", "s3"]
        assert all(abs(row["start"] - i * 5000) < 250 for i, row in enumerate(final["rows"]))


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        check(Path(directory))
