#!/usr/bin/env python3
"""Run one sequential, local, audible dictation matrix on iPhone-preview."""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from ios_physical_harness.constants import WDA_DESTINATION_ID
from ios_physical_harness.speech import CASES, Phone, HarnessError, discard_only, play_case, preflight, run, session_status
from ios_physical_harness.speech_hosts import SafariField, Reminder, Note, select_keyboard
from ios_physical_harness.speech_fixture import fixture
from ios_physical_harness.speech_mac import correlate
from ios_physical_harness.speech_interrupt import interrupt


def silent_checks(phone, rows):
    with fixture(phone):
        for index in (0, 1):
            host = SafariField(phone, index)
            host.focus()
            host.assert_blank()
            select_keyboard(phone, host.bundle)
            rows.append(discard_only(host))
            print(host.name, "discard confirmed", flush=True)
        rows.append(SafariField(phone, 2).secure_check())


def safari(phone, rows, cases, noise, interruptions, recovery_case):
    with fixture(phone):
        if interruptions:
            host = SafariField(phone)
            host.focus()
            host.assert_blank()
            select_keyboard(phone, host.bundle)
            for action in interruptions:
                trial = interrupt(host, action)
                rows.append(trial)
                if not trial["passed"]:
                    raise HarnessError("interruption_changed_storage")
                print(action, "resumed", flush=True)
                recovery = play_case(host, recovery_case)
                recovery["afterInterrupt"] = action
                rows.append(recovery)
                host.reset()
                recovery["cleaned"] = True
            if not noise:
                return
        # Exercise both field types in short runs within a five-minute session.
        split = min(4, (len(cases) + 1) // 2) if phone.mac_session else 4
        for index, group in enumerate((cases[:split], cases[split:])):
            if not group:
                continue
            host = SafariField(phone, index)
            host.focus()
            host.assert_blank()
            select_keyboard(phone, host.bundle)
            for offset, case in enumerate(group):
                level = noise[(index*split + offset) % len(noise)] if noise else None
                result = play_case(host, case, noise_db=level)
                rows.append(result)
                host.reset()
                result["cleaned"] = True
                print(host.name, case, "matched" if result["wordMatch"] else "word mismatch",
                      "input events", result["inputEvents"], "during noise", result.get("insertedDuringNoise"),
                      "end to insert ms", result.get("phraseEndToInsertMs", result.get("playbackEndToInsertMs")),
                      flush=True)
        rows.append(SafariField(phone, 2).secure_check())


def editor(host, rows, case, *, from_icon=False):
    if from_icon:
        host.prepare_from_icon()
    else:
        host.prepare()
    if case is None:
        rows.append(discard_only(host))
        host.finish()
        rows[-1]["cleaned"] = True
        print(host.name, "discard confirmed", flush=True)
        return
    before = session_status() if host.phone.mac_session else None
    try:
        result = play_case(host, case)
    except HarnessError as error:
        if before and str(error) == "no_automatic_finish":
            host.finish_discarded(before)
            print(host.name, "timed out, blank draft closed", flush=True)
        raise
    rows.append(result)
    # Never clear a field that we cannot establish as our own fresh insertion.
    if result["freshInsert"] and result["lengthMatches"] and result["wordMatch"]:
        host.clear_verified()
    host.finish()
    result["cleaned"] = True
    print(host.name, case, "matched" if result["passed"] else "mismatch", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--hosts", nargs="+", choices=["safari", "reminders", "notes"], default=["safari"])
    parser.add_argument("--cases", nargs="+", choices=list(CASES), default=list(CASES),
                        help="Safari phrases, in playback order")
    parser.add_argument("--native-case", choices=list(CASES), help="Override the Notes and Reminders phrases")
    parser.add_argument("--noise", type=int, nargs="+", choices=[20, 10, 5],
                        help="Cycle digital speech-to-pink-noise ratios in dB in Safari")
    parser.add_argument("--interrupt", nargs="+", choices=["dismiss", "discard", "home"],
                        help="Safari interruption and recovery pairs. Replaces clean Safari cases")
    parser.add_argument("--recovery-case", choices=list(CASES), default="train",
                        help="Phrase to play after each interruption")
    parser.add_argument("--notes-from-icon", action="store_true",
                        help="Use New Note on the visible Notes Home Screen icon for silent checks")
    parser.add_argument("--session", action="store_true", help="Require an active Mac session in Foil")
    parser.add_argument("--discard-only", action="store_true",
                        help="Briefly start and discard in each field without playing any speech")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if (args.noise or args.interrupt) and "safari" not in args.hosts:
        parser.error("noise and interruption checks require Safari")
    if args.notes_from_icon and (not args.discard_only or "notes" not in args.hosts):
        parser.error("--notes-from-icon requires Notes and --discard-only")
    if args.session and args.interrupt:
        parser.error("--interrupt exercises the direct recorder only")
    if args.discard_only and (not args.session or args.noise or args.interrupt):
        parser.error("--discard-only requires --session and excludes audible options")
    rows = []
    report = {"schema": "foil.speech.v1", "results": rows}
    phone = None
    with args.output.open("x", encoding="utf8") as output:
        try:
            report["preflight"] = preflight(audible=not args.discard_only)
            report["mode"] = "discard" if args.discard_only else ("session" if args.session else "direct")
            apps = run("xcrun", "devicectl", "device", "info", "apps", "-d", WDA_DESTINATION_ID)
            report["build"] = next(line.split()[-1] for line in apps.splitlines()
                                   if "com.neonwatty.FoilIOS " in line)
            phone = Phone(mac_session=args.session)
            for host in args.hosts:
                if host == "safari" and args.discard_only:
                    silent_checks(phone, rows)
                elif host == "safari":
                    safari(phone, rows, args.cases, args.noise, args.interrupt, args.recovery_case)
                elif host == "reminders":
                    editor(Reminder(phone), rows, None if args.discard_only else args.native_case or "list")
                elif host == "notes":
                    editor(Note(phone), rows, None if args.discard_only else args.native_case or "train",
                           from_icon=args.notes_from_icon)
        except HarnessError as error:
            report["blocked"] = str(error) if str(error).isidentifier() else "harness_error"
        except Exception as error:
            report["blocked"] = type(error).__name__
        finally:
            if phone:
                try:
                    phone.close()
                except Exception:
                    report["sessionCleanupFailed"] = True
            try:
                correlate(rows)
            except Exception:
                report["correlationFailed"] = True
            report["passed"] = bool(rows) and all(row["passed"] for row in rows) and not any(
                report.get(key) for key in ("blocked", "sessionCleanupFailed", "correlationFailed"))
            json.dump(report, output, indent=2)
            output.write("\n")
    print("Passed" if report["passed"] else "Check receipt")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
