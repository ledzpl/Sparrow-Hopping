"""Join word times to exclusive speech turns. All offsets here are absolute milliseconds."""

from __future__ import annotations

import math
import re
from collections import defaultdict
from dataclasses import dataclass, replace
from typing import Sequence

UNKNOWN = "unknown"


@dataclass(frozen=True, slots=True)
class Turn:
    start: int
    end: int
    label: str


@dataclass(frozen=True, slots=True)
class Word:
    start: int
    end: int
    text: str
    speaker: str = UNKNOWN
    overlap: bool = False
    untimed: bool = False

    @property
    def middle(self) -> int:
        return (self.start + self.end) // 2


@dataclass(slots=True)
class Window:
    words: list[Word]
    turns: list[Turn]
    simultaneous: list[tuple[int, int]]
    embeddings: dict[str, Sequence[float]]
    # The turns cover the meeting from its start, not just the time of the words.
    whole: bool = False


def simultaneous(turns: list[Turn]) -> list[tuple[int, int]]:
    """Use independent speaker tracks; adjacent turns alone never imply overlap."""
    events = [(t.start, 1, t.label) for t in turns] + [(t.end, -1, t.label) for t in turns]
    active: dict[str, int] = {}
    regions = []
    start = None
    for at, change, label in sorted(events):
        active[label] = active.get(label, 0) + change
        if active[label] <= 0:
            del active[label]
        if start is None and len(active) >= 2:
            start = at
        elif start is not None and len(active) < 2:
            if at > start:
                regions.append((start, at))
            start = None
    return regions


def unit(vector: Sequence[float]) -> tuple[float, ...]:
    length = math.sqrt(sum(float(x) ** 2 for x in vector))
    return tuple(float(x) / length for x in vector) if math.isfinite(length) and length > 0 else ()


def dot(a: Sequence[float], b: Sequence[float]) -> float:
    if not a or len(a) != len(b):
        return -1.0
    return sum(x * y for x, y in zip(a, b))


def intervals(a: list[Turn], b: list[Turn]) -> dict[tuple[str, str], int]:
    """Accumulate shared time in two sorted, exclusive timelines."""
    i = j = 0
    common = defaultdict(int)
    while i < len(a) and j < len(b):
        left, right = a[i], b[j]
        shared = min(left.end, right.end) - max(left.start, right.start)
        if shared > 0:
            common[left.label, right.label] += shared
        if left.end <= right.end:
            i += 1
        else:
            j += 1
    return common


def match(scores: dict[tuple[str, str], float]) -> dict[str, str]:
    """One-to-one matching, with the option of assigning a new identity.

    Use a rectangular Hungarian assignment. A dummy column per label permits
    rejecting all weak matches, also when a new speaker joins a busy room.
    """
    if not scores:
        return {}
    rows = sorted({k[0] for k in scores})
    columns = sorted({k[1] for k in scores})
    n, m = len(rows), len(columns) + len(rows)
    u, v, p, way = [0.0] * (n + 1), [0.0] * (m + 1), [0] * (m + 1), [0] * (m + 1)
    for i in range(1, n + 1):
        p[0] = i
        j0 = 0
        mins = [math.inf] * (m + 1)
        used = [False] * (m + 1)
        while p[j0] != 0:
            used[j0] = True
            i0 = p[j0]
            delta, j1 = math.inf, 0
            for j in range(1, m + 1):
                if used[j]:
                    continue
                weight = scores.get((rows[i0 - 1], columns[j - 1]), 0.0) if j <= len(columns) else 0
                current = -weight - u[i0] - v[j]
                if current < mins[j]:
                    mins[j], way[j] = current, j0
                if mins[j] < delta:
                    delta, j1 = mins[j], j
            for j in range(m + 1):
                if used[j]:
                    u[p[j]] += delta
                    v[j] -= delta
                else:
                    mins[j] -= delta
            j0 = j1
        while j0:
            j1 = way[j0]
            p[j0] = p[j1]
            j0 = j1
    return {rows[p[j] - 1]: col for j, col in enumerate(columns, 1)
            if p[j] and scores.get((rows[p[j] - 1], col), 0) > 0}


