"""Offline Community-1 inference with PyanNet, WeSpeaker ResNet34 and pyannote VBx."""
from __future__ import annotations

from pathlib import Path

import numpy as np
from scipy.cluster.hierarchy import linkage, fcluster
from scipy.optimize import linear_sum_assignment

from .alignment import Turn
from .networks import CHUNK, FIELD, FRAMES, HOP, RATE, Embedding, Segmentation
from .pyannote_vbx import vbx_setup, cluster_vbx


def normalized(x):
    return x / np.maximum(np.linalg.norm(x, axis=-1, keepdims=True), 1e-10)


def capped_means(data, count):
    """Deterministic spherical k-means when the selected upper bound is exceeded."""
    x = normalized(data)
    seeds = [0]
    distance = x @ x[0]
    for _ in range(count - 1):
        seeds.append(int(np.argmin(distance)))
        distance = np.maximum(distance, x @ x[seeds[-1]])
    means = data[seeds].copy()
    previous = None
    for _ in range(30):
        assignment = (x @ normalized(means).T).argmax(axis=1)
        if np.array_equal(previous, assignment):
            break
        previous = assignment
        for i in range(count):
            if np.any(assignment == i):
                means[i] = data[assignment == i].mean(axis=0)
    return means


class Community:
    """One instance per recording. Only immutable 10 s windows are reusable."""
    def __init__(self, root: Path, limit: int = 0):
        self.segment = Segmentation(root)
        self.embed = Embedding(root)
        self.xvec, self.plda, self.phi = vbx_setup(
            root / "plda/xvec_transform.npz", root / "plda/plda.npz")
        self.cache = {}
        self.limit = limit

    def _window(self, pcm, absolute_start):
        valid = len(pcm)
        full = valid == CHUNK
        if full and absolute_start in self.cache:
            return self.cache[absolute_start]
        if not full:
            pcm = np.pad(pcm, (0, CHUNK - valid))
        masks = self.segment(pcm)
        if not full:
            # PyanNet takes 10 s, but the embedding network subtracts the
            # mean of its *entire* input. Synthetic trailing silence would
            # bias the very first speaker profile, especially in a noisy room.
            usable = int(np.count_nonzero(np.arange(FRAMES) * HOP + FIELD // 2 < valid))
            masks[usable:] = 0
            vectors = (self.embed(pcm[:valid], masks[:usable]) if valid >= RATE // 10
                       else np.zeros((3, 256), dtype="f"))
        else:
            vectors = self.embed(pcm, masks)
        entry = masks, vectors
        if full:
            self.cache[absolute_start] = entry
        return entry

    def _centroids(self, vectors, masks, most=4096):
        clean_frames = (masks * (masks.sum(axis=-1, keepdims=True) == 1)).sum(axis=1)
        valid = np.isfinite(vectors).all(axis=2) & (np.linalg.norm(vectors, axis=2) > 1e-8)
        support = (clean_frames >= 0.2 * FRAMES) & valid
        # During the first few updates VBx has little history. Do not merge
        # clear, dissimilar voices observed together in a short local window.
        minimum = 1
        if len(masks) <= 10:
            strong = (clean_frames >= 36) & valid
            for group, good in zip(vectors, strong):
                x = normalized(group[good])
                if len(x) > 1 and (x @ x.T - np.eye(len(x))).max() < 0.61:
                    minimum = max(minimum, len(x))
            if self.limit:
                minimum = min(minimum, self.limit)
            if minimum > 1:
                support = strong
        # In a short live window there may be no one with two full seconds
        # of clean speech. Preserve the local hypotheses instead of a NaN mean.
        if support.sum() < 2:
            support = (clean_frames >= 20) & valid
        if not support.any():
            support = valid
        data = vectors[support]
        if not len(data):
            return np.zeros((1, 256), dtype=np.float32)
        if len(data) == 1:
            return data
        # Bound the quadratic linkage matrix for very long meetings.
        if len(data) > most:
            data = data[np.linspace(0, len(data) - 1, most, dtype=int)]
        tree = linkage(normalized(data), method="centroid", metric="euclidean")
        labels = fcluster(tree, 0.6, criterion="distance") - 1
        features = self.plda(self.xvec(data), lda_dim=128)
        posterior, priors = cluster_vbx(labels, features, self.phi, Fa=0.07, Fb=0.8, maxIters=20)
        weights = posterior[:, priors > 1e-7]
        centers = (weights.T @ data) / weights.sum(axis=0)[:, None]
        if 3 <= len(masks) <= 10:
            # The same three people need not all speak in a single 10 s
            # window. Preserve well-separated clusters that each recur in
            # at least three observations of two seconds of clean speech.
            reliable = clean_frames[support] >= 120
            groups, counts = np.unique(labels[reliable], return_counts=True)
            stable = groups[counts >= 3]
            if len(stable) > len(centers) and (not self.limit or len(stable) <= self.limit):
                anchors = np.stack([data[(labels == k) & reliable].mean(axis=0) for k in stable])
                x = normalized(anchors)
                if (x @ x.T - np.eye(len(x))).max() < 0.58:
                    centers = anchors
        if len(centers) < minimum:
            centers = capped_means(data, min(len(data), minimum))
        elif self.limit and len(centers) > self.limit:
            centers = capped_means(data, self.limit)
        return centers

    def __call__(self, pcm, first_sample=0, whole=False):
        """Who speaks when in this sound, or `whole`, in everything heard up to its end.

        A few seconds of a distant voice say little about who it is. Together
        with all earlier windows, which are cached, the same voice is clear.
        """
        steps = max(0, (len(pcm) - CHUNK + RATE - 1) // RATE)
        offsets = range(0, (steps + 1) * RATE, RATE)
        observations = [self._window(pcm[i:i + CHUNK], first_sample + i) for i in offsets]
        length = len(pcm)
        if whole and first_sample:
            known = {first_sample + i: found for i, found in zip(offsets, observations)}
            length += first_sample
            known |= {at: found for at, found in self.cache.items() if at + CHUNK <= length}
            offsets = sorted(known)
            observations = [known[at] for at in offsets]
            first_sample = 0
        masks, vectors = (np.stack(values) for values in zip(*observations))
        if not masks.any():
            return [], [], {}
        # Live text has 3 s for everything, also on a slower Mac.
        centers = self._centroids(vectors, masks, 1500 if whole else 4096)
        cost = normalized(vectors) @ normalized(centers).T
        assignments = np.full((len(offsets), 3), -1, dtype=int)
        for i, score in enumerate(cost):
            active = np.flatnonzero(masks[i].any(axis=0))
            if not len(active):
                continue
            if len(active) > len(centers):
                assignments[i, active] = score[active].argmax(axis=1)
            else:
                slot, speaker = linear_sum_assignment(score[active], maximize=True)
                assignments[i, active[slot]] = speaker
        return reconstruct(offsets, masks, assignments, centers, first_sample, length)


def reconstruct(offsets, masks, assignments, centers, first_sample, length):
    """Aggregate votes from overlapping windows and emit exclusive and overlap spans."""
    n = (length + HOP - 1) // HOP
    score = np.zeros((n, len(centers)), dtype=np.uint8)
    counts = np.zeros(n, dtype=np.float32)
    weight = np.zeros_like(counts)
    for start, mask, labels in zip(offsets, masks, assignments):
        a = round(start / HOP)
        b = min(n, a + len(mask))
        local = mask[:b - a]
        counts[a:b] += local.sum(axis=1)
        weight[a:b] += 1
        for slot, who in enumerate(labels):
            if who >= 0:
                score[a:b, who] += local[:, slot]
    mean = counts / np.maximum(1, weight)
    best = np.argmax(score, axis=1).astype(np.int32)
    best[(mean < 0.5) | (score.max(axis=1) == 0)] = -1
    overlap = mean >= 1.5
    # A 10 s window has a smaller effective area than its physical span.
    # Extend the last detected frame to the recording boundary, never beyond.
    if n and (covered := np.flatnonzero(weight > 0)).size:
        last = covered[-1]
        best[last + 1:] = best[last]
        overlap[last + 1:] = overlap[last]

    def spans(track):
        edges = np.r_[0, np.flatnonzero(track[1:] != track[:-1]) + 1, n]
        times = np.where(edges == 0, 0, edges * HOP + (FIELD - HOP) // 2)
        times[-1] = length
        times = np.minimum(times, length)
        times = np.rint((times + first_sample) / 16).astype(int).tolist()
        for i, (a, b) in enumerate(zip(times, times[1:])):
            if b > a:
                yield a, b, int(track[edges[i]])
    turns = [Turn(a, b, str(uid)) for a, b, uid in spans(best) if uid >= 0]
    concurrent = [(a, b) for a, b, yes in spans(overlap) if yes]
    voices = {str(i): vector for i, vector in enumerate(centers)}
    return turns, concurrent, voices
