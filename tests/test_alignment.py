from __future__ import annotations

import itertools
import random
import re
import unittest
from pathlib import Path
from types import SimpleNamespace as Obj

from engine.alignment import (
    UNKNOWN, SpeakerTracker, Transcript, Turn, Window, Word, align, dot, intervals, match,
    rows, simultaneous, splice, unheard, unit,
)
from engine.models import LANGUAGES, read_asr, unspaced


class AdapterTests(unittest.TestCase):
    def test_preserve_untimed_asr_segments(self):
        output = Obj(text="여기. 그리고요.", words=[Obj(t0_ms=50, t1_ms=550, text=" 여기. ")],
                     segments=[Obj(t0_ms=0, t1_ms=600, n_words=1, text="여기."),
                               Obj(t0_ms=600, t1_ms=1650, n_words=0, text="그리고요.")])
        words = read_asr(output, 17000, 1500)
        self.assertEqual(words[0], Word(17050, 17550, "여기."))
        self.assertEqual(words[1].end, 18500)
        self.assertEqual(words[1].text, "그리고요.")
        found = align(words, [Turn(17000, 19000, "s1")], [])
        self.assertEqual([w.speaker for w in found], ["s1", UNKNOWN])

    def test_no_alignment_no_speech_and_text_only(self):
        result = Obj(text="", words=[], segments=[])
        self.assertEqual(read_asr(result, 0, 5000), [])
        result.text = "한국어 발언입니다."
        self.assertEqual(read_asr(result, 0, 5000)[0].text, result.text)

    def test_recover_zero_length_word(self):
        result = Obj(text="네", words=[Obj(text="네", t0_ms=90, t1_ms=90)], segments=[])
        self.assertEqual(read_asr(result, 2000, 95), [Word(2090, 2091, "네")])


class LanguageTests(unittest.TestCase):
    def joined(self, *texts):
        return rows([Word(i * 100, i * 100 + 90, t, "s1") for i, t in enumerate(texts)])[0]["text"]

    def test_spaces_follow_the_writing_system(self):
        self.assertEqual(self.joined("今", "日", "の", "会", "議", "では", "、", "AI", "を", "使う", "。"), "今日の会議では、AIを使う。")
        self.assertEqual(self.joined("今天", "的", "会议", "，", "3", "点", "。"), "今天的会议，3点。")
        self.assertEqual(self.joined("오늘", "회의", "3", "시", "美", "대표"), "오늘 회의 3 시 美 대표")
        self.assertEqual(self.joined("Guten", "Tag", "!"), "Guten Tag!")
        self.assertEqual(self.joined("هل", "نبدأ", "؟"), "هل نبدأ؟")

    def test_unspaced_languages_are_recognized(self):
        self.assertEqual(unspaced("今日の会議です。"), "ja")
        self.assertEqual(unspaced("今天开会。"), "zh")
        for text in ("", "오늘 회의", "美 대표단이 도착했습니다", "Hello", "Σήμερα", "اليوم"):
            self.assertIsNone(unspaced(text))

    def test_speech_without_words_is_found(self):
        turns = [Turn(0, 2000, "a"), Turn(2100, 4500, "b"), Turn(6000, 6800, "a"), Turn(9000, 12000, "a")]
        words = [Word(100, 900, "안녕"), Word(1000, 1900, "하세요"), Word(10500, 11900, "네")]
        self.assertEqual(unheard(words, turns), [(1900, 4500), (9000, 10500)])
        self.assertEqual(unheard([], turns[:2]), [(0, 4500)])
        self.assertEqual(unheard(words, []), [])

    def test_app_offers_what_the_engine_accepts(self):
        source = Path(__file__).resolve().parents[1] / "mac/Language.swift"
        listed = re.search(r"codes = \[(.*?)\]", source.read_text()).group(1)
        self.assertEqual(tuple(re.findall(r"\w+", listed)), LANGUAGES)


