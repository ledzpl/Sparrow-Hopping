"""Test-only engine that follows a plan: crash, error, hang, late or work, one word per launch."""
import json
import os
import signal
import sys
import time
from pathlib import Path

plan = Path(sys.argv[2]) / "plan"
steps = plan.read_text().split()
if len(steps) > 1:
    plan.write_text(" ".join(steps[1:]))


def emit(event, **data):
    print(json.dumps({"event": event, **data}), flush=True)


def rows(seconds):
    # The speakers have other numbers than before the restart.
    spans = [(0, 4000, "s2"), (4000, 9000, "s1"), (9000, 12000, "s3")]
    return [{"start": a, "end": b, "speaker": s, "text": s, "overlap": False, "pending": False}
            for a, b, s in spans if a < seconds * 1000 or s == "s3"]


if steps[0] == "crash":
    os.kill(os.getpid(), signal.SIGSEGV)
if steps[0] == "hang":
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
    time.sleep(8)
    raise SystemExit
emit("status", message="Loading")
if steps[0] == "error":
    emit("error", message="메모리가 부족합니다.")
    raise SystemExit(1)
if steps[0] == "late":
    time.sleep(0.5)
emit("ready")
heard = told = 0
while data := sys.stdin.buffer.read1(64000):
    heard += len(data)
    while told + 3 <= heard // 64000:
        told += 3
        # Early results reach less far than the text already shown.
        emit("transcript", rows=rows(told)[:1] if told < 9 else rows(told), through=told * 1000)
emit("finishing")
emit("final", rows=rows(12), through=heard // 64)
