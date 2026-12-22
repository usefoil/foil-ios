"""App-specific safeguards for disposable physical test fields."""
from __future__ import annotations

import re
import time
from urllib.error import HTTPError

from .speech import SAFARI, NOTES, REMINDERS, require, require_mac_session, session_status


class SafariField:
    bundle = SAFARI

    def __init__(self, phone, index=0):
        self.phone, self.index = phone, index
        self.name = ["safari-line", "safari-paragraph", "safari-password"][index]
        self.label = ["Foil line", "Foil paragraph", "Foil password"][index]

    def verify(self):
        self.phone.front(self.bundle)
        require(self.phone.named("Foil speech check") and self.phone.named("Clear test"), "wrong_fixture")

    def counts(self):
        labels = self.phone.find("type == 'XCUIElementTypeStaticText' AND label BEGINSWITH 'Field '")
        require(len(labels) == 1, "fixture_counter_missing")
        m = re.fullmatch(r"Field (none|\d) edits (\d+) lengths (\d+) (\d+) (\d+)",
                         self.phone.attr(labels[0], "label"))
        require(m, "fixture_counter_invalid")
        return m[1], int(m[2]), [int(n) for n in m.groups()[2:]]

    def focus(self):
        self.verify()
        r = self.phone.rect(self.phone.one(self.label))
        self.phone.tap(r["x"]+50, r["y"]+18)
        time.sleep(.9)

    def assert_blank(self):
        self.verify()
        require(self.counts() == (str(self.index), 0, [0, 0, 0]), "not_focused_or_not_empty")

    def read(self):
        return self.phone.attr(self.phone.one(self.label), "value") or ""

    def check_result(self, result):
        focus, edits, sizes = self.counts()
        lengths = [0, 0, 0]
        lengths[self.index] = result["characters"]
        result["inputEvents"] = edits
        result["passed"] &= focus == str(self.index) and edits == 1 and sizes == lengths

    def reset(self):
        self.verify()
        r = self.phone.rect(self.phone.one("Clear test"))
        self.phone.tap(r["x"]+20, r["y"]+15)
        time.sleep(.25)
        focus, edits, lengths = self.counts()
        require(edits == 0 and lengths == [0, 0, 0], "fixture_clear_failed")
        if focus == "none":
            # Safari sometimes blurs after the first clear following Done.
            # Reopen only our own empty field, never override a different focus.
            self.focus()
            self.assert_blank()
            select_keyboard(self.phone, self.bundle)
        else:
            require(focus == str(self.index), "fixture_focus_changed")

    def secure_check(self):
        require(self.index == 2, "wrong_field")
        before = self.counts()
        require(before[1:] == (0, [0, 0, 0]), "dirty_fixture")
        self.focus()
        self.assert_blank()
        present = (self.phone.named("foil-keyboard-status") or self.phone.named("Dictate to Mac")
                   or self.phone.named("foil-typing-hint"))
        secure = self.phone.find("type == 'XCUIElementTypeSecureTextField' AND label == 'Foil password'")
        return {"host": self.name, "case": "secure", "keyboardAbsent": not present,
                "passed": not present and len(secure) == 1 and self.counts() == ("2", 0, [0, 0, 0])}

    def close_tab(self):
        self.verify()
        if self.counts()[0] != "none":
            self.phone.click(self.phone.one("Done"))
            time.sleep(.6)
        self.verify()
        require(self.counts()[0] == "none", "keyboard_still_visible")
        tabs = self.phone.find("type == 'XCUIElementTypeButton' AND label CONTAINS[c] 'tab'")
        require(len(tabs) == 1, "missing_tab_button")
        r = self.phone.rect(tabs[0])
        self.phone.call("/wda/touchAndHold", {"x": r["x"] + r["width"]//2,
                                             "y": r["y"] + r["height"]//2, "duration": 1.1})
        time.sleep(.6)
        buttons = self.phone.find("label == 'Close Tab' OR label == 'Close This Tab'")
        require(len(buttons) == 1, "close_test_tab_manually")
        self.phone.click(buttons[0])
        time.sleep(.5)
        require(not self.phone.named("Foil speech check"), "tab_still_open")


def select_keyboard(phone, bundle):
    """Only called after validating a disposable focused input."""
    phone.front(bundle)
    if phone.named("foil-keyboard-status"):
        return
    require(phone.call("/window/size") == {"width": 414, "height": 896}, "unsupported_screen")
    phone.call("/wda/touchAndHold", {"x": 46, "y": 858, "duration": 1.2})
    time.sleep(.4)
    choices = [phone.rect(e) for e in phone.find("label CONTAINS 'Foil' AND visible == 1")]
    keys = [r for r in choices if r["y"] > 600 and r["height"] <= 80 and r["width"] > 170]
    require(keys and max(r["y"] for r in keys) - min(r["y"] for r in keys) < 40, "foil_unavailable")
    phone.front(bundle)
    phone.tap(121, keys[0]["y"] + keys[0]["height"]//2)
    time.sleep(1)


class FreshEditor:
    """Never type into a pre-existing editor. Hold the ID of the newly created field."""
    def __init__(self, phone):
        self.phone = phone
        self.field = None
        self.last = None

    def launch(self):
        self.phone.call("/wda/apps/launch", {"bundleId": self.bundle})
        time.sleep(.8)
        self.phone.front(self.bundle)

    def assert_blank(self):
        self.phone.front(self.bundle)
        require(self.field and not self.value(), "editor_not_empty")
        require(self.phone.attr(self.field, "visible") in (True, "true", "1"), "editor_not_visible")

    def value(self):
        value = self.phone.attr(self.field, "value") or ""
        return "" if value in self.placeholders else value

    def read(self):
        self.phone.front(self.bundle)
        self.last = self.value()
        return self.last

    def check_result(self, result):
        require(self.value() == self.last, "field_changed")

    def finish_discarded(self, before):
        # Never close a draft based solely on a playback timeout. Check the
        # same session discarded a new request and the original field is empty.
        self.phone.front(self.bundle)
        after = session_status()
        require_mac_session(after, time.time())
        require(after["session"] == before["session"] and after.get("request")
                and after.get("request") != before.get("request")
                and after.get("note") == "Recording discarded.", "discard_unverified")
        require(self.phone.ready(), "keyboard_not_ready")
        self.finish()

    def clear_verified(self):
        self.phone.front(self.bundle)
        require(self.last and self.last == self.value(), "field_changed_before_cleanup")
        try:
            self.phone.call(f"/element/{self.field}/clear", {})
        except HTTPError as error:
            # Reminders replaces the accessibility node on every edit, including clearing.
            if error.code != 404:
                raise
        time.sleep(.3)
        self.locate_blank()
        self.assert_blank()
        self.last = None


class Reminder(FreshEditor):
    name, bundle = "reminders", REMINDERS
    placeholders = ("Title", "New Reminder")
    empty = ("type == 'XCUIElementTypeTextField' AND "
             "(value == nil OR value == '' OR value == 'Title' OR value == 'New Reminder')")

    def prepare(self):
        self.launch()
        buttons = self.phone.find("type == 'XCUIElementTypeButton' AND label == 'New Reminder' AND visible == 1")
        require(len(buttons) == 1 and not self.phone.named("Quick Entry Title Field"), "not_new_reminder")
        require(not self.phone.find(self.empty), "existing_empty_reminder")
        self.phone.click(buttons[0])
        time.sleep(1.5)
        self.attach_new()

    def attach_new(self):
        self.phone.front(self.bundle)
        self.locate_blank()
        self.assert_blank()
        self.phone.click(self.field)
        time.sleep(.5)
        select_keyboard(self.phone, self.bundle)

    def locate_blank(self):
        fields = self.phone.find(self.empty)
        quick = self.phone.named("Quick Entry Title Field")
        self.quick = len(quick) == 1 and quick[0] in fields
        require(self.quick or (len(fields) == 1 and not self.phone.named("New Reminder")), "unverified_reminder")
        self.field = quick[0] if self.quick else fields[0]
        self.anchor = self.phone.rect(self.field)

    def read(self):
        self.phone.front(self.bundle)
        if self.quick:
            self.field = self.phone.one("Quick Entry Title Field")
            return super().read()
        # Reacquire only the newly edited row in the same screen position.
        candidates = self.phone.find("type == 'XCUIElementTypeTextField' AND visible == 1")
        matches = []
        for field in candidates:
            pos = self.phone.rect(field)
            if all(abs(pos[key]-self.anchor[key]) <= 2 for key in ("x","y","width")):
                matches.append(field)
        require(len(matches) == 1, "reminder_row_changed")
        self.field = matches[0]
        return super().read()

    def finish(self):
        self.assert_blank()
        self.phone.click(self.phone.one("Cancel" if self.quick else "Back"))
        time.sleep(.8)
        if self.quick and self.phone.named("Discard Changes"):
            self.discard_empty()
        self.verify_closed()

    def discard_empty(self):
        self.phone.front(self.bundle)
        require(self.phone.one("Quick Entry Title Field") in self.phone.find(self.empty), "draft_not_empty")
        self.phone.click(self.phone.one("Discard Changes"))
        time.sleep(1)

    def verify_closed(self):
        for _ in range(5):
            self.phone.front(self.bundle)
            if not self.phone.named("Quick Entry Title Field") and self.phone.named("New Reminder"):
                return
            time.sleep(.4)
        require(False, "reminder_cleanup_unverified")


class Note(FreshEditor):
    name, bundle = "notes", NOTES
    placeholders = ()
    editor = "type == 'XCUIElementTypeTextView' AND visible == 1"
    new_note = "type == 'XCUIElementTypeButton' AND label == 'New note' AND visible == 1"

    def prepare(self):
        self.launch()
        buttons = self.phone.find(self.new_note)
        require(len(buttons) == 1 and not self.phone.named("Done"), "close_existing_editor_first")
        self.phone.click(buttons[0])
        deadline = time.monotonic() + 6
        while not self.phone.named("Done"):
            require(time.monotonic() < deadline, "new_note_not_editable")
            time.sleep(.3)
        self.locate_blank()
        self.assert_blank()
        select_keyboard(self.phone, self.bundle)

    def prepare_from_icon(self):
        # Explicit opt-in for a Home Screen that has the Notes icon. Never
        # attach to the editor that was visible before the quick action.
        self.phone.call("/wda/pressButton", {"name": "home"})
        time.sleep(1)
        self.phone.front("com.apple.springboard")
        icons = self.phone.find("type == 'XCUIElementTypeIcon' AND label == 'Notes' AND visible == 1")
        require(len(icons) == 1, "notes_icon_not_visible")
        r = self.phone.rect(icons[0])
        self.phone.call("/wda/touchAndHold", {"x": r["x"] + r["width"] // 2, "y": r["y"] + 25,
                                              "duration": 1.1})
        time.sleep(.7)
        self.phone.front("com.apple.springboard")
        self.phone.click(self.phone.one("New Note"))
        time.sleep(1.5)
        self.locate_blank()
        self.assert_blank()
        select_keyboard(self.phone, self.bundle)

    def locate_blank(self):
        self.phone.front(self.bundle)
        fields = self.phone.find(self.editor)
        require(len(fields) == 1 and self.phone.named("Done") and not self.phone.find(self.new_note),
                "unverified_new_note")
        self.field = fields[0]

    def finish(self):
        self.assert_blank()
        self.phone.click(self.phone.one("Done"))
        time.sleep(1)
        self.phone.front(self.bundle)
        require(self.phone.find(self.new_note) and not self.phone.named("Done"), "note_cleanup_unverified")
        if self.phone.find(self.editor):
            self.assert_blank()
            self.leave_empty_note()

    def leave_empty_note(self):
        # The back button may be labeled with the current folder's title.
        buttons = self.phone.find("type == 'XCUIElementTypeButton' AND visible == 1 AND "
                                  "rect.x <= 55 AND rect.y <= 100 AND "
                                  "(name CONTAINS[c] 'back' OR label == 'Back')")
        require(len(buttons) == 1, "missing_notes_back")
        self.phone.click(buttons[0])
        time.sleep(1)
        self.phone.front(self.bundle)
        require(not self.phone.find(self.editor) and self.phone.find(self.new_note), "note_still_open")
