"""CPU inference for the unmodified Community-1 Pyannote and WeSpeaker checkpoints.

The network layouts correspond to pyannote.audio 4.2.0 PyanNet and WeSpeakerResNet34.
See the license and architecture notes distributed with the app.
"""
from __future__ import annotations

import json
import zipfile
from pathlib import Path

import numpy as np
from numpy.lib.stride_tricks import sliding_window_view
from scipy.special import expit

RATE = 16000
CHUNK = 10 * RATE
HOP = 270
FIELD = 991
FRAMES = 1 + (CHUNK - FIELD) // HOP
POWERSET = np.array([[0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1],
                     [1, 1, 0], [1, 0, 1], [0, 1, 1]], dtype=np.uint8)


def tensors(root: Path, component: str) -> dict[str, np.ndarray]:
    """Read regular float storage from the original HF zip, without loading pickle."""
    spec = json.loads((root / "tensors.json").read_text(encoding="utf-8"))[component]
    buffers, arrays = {}, {}
    with zipfile.ZipFile(root / component / "pytorch_model.bin") as z:
        for name, item in spec.items():
            key = item["key"]
            if key not in buffers:
                buffers[key] = z.read(key)
            arrays[name] = np.ndarray(tuple(item["shape"]), dtype="<f4", buffer=buffers[key],
                                      offset=item["offset"] * 4, strides=tuple(4 * s for s in item["strides"]))
    return arrays


def leaky(x):
    return np.maximum(x, 0.01 * x)


def _sincbank(w):
    p = "sincnet.conv1d.0.filterbank."
    low = 50 + np.abs(w[p + "low_hz_"])
    high = np.minimum(8000, low + 50 + np.abs(w[p + "band_hz_"]))
    band = high - low
    t = w[p + "n_"]
    window = w[p + "window_"]
    left = (np.sin(high * t) - np.sin(low * t)) * 2 / t * window
    odd = (np.cos(low * t) - np.cos(high * t)) * 2 / t * window
    real = np.concatenate((left, 2 * band, left[:, ::-1]), axis=1) / (2 * band)
    imag = np.concatenate((odd, np.zeros_like(band), -odd[:, ::-1]), axis=1) / (2 * band)
    return np.concatenate((real, imag))


