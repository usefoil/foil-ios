"""Physical Foil dictation checks. Store numerical evidence only."""
from __future__ import annotations

import json
import plistlib
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from .common import HarnessError, http_json
from .speech_noise import mix, TAIL_SECONDS
from .constants import APP_GROUP_ID, HARNESS_SCRIPT, SWIFT_DATE_OFFSET, WDA_DESTINATION_ID, WDA_URL

CASES = {
    "train": (155, "The blue train arrives at seven."),
    "short": (150, "Good morning."),
    "list": (175, "Pack the green notebook for Monday."),
    "list-slow": (135, "Pack the green notebook for Monday."),
    "number": (150, "Room twenty four is on the second floor."),
    "fast": (210, "Please take the yellow umbrella when you leave the house."),
    "slow": (125, "We can meet in the garden after lunch."),
    "long": (165, "The library opens early on Saturday morning. Bring your card and a bag for the books."),
    "technical": (155, "Open the project in Xcode and run the tests."),
}
SAFARI = "com.apple.mobilesafari"
NOTES = "com.apple.mobilenotes"
REMINDERS = "com.apple.reminders"


def require(ok, reason):
    if not ok:
        raise HarnessError(reason)


def run(*args, timeout=20):
    return subprocess.run(args, capture_output=True, check=True, timeout=timeout, text=True).stdout


def preflight(*, audible=True):
    report = json.loads(run(sys.executable, str(HARNESS_SCRIPT), "preflight", "--strict", timeout=45))
    require(report["safeToTouchHostApps"], "device_preflight")
    require("passcodeRequired: false" in run("xcrun", "devicectl", "device", "info", "lockState",
                                           "-d", WDA_DESTINATION_ID), "device_locked")
    if audible:
        require(run("osascript", "-e", "output muted of (get volume settings)").strip() == "false",
                "speaker_muted")
        require(int(run("osascript", "-e", "output volume of (get volume settings)")) > 0, "zero_volume")
    require("LISTEN" in run("lsof", "-nP", "-a", "-c", "/^Foil$/", "-iTCP", "-sTCP:LISTEN"), "mac_offline")
    return report["classification"]


def normalized(text):
    # Preserve repeated words and order. Equate only defined numeric variants.
    tokens = re.findall(r"[a-z0-9]+", text.lower())
    return " ".join({"7": "seven", "24": "twenty four"}.get(t, t) for t in tokens)


def receipt():
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "report.plist"
        run("xcrun", "devicectl", "device", "copy", "from", "-d", WDA_DESTINATION_ID,
            "--domain-type", "appGroupDataContainer", "--domain-identifier", APP_GROUP_ID,
            "--source", f"Library/Preferences/{APP_GROUP_ID}.plist", "--destination", str(path))
        data = plistlib.loads(path.read_bytes())
    return json.loads(data["foil.keyboard.storageReport.v1"])


def classify(case, before, after, field):
    expected = normalized(CASES[case][1])
    actual = normalized(field)
    fresh = bool(after.get("consumedDictationID") and
                 after["consumedDictationID"] != before.get("consumedDictationID") and
                 after["updatedAt"] > before["updatedAt"])
    idle = after.get("canonicalWriteSucceeded") and after.get("canonicalVerificationPhase") == "idle" and (
        not after.get("canonicalVerificationHasTranscript", True))
    inserted = fresh and idle and after.get("operation") == "insert" and (
        after.get("consumedPhase") == "complete" and after.get("consumedHadInsertableTranscript") is True)
    count = after.get("insertedCharacterCount", 0) if inserted else 0
    once = bool(inserted and count > 0 and count == len(field.strip()))
    expected_words, actual_words = expected.split(), actual.split()
    differences = [i for i, word in enumerate(expected_words) if
                   i >= len(actual_words) or actual_words[i] != word]
    return {"freshInsert": bool(inserted), "idle": bool(idle), "characters": count,
            "differentWordIndices": differences, "wordCount": len(actual_words),
            "fieldLength": len(field.strip()), "lengthMatches": once,
            "wordMatch": actual == expected, "copies": actual.count(expected),
            "passed": bool(once and actual == expected)}