class AlignmentTests(unittest.TestCase):
    def test_simultaneous_requires_two_distinct_speakers(self):
        turns = [Turn(0, 1000, "a"), Turn(200, 500, "a"), Turn(300, 750, "b"),
                 Turn(400, 620, "c"), Turn(1000, 1200, "c")]
        self.assertEqual(simultaneous(turns), [(300, 750)])

    def test_greatest_overlap_gap_and_unknown(self):
        turns = [Turn(0, 850, "A"), Turn(850, 1550, "B")]
        words = [Word(0, 250, "가"), Word(800, 1020, "나"), Word(1700, 1820, "다"),
                 Word(2200, 2500, "라")]
        got = align(words, turns, [(900, 940)])
        self.assertEqual([w.speaker for w in got], ["A", "B", "B", UNKNOWN])
        self.assertEqual([w.overlap for w in got], [False, True, False, False])

    def test_single_handoff_can_follow_punctuation_within_overlap(self):
        words = [Word(0, 620, "회의를"), Word(620, 1000, "마칩니다."),
                 Word(1000, 1150, "네,"), Word(1150, 1700, "감사합니다.")]
        got = align(words, [Turn(0, 680, "a"), Turn(680, 1700, "b")], [(640, 1050)])
        self.assertEqual([w.speaker for w in got], ["a", "a", "b", "b"])
        self.assertTrue(got[1].overlap)
        direct = align(words, [Turn(0, 680, "a"), Turn(680, 1700, "b")], [])
        self.assertEqual(direct[1].speaker, "b")
        mixed = align(words, [Turn(0, 680, "a"), Turn(680, 970, "b"), Turn(970, 1700, "c")], [(640, 1050)])
        self.assertEqual(mixed[1].speaker, "b")

    def test_grouping_punctuation_and_pending(self):
        words = [Word(200, 500, "네", "s1"), Word(500, 550, ",", "s1"),
                 Word(550, 800, "알겠습니다.", "s1"), Word(810, 950, "감사합니다.", "s2", True),
                 Word(2400, 2750, "다음은", "s2")]
        items = rows(words, 2300)
        self.assertEqual([r["text"] for r in items], ["네, 알겠습니다.", "감사합니다.", "다음은"])
        self.assertTrue(items[1]["overlap"])
        self.assertEqual([r["pending"] for r in items], [False, False, True])
        self.assertFalse(any(r["pending"] for r in rows(words)))

    def test_anchor_drift_no_duplicates_or_omissions(self):
        for drift in (-180, 180):
            old = [Word(3500, 3800, "일정은"), Word(4800, 5200, "내일"), Word(5700, 5900, "바뀔")]
            fresh = [Word(4800 + drift, 5200 + drift, "내일"), Word(5500, 6200, "확정됩니다.")]
            self.assertEqual([w.text for w in splice(old, fresh, 5000)],
                             ["일정은", "내일", "확정됩니다."])

    def test_join_respects_repeated_words(self):
        old = [Word(i * 400, i * 400 + 180, "네") for i in range(20)]
        new = [Word(i * 400 + 50, i * 400 + 230, "네.") for i in range(6, 25)]
        self.assertEqual(len(splice(old, new, 5100)), 25)

    def test_speaker_change_does_not_count_as_overlap(self):
        turns = [Turn(0, 200, "a"), Turn(200, 300, "b")]
        self.assertEqual(simultaneous(turns), [])
        self.assertEqual(intervals(turns, [Turn(50, 220, "s1")]), {("a", "s1"): 150, ("b", "s1"): 20})

    def test_voice_profiles_use_whole_recording_at_the_end(self):
        tracker = SpeakerTracker()
        tracker.resolve(Window([], [Turn(0, 3000, "x")], [], {"x": [2, 0]}), 0, 3000)
        self.assertEqual(tracker.profiles(), {"s1": dict(vector=[1, 0], ms=3000)})
        tracker.resolve(Window([], [Turn(0, 5000, "x")], [], {"x": [2, 0]}), 0, 5000)
        self.assertEqual(tracker.profiles()["s1"]["ms"], 5000)
        tracker.resolve(Window([], [Turn(0, 5000, "a"), Turn(5000, 6000, "b")], [],
                               {"a": [3, 4], "b": [0, 1]}), 0, 6000, final=True)
        self.assertEqual(tracker.profiles(), {"s1": dict(vector=[.6, .8], ms=5000),
                                              "s2": dict(vector=[0, 1], ms=1000)})

    def test_vectors(self):
        self.assertEqual(unit([0, 0, 0]), ())
        self.assertEqual(unit([float("nan")]), ())
        self.assertAlmostEqual(dot(unit([1, 2, 3]), unit([2, 4, 6])), 1)
        self.assertLess(dot((), ()), 0)

    def test_matching_global_optimum(self):
        self.assertEqual(match({("x", "s1"): .91, ("x", "s2"): .9, ("y", "s1"): .8}),
                         {"x": "s2", "y": "s1"})
        rng = random.Random(200)
        for n in range(1, 6):
            for _ in range(12):
                scores = {(i, j): rng.random() for i in range(n) for j in range(n) if rng.random() > .3}
                best = max(sum(scores.get((i, j), 0) for i, j in enumerate(order))
                           for order in itertools.permutations(range(n)))
                got = match(scores)
                self.assertEqual(len(set(got.values())), len(got))
                self.assertAlmostEqual(sum(scores[k] for k in got.items()), best)


