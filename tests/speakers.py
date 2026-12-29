"""Measure who-spoke-when on a labelled meeting: speakers.py RESOURCES WAV RTTM [MAX_SPEAKERS]

Replays a 16 kHz mono recording through the live and the final speaker analysis, without
words. The far-field recordings of the AMI corpus (Array1-01) are close to one microphone
on a table. Generated voices are too easy: they hid that live speakers were often wrong.
"""
import os
import sys
import wave
from pathlib import Path

os.environ.setdefault("VECLIB_MAXIMUM_THREADS", "4")
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import numpy as np
from scipy.optimize import linear_sum_assignment

from engine.alignment import UNKNOWN, SpeakerTracker, Turn, Window
from engine.community import Community
from engine.networks import RATE
from engine.worker import HOP, WINDOW


def grid(turns, count):
    names = sorted({t.label for t in turns} - {UNKNOWN})
    table = np.zeros((count, max(1, len(names))), dtype=bool)
    for t in turns:
        if t.label != UNKNOWN:
            table[round(t.start / 10):round(t.end / 10), names.index(t.label)] = True
    return table


def report(title, reference, turns):
    found = grid(turns, len(reference))
    a, b = linear_sum_assignment(reference.T.astype(int) @ found.astype(int), maximize=True)
    right = (reference[:, a] & found[:, b]).sum(axis=1)
    people, heard = reference.sum(axis=1), found.sum(axis=1)
    alone = (people == 1) & (heard > 0)
    print(f"{title}: wrong person {1 - (right[alone] > 0).mean():.1%} of speech by one person, "
          f"diarization error {(np.maximum(people, heard) - right).sum() / people.sum():.1%}, "
          f"{found.shape[1]} speakers of {reference.shape[1]}", flush=True)


with wave.open(sys.argv[2]) as file:
    assert (file.getframerate(), file.getnchannels(), file.getsampwidth()) == (RATE, 1, 2)
    pcm = np.frombuffer(file.readframes(file.getnframes()), "<i2").astype("f") / 32768
lines = [line.split() for line in Path(sys.argv[3]).read_text().splitlines()]
reference = grid([Turn(round(float(x[3]) * 1000), round((float(x[3]) + float(x[4])) * 1000), x[7]) for x in lines],
                 len(pcm) // 160)
limit = int(sys.argv[4]) if len(sys.argv) > 4 else 0
diarize, tracker, shown = Community(Path(sys.argv[1]) / "models/community-1", limit), SpeakerTracker(limit), []
for end in range(HOP, len(pcm) + 1, HOP):
    start = max(0, end - WINDOW)
    turns = tracker.resolve(Window([], *diarize(pcm[start:end], start, True)), 0, end // 16, True)
    # The number a remark had when it was three to six seconds old.
    a, b = end // 16 - 6000, end // 16 - 3000
    shown += [Turn(max(a, t.start), min(b, t.end), t.label) for t in turns if t.end > a and t.start < b]
report("live, as first shown", reference, shown)
report("live, at the end", reference, tracker.history)
report("final", reference, tracker.resolve(Window([], *diarize(pcm)), 0, len(pcm) // 16, True))