class Phone:
    def __init__(self, session=None, *, mac_session=False):
        self.mac_session = mac_session
        self.session = session or http_json("POST", WDA_URL + "/session", {"capabilities": {"alwaysMatch": {
            "platformName": "iOS", "automationName": "XCUITest", "waitForIdleTimeout": 0.15}}}, timeout=20
        )["value"]["sessionId"]

    def call(self, path, data=None, *, timeout=15):
        return http_json("POST" if data is not None else "GET", WDA_URL + "/session/" + self.session + path,
                         data, timeout=timeout)["value"]

    def close(self):
        http_json("DELETE", WDA_URL + "/session/" + self.session, timeout=15)

    def front(self, bundle):
        require(self.call("/wda/activeAppInfo")["bundleId"] == bundle, "unexpected_app")

    def find(self, predicate):
        rows = self.call("/elements", {"using": "predicate string", "value": predicate})
        return [x.get("ELEMENT") or x["element-6066-11e4-a52e-4f735466cecf"] for x in rows]

    def named(self, name):
        value = json.dumps(name)
        return self.find(f"name == {value} OR label == {value}")

    def one(self, name):
        els = self.named(name)
        require(len(els) == 1, "missing_or_ambiguous_control")
        return els[0]

    def attr(self, el, key):
        return self.call(f"/element/{el}/attribute/{key}")

    def rect(self, el):
        return self.call(f"/element/{el}/rect")

    def click(self, el):
        self.call(f"/element/{el}/click", {})

    def tap(self, x, y):
        self.call("/wda/tap", {"x": x, "y": y})

    def ready(self):
        return bool(self.find("name == 'foil-keyboard-status' AND label == 'Tap to dictate'"))

    def listening(self):
        return bool(self.find("name == 'foil-keyboard-status' AND label == 'Listening'"))

    def check_keyboard(self):
        require(self.call("/window/size") == {"width": 414, "height": 896}, "unsupported_screen")
        deadline = time.monotonic() + 8
        if self.mac_session:
            require(self.ready() and self.named("foil-keyboard-start") and not self.named("Dictate to Mac"),
                    "session_keyboard_unavailable")
            require_mac_session(session_status(), time.time())
            return
        while not (self.ready() and self.named("foil-use-session") and self.named("Dictate to Mac")):
            if time.monotonic() >= deadline:
                for label, reason in (("Full Access required", "full_access_required"),
                                      ("Start a session", "session_required"),
                                      ("Transcript ready", "pending_result")):
                    require(not self.named(label), reason)
                require(self.named("foil-keyboard-status"), "keyboard_not_selected")
                raise HarnessError("direct_keyboard_unavailable")
            time.sleep(.25)


def manual_recording(phone):
    return bool(phone.find("name == 'foil-keyboard-message' AND label == 'Tap again to finish'"))


def finish_manual(host):
    phone = host.phone
    host.assert_blank()
    phone.front(host.bundle)
    require(phone.listening() and manual_recording(phone), "manual_recording_changed")
    phone.tap(207, 663)