class IdentityTests(unittest.TestCase):
    def test_cap_is_for_the_meeting_even_after_a_gap(self):
        tracker = SpeakerTracker(limit=2)
        for i, vector in enumerate(([1, 0, 0], [0, 1, 0], [0, 0, 1], [1, 0, 0])):
            start = i * 20000
            win = Window([], [Turn(start, start + 3000, "local")], [], {"local": vector})
            turns = tracker.resolve(win, start, start + 3000)
            self.assertEqual(turns[0].label, ["s1", "s2", UNKNOWN, "s1"][i])

    def test_live_split_does_not_take_a_place_in_the_final_result(self):
        a, other, b = [1, 0, 0], [.3, .954, 0], [0, 0, 1]
        transcript = Transcript(limit=2)
        def hear(turns, vectors, start, end, final=False):
            words = [Word(t.start + 100, t.start + 600, t.label) for t in turns]
            return transcript.update(Window(words, turns, [], vectors), start, end, final)
        hear([Turn(0, 3000, "x")], {"x": a}, 0, 3000)
        hear([Turn(4000, 6000, "y")], {"y": other}, 3000, 6000)
        live = hear([Turn(7000, 12000, "z")], {"z": b}, 6500, 12000)
        self.assertEqual(live[-1]["speaker"], "unknown")
        final = hear([Turn(0, 6000, "0"), Turn(7000, 12000, "1")], {"0": a, "1": b}, 0, 12000, True)
        self.assertEqual([row["speaker"] for row in final], ["s1", "s3"])

    def test_local_labels_swapped_without_embeddings(self):
        tracker = SpeakerTracker()
        first = Window([], [Turn(0, 2000, "0"), Turn(2000, 5000, "1")], [], {})
        second = Window([], [Turn(0, 2100, "1"), Turn(2100, 5900, "0")], [], {})
        a = tracker.resolve(first, 0, 5000)
        b = tracker.resolve(second, 0, 6000)
        self.assertEqual([t.label for t in a], [t.label for t in b])

    def test_returning_speaker_after_silence(self):
        tracker = SpeakerTracker()
        a = Window([], [Turn(0, 3000, "0")], [], {"0": [1, 0]})
        b = Window([], [Turn(5000, 8100, "0")], [], {"0": [0, 1]})
        c = Window([], [Turn(19500, 22000, "1")], [], {"1": [.95, .05]})
        self.assertEqual(tracker.resolve(a, 0, 3000)[0].label, "s1")
        self.assertEqual(tracker.resolve(b, 0, 8500)[0].label, "s2")
        tracker.resolve(Window([], [], [], {}), 8500, 19000)
        self.assertEqual(tracker.resolve(c, 11000, 22500)[0].label, "s1")

    def test_one_person_is_not_named_for_two_simultaneous_clusters(self):
        tracker = SpeakerTracker()
        a = Window([], [Turn(0, 2000, "a")], [], {"a": [1, 0]})
        tracker.resolve(a, 0, 3000)
        b = Window([], [Turn(0, 2000, "a"), Turn(3000, 4500, "b")], [], {"a": [1, .02], "b": [1, .05]})
        self.assertEqual([t.label for t in tracker.resolve(b, 0, 6000)], ["s1", "s2"])

    def test_later_speech_corrects_who_said_the_earlier_words(self):
        meeting = Transcript()
        words = [Word(i * 1000 + 100, i * 1000 + 600, f"w{i}") for i in range(30)]
        def hear(end, turns, vectors):
            start = max(0, end - 18000)
            heard = [w for w in words if start <= w.start < end]
            return meeting.update(Window(heard, turns, [], vectors, whole=True), start, end)
        hear(12000, [Turn(0, 12000, "0")], {"0": [1, 0]})
        self.assertEqual({w.speaker for w in meeting.words}, {"s1"})
        # Two people after all, also in the part before this window.
        hear(30000, [Turn(0, 8000, "0"), Turn(8000, 10000, "1"), Turn(10000, 30000, "0")], {"0": [1, 0], "1": [0, 1]})
        self.assertEqual([w.text for w in meeting.words], [w.text for w in words])
        self.assertEqual([w.text for w in meeting.words if w.speaker == "s2"], ["w8", "w9"])

    def test_a_voice_that_was_joined_for_a_moment_gets_its_number_back(self):
        tracker = SpeakerTracker()
        apart = [Turn(0, 5000, "0"), Turn(5000, 9000, "1")]
        vectors = {"0": [1, 0], "1": [0, 1]}
        tracker.resolve(Window([], apart, [], vectors), 0, 9000, True)
        tracker.resolve(Window([], [Turn(0, 12000, "0")], [], {"0": [1, .1]}), 0, 12000, True)
        self.assertEqual(set(tracker.profiles()), {"s1"})
        again = tracker.resolve(Window([], [Turn(0, 5000, "1"), Turn(5000, 9000, "0"), Turn(12000, 15000, "0")], [],
                                       {"1": [1, 0], "0": [0, 1]}), 0, 15000, True)
        self.assertEqual([t.label for t in again], ["s1", "s2", "s2"])

    def test_rolling_windows_and_global_reconciliation(self):
        transcript = Transcript()
        for end in range(3000, 120001, 3000):
            start = max(0, end - 18000)
            result = transcript.update(fixture(start, end, end // 3000), start, end)
            self.assertEqual(" ".join(r["text"] for r in result).split(),
                             [f"단어{i}" for i in range(end // 500)])
            for word in transcript.words:
                self.assertEqual(word.speaker, "s" + str((word.start // 3000) % 3 + 1))
        result = transcript.update(fixture(0, 120000, 1), 0, 120000, True)
        self.assertFalse(any(r["pending"] for r in result))
        self.assertEqual(len(transcript.words), 240)
        self.assertEqual(transcript.tracker.count, 3)
        self.assertEqual([r["speaker"] for r in result], ["s1", "s2", "s3"] * 13 + ["s1"])

    def test_hour_of_rotating_speakers(self):
        meeting = Transcript()
        for end in range(3000, 3600001, 3000):
            start = max(0, end - 18000)
            live = meeting.update(fixture(start, end, end // 3000), start, end)
            self.assertEqual(len(meeting.words), end // 500)
        expected = ["s1", "s2", "s3"] * 400
        self.assertEqual([row["speaker"] for row in live], expected)
        result = meeting.update(fixture(0, 3600000, 1), 0, 3600000, True)
        self.assertEqual([row["speaker"] for row in result], expected)
        self.assertEqual([w.text for w in meeting.words], [f"단어{i}" for i in range(7200)])


def fixture(start, end, shift):
    turns, words, vectors = [], [], {}
    for i in range(start // 3000, end // 3000):
        label = str((i + shift) % 3)
        turns.append(Turn(i * 3000, (i + 1) * 3000, label))
        vectors[label] = [int(j == i % 3) for j in range(3)]
        for j in range(i * 6, i * 6 + 6):
            words.append(Word(j * 500 + 50, j * 500 + 350, f"단어{j}"))
    return Window(words, turns, [], vectors)