class SpeakerTracker:
    """Map local pyannote labels to meeting-only identities across windows."""

    def __init__(self, limit: int = 0) -> None:
        self.history: list[Turn] = []
        self.voices: dict[str, tuple[float, ...]] = {}
        self.heard: dict[str, int] = defaultdict(int)
        # Everyone who ever had a number. A voice that was joined with another
        # for a moment gets its own number back, and the name typed for it.
        self.known: dict[str, tuple[float, ...]] = {}
        self.limit = limit
        self.count = 0
        self.last_end = 0

    def resolve(self, window: Window, start: int, end: int, final: bool = False) -> list[Turn]:
        turns = sorted(window.turns, key=lambda t: t.start)
        # Only compare the portion the previous analysis actually heard.
        past = self.history
        if not final:
            index = len(past)
            while index and past[index - 1].end > start:
                index -= 1
            past = past[index:]
        common = intervals(turns, past)
        earlier = defaultdict(int)
        duration = defaultdict(int)
        new_speech = defaultdict(int)
        for t in turns:
            duration[t.label] += t.end - t.start
            earlier[t.label] += max(0, min(self.last_end, t.end) - t.start)
            new_speech[t.label] += max(0, t.end - max(t.start, self.last_end))
        vectors = {key: unit(vector) for key, vector in window.embeddings.items()}
        candidates = (set(self.voices) | set(self.known) | {t.label for t in past}) - {UNKNOWN}
        scores = {}
        for label in duration:
            for uid in candidates:
                shared = common.get((label, uid), 0)
                ratio = shared / max(1, earlier[label])
                similarity = dot(vectors.get(label, ()), self.voices.get(uid) or self.known.get(uid, ()))
                # Require some temporal or acoustic evidence. Never rely on
                # SPEAKER_00 etc. being the same person in separate calls.
                time_score = 0.0
                if shared >= 150 and (ratio >= 0.34 or shared >= 1400):
                    time_score = ratio * min(1.0, shared / 850) + 0.1 * math.log1p(shared / 1000)
                voice_score = max(0.0, (similarity - 0.48) / 0.52)
                if time_score or voice_score:
                    scores[label, uid] = time_score + voice_score
        mapping = match(scores)
        for label in duration:
            if label not in mapping:
                # A cap on the local clusters alone would still create a new
                # participant each time an unfamiliar voice follows a pause.
                # The final pass replaces every row, so only people in this
                # result take a place, not a live number it no longer uses.
                used = len(set(mapping.values()) - {UNKNOWN}) if final else self.count
                if self.limit and used >= self.limit:
                    mapping[label] = UNKNOWN
                    continue
                self.count += 1
                mapping[label] = f"s{self.count}"
            uid = mapping[label]
            vec = vectors.get(label, ())
            old = self.voices.get(uid)
            if vec and duration[label] >= 800 and (new_speech[label] >= 350 or not old):
                if not old:
                    self.voices[uid] = vec
                elif dot(vec, old) >= 0.40:
                    self.voices[uid] = unit([x * 0.75 + y * 0.25 for x, y in zip(old, vec)])
        if final:
            # The whole recording gives the best vector and speaking time.
            self.voices, self.heard = {}, defaultdict(int)
        for label, uid in mapping.items():
            if uid == UNKNOWN:
                continue
            self.heard[uid] += duration[label] if final else new_speech[label]
            if final and vectors.get(label):
                self.voices[uid] = self.known[uid] = vectors[label]
        mapped = [replace(t, label=mapping[t.label]) for t in turns]
        # Commit the recent part of the newly labelled timeline, with an
        # interior cut so the rolling left edge cannot change older history.
        cut = 0 if final else max(start, self.last_end - 5500)
        while self.history and self.history[-1].start >= cut:
            self.history.pop()
        if self.history and self.history[-1].end > cut:
            self.history[-1] = replace(self.history[-1], end=cut)
        self.history.extend(replace(t, start=max(cut, t.start)) for t in mapped if t.end > cut)
        self.last_end = end
        return mapped

    def profiles(self) -> dict[str, dict]:
        """Voice vectors and speaking time, for the client to compare with saved names."""
        return {uid: dict(vector=[round(x, 5) for x in vector], ms=self.heard[uid])
                for uid, vector in self.voices.items()}


def align(words: list[Word], turns: list[Turn], overlaps: list[tuple[int, int]]) -> list[Word]:
    """Choose the greatest time intersection. Keep uncertain gaps unattributed."""
    result = []
    i = j = 0
    for word in words:
        while i < len(turns) and turns[i].end < word.start - 350:
            i += 1
        scores = defaultdict(int)
        nearest, distance = UNKNOWN, 351
        k = i
        while k < len(turns) and turns[k].start <= word.end + 350:
            turn = turns[k]
            k += 1
            cross = min(word.end, turn.end) - max(word.start, turn.start)
            if cross > 0:
                scores[turn.label] += cross
            if -cross < distance:
                nearest, distance = turn.label, -cross
        speaker = max(scores, key=scores.get) if scores else nearest
        while j < len(overlaps) and overlaps[j][1] <= word.start:
            j += 1
        overlap = j < len(overlaps) and overlaps[j][0] < word.end
        result.append(replace(word, speaker=UNKNOWN if word.untimed else speaker, overlap=overlap))
    _align_overlapping_sentences(result)
    return result