def play_case(host, case, voice="Samantha", *, noise_db=None):
    phone = host.phone
    rate, phrase = CASES[case]
    with tempfile.TemporaryDirectory() as folder:
        audio = str(Path(folder) / "test.aiff")
        # Open the speaker stream before the initial consonant. Waiting in
        # Python alone would leave the audio output idle until the first word.
        run("say", "-v", voice, "-r", str(rate), "-o", audio, "[[slnc 400]] " + phrase)
        if noise_db is not None:
            audio = mix(audio, noise_db)
        before = receipt()
        require(before.get("phase") == "idle" and not before.get("hasTranscript", True), "pending_result")
        host.assert_blank()
        phone.check_keyboard()
        if noise_db is not None:
            require(phone.named("Pause for 2s or tap to finish"), "noise_requires_short_pause")
        phone.front(host.bundle)
        started = time.monotonic()
        phone.tap(207, 663)  # Calibrated portrait iPhone 11 keyboard. WDA reports local coordinates.
        try:
            while not phone.listening():
                require(time.monotonic() - started < 5, "mic_did_not_start")
                time.sleep(.12)
            listening_at = time.time()
            manual = manual_recording(phone)
            speech = time.monotonic()
            run("afplay", audio)
            end = time.monotonic()
            playback_end = time.time()
            if manual:
                finish_manual(host)
            while not phone.ready():
                require(time.monotonic() - end < 16, "manual_stop_timeout" if manual else "no_automatic_finish")
                time.sleep(.2)
            done = time.monotonic()
            ready_at = time.time()
        except Exception:
            phone.front(host.bundle)
            if phone.listening() and phone.named("Discard"):
                phone.tap(207, 794)
            raise
        phone.front(host.bundle)
        field = host.read()
        # CFPreferences can flush the App Group plist several seconds after
        # the actual edit. Never credit an earlier insertion of the same length.
        after = receipt()
        polls = 1
        while field and not classify(case, before, after, field)["freshInsert"] and polls < 10:
            time.sleep(.6)
            after = receipt()
            polls += 1
        result = classify(case, before, after, field)
        result.update(host=host.name, case=case, voice=voice, source="mac-speaker", receiptReads=polls,
                      requestedLeadInMs=400, manualTap=manual, listeningAt=listening_at, readyAt=ready_at,
                      startObservedMs=round((speech-started)*1000),
                      readyObservedMs=round((done-end)*1000))
        if result["freshInsert"]:
            result["phoneInsertionTime"] = round(after["updatedAt"] + SWIFT_DATE_OFFSET, 3)
            result["playbackEndToInsertMs"] = round((result["phoneInsertionTime"] - playback_end) * 1000)
        if noise_db is not None:
            result.update(pinkNoiseSNRdB=noise_db, noiseTailSeconds=TAIL_SECONDS)
            if result["freshInsert"]:
                result["phraseEndToInsertMs"] = result["playbackEndToInsertMs"] + TAIL_SECONDS*1000
                result["insertedDuringNoise"] = result["playbackEndToInsertMs"] < 0
                result["passed"] &= result["insertedDuringNoise"]
        host.check_result(result)
        return result


def session_status():
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "status.json"
        run("xcrun", "devicectl", "device", "copy", "from", "-d", WDA_DESTINATION_ID,
            "--domain-type", "appGroupDataContainer", "--domain-identifier", APP_GROUP_ID,
            "--source", "Library/mic-status", "--destination", str(path))
        return json.loads(path.read_text())


def require_mac_session(status, now):
    stamp = now - SWIFT_DATE_OFFSET
    require(status.get("usesMac") is True and status.get("usesGroq") is False
            and status.get("phase") == "ready"
            and (status.get("stopAfterPause") is True
                 or (status.get("stopAfterPause") is False and status.get("pause") == 0))
            and 0 <= stamp - status["heartbeat"] < 3 and status["expires"] > stamp + 15,
            "live_mac_session_required")


def discard_only(host):
    """Exercise the Release keyboard and cancel promptly without playing speech."""
    phone = host.phone
    require(phone.mac_session, "session_required")
    host.assert_blank()
    phone.check_keyboard()
    before = session_status()
    require_mac_session(before, time.time())
    phone.front(host.bundle)
    started = time.time()
    phone.tap(207, 663)
    deadline = time.monotonic() + 4
    while not phone.listening():
        require(time.monotonic() < deadline, "mic_did_not_start")
        time.sleep(.08)
    phone.tap(207, 794)
    time.sleep(.7)
    phone.front(host.bundle)
    after = session_status()
    require_mac_session(after, time.time())
    require(after["session"] == before["session"] and after.get("request")
            and after.get("request") != before.get("request")
            and after.get("note") == "Recording discarded.", "discard_unverified")
    require(phone.ready(), "keyboard_not_ready")
    host.assert_blank()
    return dict(case="silent-discard", host=host.name, passed=True, listening=True, discarded=True,
                unchangedField=True, readyAfter=True, interruptedAt=started, checkedAt=time.time())
