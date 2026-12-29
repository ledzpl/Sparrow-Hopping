"""Measure a long meeting with the bundled engine: soak.py RESOURCES WAV [MINUTES] [metal|cpu]

Sends a 16 kHz mono recording, repeated to the requested length, through the real worker.
Run it on the slowest Mac that has to be supported. A live window must stay well below 3 s.
"""
import io
import resource
import sys
import time
import wave
from pathlib import Path

root = Path(sys.argv[1]).resolve()
sys.path.insert(0, str(root))
import numpy as np
from engine import models as engine
from engine.worker import record

minutes = int(sys.argv[3]) if len(sys.argv) > 3 else 60
backend = sys.argv[4] if len(sys.argv) > 4 else "metal"
with wave.open(sys.argv[2]) as file:
    assert (file.getframerate(), file.getnchannels(), file.getsampwidth()) == (16000, 1, 2)
    clip = np.frombuffer(file.readframes(file.getnframes()), "<i2").astype("<f4") / 32768
count = minutes * 60 * engine.RATE
pcm = np.resize(clip, count)
original = engine.LocalModels._open
engine.LocalModels._open = lambda self, load, backends=(backend,): original(self, load, backends)

began = time.time()
with engine.LocalModels(root / "models") as models:
    print(f"load {time.time() - began:.1f} s", flush=True)
    took = []
    run = models.run

    def timed(file, start, end, final=False, progress=None):
        at = time.time()
        result = run(file, start, end, final=final, progress=progress)
        if not final:
            took.append(time.time() - at)
        return result
    models.run = timed
    finishing = 0.0
    last = {}

    def emit(event, **data):
        global finishing, last
        if event == "finishing":
            finishing = time.time()
        if event in ("final", "error"):
            last = {"event": event, **data}

    class Source(io.BytesIO):
        """The first minute arrives in real steps, the rest at once."""
        def read1(self, size=-1):
            if self.tell() < 60 * 64000:
                while self.tell() // 64000 > (len(took) + 2) * 3:
                    time.sleep(0.01)
            return super().read1(size)
    record(models, Source(pcm.tobytes()), emit)
print(f"{backend}: live window median {np.median(took):.2f} s, slowest {max(took):.2f} s ({len(took)} windows)")
print(f"{minutes} min: {last['event']} after {time.time() - finishing:.0f} s, {len(last.get('rows', []))} rows through "
      f"{last.get('through', 0) / 60000:.1f} min, peak {resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 2 ** 30:.2f} GB")
sys.exit(last["event"] != "final" or last["through"] != minutes * 60000)