def _align_overlapping_sentences(words: list[Word]) -> None:
    """For one speaker handoff inside a short overlap, prefer a close sentence break.

    Only words touched by the overlap may move. Keep all times and the warning
    flags, and preserve the acoustic result if punctuation is ambiguous.
    """
    i = 0
    while i < len(words):
        if not words[i].overlap:
            i += 1
            continue
        left = i - 1
        while i < len(words) and words[i].overlap:
            i += 1
        if left < 0 or i == len(words):
            continue
        a, b = words[left].speaker, words[i].speaker
        if a == b or UNKNOWN in (a, b):
            continue
        if words[i].start - words[left].end > 1500:
            continue
        edges = range(left + 1, i + 1)
        changes = [j for j in edges if words[j].speaker != words[j - 1].speaker]
        stops = [j for j in edges if words[j - 1].text.endswith((".", "?", "!", "…", "。", "？", "！", "؟"))]
        if len(changes) != 1 or len(stops) != 1:
            continue
        split, stop = changes[0], stops[0]
        if abs(words[stop].start - words[split].start) > 600:
            continue
        for j in range(min(split, stop), max(split, stop)):
            words[j] = replace(words[j], speaker=a if j < stop else b)


def unheard(words: list[Word], turns: list[Turn], shortest: int = 1200) -> list[tuple[int, int]]:
    """Stretches where someone speaks and no word was written.

    When the language changes, the model often keeps one language and leaves
    out the other. A stretch it hears on its own comes out right.
    """
    speech: list[list[int]] = []
    for turn in sorted(turns, key=lambda t: t.start):
        if speech and turn.start - speech[-1][1] < 300:
            speech[-1][1] = max(speech[-1][1], turn.end)
        else:
            speech.append([turn.start, turn.end])
    spans = sorted((w.start, w.end) for w in words)
    holes, i = [], 0
    for start, end in speech:
        while i < len(spans) and spans[i][1] <= start:
            i += 1
        at, k = start, i
        while k < len(spans) and spans[k][0] < end:
            if spans[k][0] - at >= shortest:
                holes.append((at, spans[k][0]))
            at = max(at, spans[k][1])
            k += 1
        if end - at >= shortest:
            holes.append((at, end))
    return holes


def splice(old: list[Word], fresh: list[Word], cut: int) -> list[Word]:
    """Join a new hypothesis to the stable prefix using a nearby common word.

    Matching around a time boundary avoids duplicating a word whose estimated
    center moved across that boundary in the re-decoded context.
    """
    if cut <= 0:
        return fresh
    def normalized(word: Word) -> str:
        return re.sub(r"\W+", "", word.text).casefold()

    i = len(old)
    while i and old[i - 1].middle >= cut - 1600:
        i -= 1
    anchor = None
    for a in range(i, len(old)):
        left = old[a]
        if left.middle > cut + 1200:
            break
        key = normalized(left)
        if not key:
            continue
        for b, right in enumerate(fresh):
            if right.middle > cut + 1700:
                break
            drift = abs(left.middle - right.middle)
            if drift <= 460 and key == normalized(right):
                cost = abs(left.middle - cut) + 2 * drift
                if anchor is None or cost < anchor[0]:
                    anchor = (cost, a, b)
    if anchor:
        _, a, b = anchor
        return old[:a] + fresh[b:]
    return [w for w in old if w.middle < cut] + [w for w in fresh if w.middle >= cut]


def _spaced(left: str, right: str) -> bool:
    """Chinese and Japanese are written without spaces, also next to Latin letters."""
    if re.match(r"[,.:!?…%)\]。，、？！：；）」』؟،؛]", right):
        return False
    def dense(c):
        return "\u3000" <= c <= "\u30ff" or "\u3400" <= c <= "\u9fff" or "\uff00" <= c <= "\uffef"
    def hangul(c):
        return "\uac00" <= c <= "\ud7a3"
    a, b = left[-1:], right[:1]
    return not (dense(a) and not hangul(b) or dense(b) and not hangul(a))


def rows(words: list[Word], pending_from: int | None = None) -> list[dict]:
    grouped = []
    for word in words:
        item = grouped[-1] if grouped else None
        if (item is None or item["speaker"] != word.speaker
                or word.start - item["end"] >= 1200
                or word.end - item["start"] > 16000
                or (word.start - item["start"] > 3800 and item["text"].endswith((".", "?", "!", "…", "。", "？", "！", "؟")))):
            grouped.append(dict(start=word.start, end=word.end, speaker=word.speaker,
                                text=word.text.strip(), overlap=word.overlap))
        else:
            text = word.text.strip()
            item["text"] += (" " if _spaced(item["text"], text) else "") + text
            item["end"] = max(item["end"], word.end)
            item["overlap"] |= word.overlap
    for item in grouped:
        item["pending"] = pending_from is not None and item["end"] > pending_from
    return grouped


class Transcript:
    def __init__(self, limit: int = 0):
        self.tracker = SpeakerTracker(limit)
        self.words: list[Word] = []

    def update(self, window: Window, start: int, end: int, final: bool = False) -> list[dict]:
        cut = max(start, self.tracker.last_end - 5500)
        turns = self.tracker.resolve(window, start, end, final or window.whole)
        if window.whole and not final:
            # Later speech also shows better who said the earlier words.
            self.words = align(splice(self.words, window.words, cut), turns, window.simultaneous)
        else:
            fresh = align(window.words, turns, window.simultaneous)
            self.words = fresh if final else splice(self.words, fresh, cut)
        return rows(self.words, None if final else end - 5500)
