"""Interrupt a synthetic recording in the disposable Safari fixture only."""
from pathlib import Path
import subprocess
import tempfile
import time

from .speech import CASES, SAFARI, receipt, require, run
from .speech_hosts import SafariField, select_keyboard


def interrupt(host, action):
    phone = host.phone
    require(isinstance(host, SafariField) and action in ("dismiss", "home", "discard"), "wrong_fixture")
    with tempfile.TemporaryDirectory() as folder:
        sound = str(Path(folder) / "interrupted.aiff")
        run("say", "-v", "Samantha", "-r", "145", "-o", sound, CASES["long"][1])
        before = receipt()
        require(before.get("phase") == "idle" and not before.get("hasTranscript", True), "pending_result")
        host.assert_blank()
        phone.check_keyboard()
        done = phone.one("Done") if action == "dismiss" else None
        phone.front(SAFARI)
        started = time.time()
        phone.tap(207, 663)
        try:
            while not phone.listening():
                require(time.time() - started < 6, "mic_did_not_start")
                time.sleep(.15)
            if action == "discard":
                require(phone.named("Discard"), "discard_missing")
            with subprocess.Popen(["afplay", sound]) as player:
                try:
                    time.sleep(.8)
                    if action == "dismiss":
                        phone.click(done)
                    elif action == "discard":
                        phone.tap(207, 794)
                    else:
                        phone.call("/wda/pressButton", {"name": "home"})
                    require(player.poll() is None, "playback_ended_before_interrupt")
                finally:
                    if player.poll() is None:
                        player.terminate()
            if action == "home":
                time.sleep(.8)
                require(phone.call("/wda/activeAppInfo")["bundleId"] != SAFARI, "still_active")
                time.sleep(2)
                # XCUIApplication can wait ~30s for an idle app after resuming.
                # This is separate from the recording and transcription deadlines.
                phone.call("/wda/apps/activate", {"bundleId": SAFARI}, timeout=45)
            time.sleep(2.5)
            host.verify()
            require(not phone.listening(), "mic_still_active")
            focus, edits, lengths = host.counts()
            if action == "dismiss":
                require(focus == "none" and not phone.named("foil-keyboard-status"), "still_focused")
            require(edits == 0 and lengths == [0, 0, 0], "unexpected_edit")
            if focus == "none":
                host.focus()
            host.assert_blank()
            select_keyboard(phone, SAFARI)
            phone.check_keyboard()
            after = receipt()
            idle = after.get("phase") == "idle" and not after.get("hasTranscript", True)
            unchanged = after.get("updatedAt") == before.get("updatedAt")
            return dict(case=action, host=host.name, passed=bool(idle and unchanged),
                        inputEvents=edits, idle=idle, unchangedReceipt=unchanged,
                        interruptedAt=started, checkedAt=time.time(), readyAfter=True)
        finally:
            phone.front(SAFARI)
            if phone.listening() and phone.named("Discard"):
                phone.tap(207, 794)