class Segmentation:
    def __init__(self, root):
        self.w = tensors(root, "segmentation")
        self.filters = _sincbank(self.w)

    def normalize(self, x, layer):
        w = self.w
        centered = x - x.mean(axis=0, dtype=np.float64).astype(np.float32)
        inv = 1 / np.sqrt(np.mean(centered ** 2, axis=0) + 1e-5)
        return centered * (w[layer + ".weight"] * inv) + w[layer + ".bias"]

    def sincnet(self, pcm):
        x = self.normalize(pcm[:, None], "sincnet.wav_norm1d")
        x = np.ascontiguousarray(sliding_window_view(x[:, 0], 251)[::10]) @ self.filters.T
        np.abs(x, out=x)
        for i in range(3):
            if i:
                key = f"sincnet.conv1d.{i}"
                patches = sliding_window_view(x, 5, axis=0).reshape(len(x) - 4, -1)
                x = patches @ self.w[key + ".weight"].reshape(60, -1).T + self.w[key + ".bias"]
            x = x[:len(x) // 3 * 3].reshape(-1, 3, x.shape[1]).max(axis=1)
            x = leaky(self.normalize(x, f"sincnet.norm1d.{i}"))
        return x

    def recurrent(self, x, level, reverse):
        suffix = f"_l{level}" + ("_reverse" if reverse else "")
        w = self.w
        hidden_weights = w["lstm.weight_hh" + suffix]
        gates = x @ w["lstm.weight_ih" + suffix].T
        gates += w["lstm.bias_ih" + suffix] + w["lstm.bias_hh" + suffix]
        result = np.empty((len(x), 128), dtype=np.float32)
        cell = np.zeros(128, dtype=np.float32)
        h = np.zeros_like(cell)
        for i in (range(len(x) - 1, -1, -1) if reverse else range(len(x))):
            z = (gates[i] + hidden_weights @ h).reshape(4, 128)
            cell = expit(z[1]) * cell + expit(z[0]) * np.tanh(z[2])
            h = expit(z[3]) * np.tanh(cell)
            result[i] = h
        return result

    def __call__(self, pcm):
        x = self.sincnet(pcm)
        for layer in range(4):
            x = np.concatenate([self.recurrent(x, layer, rev) for rev in (False, True)], axis=1)
        for layer in ("linear.0", "linear.1"):
            x = leaky(x @ self.w[layer + ".weight"].T + self.w[layer + ".bias"])
        logits = x @ self.w["classifier.weight"].T + self.w["classifier.bias"]
        return POWERSET[logits.argmax(axis=1)]


def mel_filters():
    # 80 triangular Kaldi bands from 20 Hz to the 8 kHz Nyquist frequency.
    m = 1127 * np.log1p(np.arange(257, dtype="f") * (RATE / 512) / 700)
    centers = np.linspace(1127 * np.log1p(20 / 700), 1127 * np.log1p(8000 / 700), 82, dtype="f")
    delta = centers[1] - centers[0]
    return np.maximum(0, 1 - np.abs(m[:, None] - centers[None, 1:-1]) / delta)


WINDOW = np.hamming(400).astype("f")
MEL = mel_filters()


def fbank(pcm):
    x = sliding_window_view(pcm * 32768, 400)[::160]
    x = x - x.mean(axis=1, keepdims=True)
    x[:, 1:] -= 0.97 * x[:, :-1]
    x[:, 0] *= 0.03
    power = np.abs(np.fft.rfft(x * WINDOW, n=512, axis=1)) ** 2
    mel = np.log(np.maximum(power @ MEL, np.finfo(np.float32).eps))
    return (mel - mel.mean(axis=0, keepdims=True)).astype("f", copy=False)


class Convolution:
    """Fold inference BatchNorm into each convolution. Activations are time × mel × channels."""
    def __init__(self, w, conv, norm, stride=1):
        weight = w[conv + ".weight"]
        gain = w[norm + ".weight"] / np.sqrt(w[norm + ".running_var"] + 1e-5)
        self.bias = w[norm + ".bias"] - w[norm + ".running_mean"] * gain
        self.stride = stride
        self.size = weight.shape[-1]
        self.weight = np.ascontiguousarray(weight.transpose(3, 2, 1, 0).reshape(-1, len(gain)) * gain)

    def __call__(self, x):
        step = self.stride
        if self.size == 3:
            pad = np.pad(x, ((1, 1), (1, 1), (0, 0)))
            patches = sliding_window_view(pad, (3, 3), axis=(0, 1))[::step, ::step]
            patches = patches.transpose(0, 1, 3, 4, 2)
        else:
            patches = x[::step, ::step]
        t, mel = patches.shape[:2]
        features = patches.reshape(t * mel, -1) @ self.weight
        features += self.bias
        return features.reshape(t, mel, -1)


class Embedding:
    def __init__(self, root):
        w = tensors(root, "embedding")
        self.start = Convolution(w, "resnet.conv1", "resnet.bn1")
        self.blocks = []
        for level, count in enumerate([3, 4, 6, 3], 1):
            for block in range(count):
                p = f"resnet.layer{level}.{block}."
                stride = 2 if level > 1 and block == 0 else 1
                shortcut = Convolution(w, p + "shortcut.0", p + "shortcut.1", 2) if stride == 2 else None
                self.blocks.append((Convolution(w, p + "conv1", p + "bn1", stride),
                                    Convolution(w, p + "conv2", p + "bn2"), shortcut))
        self.projection = w["resnet.seg_1.weight"]
        self.bias = w["resnet.seg_1.bias"]

    def features(self, pcm):
        x = self.start(fbank(pcm)[:, :, None])
        np.maximum(x, 0, out=x)
        for first, second, down in self.blocks:
            shortcut = x if down is None else down(x)
            y = first(x)
            np.maximum(y, 0, out=y)
            x = second(y)
            x += shortcut
            np.maximum(x, 0, out=x)
        return x.transpose(0, 2, 1).reshape(len(x), -1)

    def pool(self, frames, weights):
        indices = np.arange(len(frames)) * len(weights) // len(frames)
        sample = frames[weights[indices].astype(bool)]
        if len(sample) < 2:
            return np.zeros(256, dtype="f")
        stats = np.concatenate((sample.mean(axis=0), sample.std(axis=0, ddof=1)))
        return self.projection @ stats + self.bias

    def separate(self, pcm, frames, masks, clean):
        """Check a slot reused across a long pause using the same ResNet features.

        A single local PyanNet label may join two adjacent, similar voices.
        Only propose a split with enough clean audio on both sides, a real
        break in speech and a free local slot. VBx still makes the global call.
        """
        free = list(np.flatnonzero(~masks.any(axis=0)))
        if len(pcm) != CHUNK or not free or clean.sum(axis=0).max() < 240:
            return
        x = pcm.reshape(-1, RATE // 50)
        power = np.einsum("ij,ij->i", x, x) / x.shape[1]
        quiet = power < min(1e-4, np.quantile(power, 0.90) * 0.0016)
        gaps = np.flatnonzero(np.diff(np.r_[False, quiet, False])).reshape(-1, 2)
        cuts = [int((a + b) * x.shape[1] / (2 * HOP)) for a, b in gaps if b - a >= 15]
        for source in np.flatnonzero(clean.sum(axis=0) >= 240):
            # An intervening turn can also separate two local contributions.
            breaks = np.flatnonzero(np.diff(np.r_[False, masks[:, source] == 0, False])).reshape(-1, 2)
            candidates = cuts + [(a + b) // 2 for a, b in breaks if b - a >= 60]
            best = None
            for cut in candidates:
                if not free or clean[:cut, source].sum() < 120 or clean[cut:, source].sum() < 120:
                    continue
                left, right = clean[:, source].copy(), clean[:, source].copy()
                left[cut:], right[:cut] = 0, 0
                a, b = self.pool(frames, left), self.pool(frames, right)
                similarity = float(a @ b / max(np.linalg.norm(a) * np.linalg.norm(b), 1e-8))
                if similarity < 0.53 and (best is None or similarity < best[0]):
                    best = (similarity, cut)
            if best is not None:
                cut = best[1]
                target = free.pop()
                for array in (masks, clean):
                    array[cut:, target] = array[cut:, source]
                    array[cut:, source] = 0

    def __call__(self, pcm, masks):
        # The backbone is shared across local speakers. Apply each speaker's
        # mask only in statistics pooling, as in the checkpoint's TSTP layer.
        result = np.zeros((3, 256), dtype="f")
        if not masks.any():
            return result
        x = self.features(pcm)
        clean = masks * (masks.sum(axis=1, keepdims=True) == 1)
        self.separate(pcm, x, masks, clean)
        for slot in range(3):
            chosen = clean[:, slot] if clean[:, slot].sum() > 2 else masks[:, slot]
            result[slot] = self.pool(x, chosen)
        return result
