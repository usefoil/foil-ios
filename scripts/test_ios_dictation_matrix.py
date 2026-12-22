"""Offline tests for the physical dictation evidence gates."""
import json
from pathlib import Path
import shutil
import tempfile
import unittest
import wave
from unittest.mock import Mock, patch

from ios_physical_harness.speech import classify, HarnessError, require_mac_session, SWIFT_DATE_OFFSET, discard_only, finish_manual
from ios_physical_harness.speech_hosts import SafariField, Note, Reminder
from ios_physical_harness.speech_mac import connections, correlate
from ios_physical_harness.speech_noise import RATE, TAIL_SECONDS, mix, rms, samples


class EvidenceTests(unittest.TestCase):
    sample = "The blue train arrives at 7."
    before = dict(updatedAt=1, consumedDictationID="old")
    after = dict(updatedAt=2, consumedDictationID="new", operation="insert", consumedPhase="complete",
                 canonicalWriteSucceeded=True, canonicalVerificationPhase="idle",
                 canonicalVerificationHasTranscript=False, consumedHadInsertableTranscript=True,
                 insertedCharacterCount=len(sample))

    def check(self, text=sample, **changes):
        return classify("train", self.before, dict(self.after, **changes), text)

    def test_requires_live_local_session(self):
        status = dict(phase="ready", usesMac=True, usesGroq=False, stopAfterPause=True,
                      heartbeat=99, expires=200)
        require_mac_session(status, SWIFT_DATE_OFFSET + 100)
        require_mac_session(dict(status, stopAfterPause=False, pause=0), SWIFT_DATE_OFFSET + 100)
        for change in [dict(usesGroq=True), dict(usesMac=False), dict(phase="recording"),
                       dict(heartbeat=95), dict(heartbeat=101), dict(expires=110), dict(stopAfterPause=False)]:
            with self.assertRaises(HarnessError):
                require_mac_session(dict(status, **change), SWIFT_DATE_OFFSET + 100)

    def test_manual_finish_only_taps_a_live_manual_recording_in_a_blank_field(self):
        host = Mock()
        host.assert_blank = Mock()
        phone = host.phone
        phone.listening.return_value = False
        with self.assertRaises(HarnessError):
            finish_manual(host)
        phone.listening.return_value = True
        phone.find.return_value = []
        with self.assertRaises(HarnessError):
            finish_manual(host)
        phone.find.return_value = ["manual_hint"]
        host.assert_blank.side_effect = HarnessError("changed")
        with self.assertRaises(HarnessError):
            finish_manual(host)
        phone.tap.assert_not_called()
        host.assert_blank.side_effect = None
        finish_manual(host)
        phone.front.assert_called_with(host.bundle)
        phone.tap.assert_called_once_with(207, 663)

    def test_discard_never_starts_direct_or_nonblank(self):
        host = Mock()
        host.phone.mac_session = False
        with self.assertRaises(HarnessError):
            discard_only(host)
        host.phone.mac_session = True
        host.assert_blank = Mock(side_effect=HarnessError("nonblank"))
        with self.assertRaises(HarnessError):
            discard_only(host)
        host.phone.tap.assert_not_called()

    def test_numeric_variant(self):
        self.assertTrue(self.check()["passed"])

    def test_stale_or_incomplete(self):
        for changes in [self.before, dict(updatedAt=1), dict(consumedDictationID="old"),
                        dict(operation="save"), dict(canonicalVerificationHasTranscript=True),
                        dict(canonicalWriteSucceeded=False), dict(insertedCharacterCount=1)]:
            self.assertFalse(self.check(**changes)["passed"])

    def test_wrong_or_duplicate_words(self):
        for field in ["", self.sample.replace("blue", "pink"), self.sample * 2]:
            self.assertFalse(self.check(field, insertedCharacterCount=len(field))["passed"])

    def test_word_diagnostics_contain_no_transcript(self):
        result = self.check(self.sample.replace("blue", "pink"))
        self.assertEqual(result["differentWordIndices"], [1])
        self.assertNotIn("pink", json.dumps(result))

    def test_wrong_field_or_duplicate_events(self):
        host = SafariField(None)
        size = len(self.sample)
        for counts in [("1", 1, [size, 0, 0]), ("0", 2, [size, 0, 0]), ("0", 1, [size, 1, 0])]:
            result = self.check()
            host.counts = lambda: counts
            host.check_result(result)
            self.assertFalse(result["passed"])

    def test_changed_draft_is_never_cleared(self):
        phone = Mock()
        host = Reminder(phone)
        host.last = self.sample
        phone.attr.return_value = "changed"
        with self.assertRaises(HarnessError):
            host.clear_verified()
        phone.call.assert_not_called()

    @patch("ios_physical_harness.speech_hosts.session_status")
    @patch("ios_physical_harness.speech_hosts.time.time", return_value=SWIFT_DATE_OFFSET + 100)
    def test_timeout_cleanup_requires_new_verified_discard(self, now, status):
        host = Note(Mock())
        host.finish = Mock()
        before = dict(session="a", request="old")
        after = dict(phase="ready", usesMac=True, usesGroq=False, stopAfterPause=True,
                     heartbeat=99, expires=200, session="a", request="new", note="Recording discarded.")
        for change in [dict(request="old"), dict(session="b"), dict(note=""), dict(phase="recording")]:
            status.return_value = dict(after, **change)
            with self.assertRaises(HarnessError):
                host.finish_discarded(before)
        host.finish.assert_not_called()
        status.return_value = after
        host.finish_discarded(before)
        host.finish.assert_called_once()

    def test_existing_note_editor_is_never_used(self):
        phone = Mock()
        phone.find.return_value = ["new"]
        phone.named.return_value = ["done"]
        note = Note(phone)
        note.launch = Mock()
        with self.assertRaises(HarnessError):
            note.prepare()
        phone.click.assert_not_called()

    def test_nonempty_reminder_is_never_discarded(self):
        phone = Mock()
        phone.find.return_value = []
        with self.assertRaises(HarnessError):
            Reminder(phone).discard_empty()
        phone.click.assert_not_called()

    def test_secure_field_rejects_foil(self):
        phone = Mock()
        phone.named.return_value = ["foil-keyboard-status"]
        phone.find.return_value = ["password"]
        field = SafariField(phone, 2)
        field.focus = Mock()
        field.verify = Mock()
        field.counts = lambda: ("2", 0, [0, 0, 0])
        self.assertFalse(field.secure_check()["passed"])
        phone.tap.assert_not_called()

    @patch("ios_physical_harness.speech_hosts.time.sleep")
    def test_blurred_fixture_is_refocused_only_if_empty(self, _):
        for counts, should_focus in [(("none", 0, [0, 0, 0]), True),
                                     (("none", 1, [0, 1, 0]), False),
                                     (("1", 0, [0, 0, 0]), False)]:
            phone = Mock()
            phone.rect.return_value = {"x": 10, "y": 10}
            field = SafariField(phone)
            field.verify = Mock()
            field.focus = Mock()
            field.counts = Mock(side_effect=[counts, ("0", 0, [0, 0, 0])])
            if should_focus:
                field.reset()
                field.focus.assert_called_once()
            else:
                with self.assertRaises(HarnessError):
                    field.reset()
                field.focus.assert_not_called()

    def test_health_check_and_wrong_port(self):
        lines = [json.dumps(dict(timestamp="2026-12-20 07:00:00.000001-0700", eventMessage=msg))
                 for msg in ["tls, server 802.11 bytes in/out: 123/111",
                             "interface: lo0 :4242 bytes in/out: 123/4567"]]
        self.assertEqual(list(connections(lines, "8080")), [])

    @patch("ios_physical_harness.speech_mac.run", side_effect=["127.0.0.1:8080", ""])
    @patch("ios_physical_harness.speech_mac.connections",
           return_value=[(30, "wifi"), (30, "whisper"), (60, "wifi"), (60, "whisper"), (60, "whisper")])
    def test_requires_one_pair_per_window(self, *_):
        rows = [dict(phoneInsertionTime=t, listeningAt=t-4, readyAt=t+1, passed=True) for t in [30, 45, 60]]
        correlate(rows)
        self.assertEqual([r["passed"] for r in rows], [True, False, False])

    @patch("ios_physical_harness.speech_mac.run", side_effect=["127.0.0.1:8080", ""])
    @patch("ios_physical_harness.speech_mac.connections",
           return_value=[(15, "wifi"), (30, "whisper"), (60, "wifi"), (60, "whisper")])
    def test_interrupted_clip_must_not_reach_either_service(self, *_):
        rows = [dict(interruptedAt=t, checkedAt=t+6, passed=True) for t in [10, 28, 45]]
        rows.append(dict(phoneInsertionTime=60, listeningAt=56, readyAt=61, passed=True))
        correlate(rows)
        self.assertEqual([r["passed"] for r in rows], [False, False, True, True])

    @patch("ios_physical_harness.speech_mac.run", side_effect=["127.0.0.1:8080", ""])
    @patch("ios_physical_harness.speech_mac.connections",
           return_value=[(23, "wifi"), (23, "whisper"), (36, "wifi"), (36, "whisper"),
                         (58, "wifi"), (58, "whisper")])
    def test_delayed_insert_requires_real_trial_and_fresh_receipt(self, *_):
        rows = [dict(listeningAt=t, readyAt=t+6, phoneInsertionTime=insert, passed=True)
                for t, insert in [(20, 25.05), (37, 42), (56, 54)]]
        correlate(rows)
        self.assertEqual([r["passed"] for r in rows], [True, False, False])

    @patch("ios_physical_harness.speech_mac.run", side_effect=["127.0.0.1:8080", ""])
    @patch("ios_physical_harness.speech_mac.connections", return_value=[(23, "wifi"), (23, "whisper")])
    def test_one_transfer_cannot_pass_two_trials(self, *_):
        row = dict(listeningAt=20, readyAt=26, phoneInsertionTime=24, passed=True)
        with self.assertRaises(HarnessError):
            correlate([row, row.copy()])

    @unittest.skipUnless(shutil.which("ffmpeg"), "ffmpeg required for noise tests")
    def test_noise_continues_after_speech_without_raising_peak(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "sample.wav"
            with wave.open(str(path), "wb") as wav:
                wav.setparams((1, 2, RATE, 0, "NONE", ""))
                wav.writeframes(b"\x00\x30\x00\xd0" * (RATE//2))
            original = samples("-i", str(path))
            mixed = samples("-i", mix(str(path), 10))
            self.assertEqual(len(mixed), RATE*(1+TAIL_SECONDS))
            self.assertLessEqual(max(map(abs, mixed)), max(map(abs, original)) + .0001)
            self.assertGreater(rms(mixed[RATE:]), .01)


if __name__ == "__main__":
    unittest.main()
