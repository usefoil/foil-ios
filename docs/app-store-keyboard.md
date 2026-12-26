# Foil Keyboard

## What to expect

1. Open **Settings → Keyboard setup** in Foil. Pair with the Mac on the same Wi-Fi. Scan the QR code or use **Pairing options**. Allow Local Network access and compare both numbers before approving. If the permission prompt interrupts the connection, tap **Retry pairing**. Foil keeps the invitation in memory for up to two minutes from the first attempt. The Mac can expire it sooner.
2. Choose **Enable one-tap dictation** in Foil. This grants Foil Keyboard access to the approved Mac pairing via the device-only Keychain. Grant microphone permission. A phone upgrading from the session-only version needs this one-time authorization. Existing direct-mode approvals carry forward if they still match the Mac.
3. Enable **Foil Keyboard** and **Allow Full Access** in iOS Settings if needed. Select Foil with the globe in a text field. Tap the mic, wait for **Listening**, speak, then tap again to finish. The visible WebKit control records only after a tap. Audio goes to the paired Mac. Keep the field focused until the text appears. Use **Discard** to cancel.
4. For a single session, tap **… → Use app** and switch to Foil within 20 seconds. If the direct mic is unavailable, tap the session mic and switch to Foil. When **Mic ready** appears, swipe right along the bottom edge to return. Tap the mic to record and tap again to finish. Foil discards input between recordings. Choose **Turn off mic** in Foil to stop early.
5. For regular session use, turn off **Setup & tools → Dictate in place**. This removes the keyboard’s copy of the pairing. Switch it back on to restore direct recording.

In build 49, tap **…** to switch between **Balanced** (default) and **Thumb-first**. Foil keeps your selection. Balanced centers the mic between Recents and Copy last. Thumb-first remembers your last side. Choose **… → Use left hand** to mirror it. Tap **Copy last** to copy on this iPhone or **Recents** to insert or copy one of the last five dictations. These results disappear when you dismiss Foil Keyboard. Switching to **ABC** inside Foil keeps them available.

The keyboard offers typing and the globe without Full Access, a network or an active session. iOS may substitute the system keyboard in secure fields, and apps can block extensions.

## History and recovery

History opens first. Tap a transcript for its full text or use the copy button beside it. Search checks text on this iPhone. Settings lets you keep transcripts for 1, 7 or 30 days (default) or until deleted. Clearing History leaves pending keyboard text and failed audio separate.

If a Mac request fails or a keyboard dismissal interrupts a finished upload, tap **Recover** above the tabs. Reconnect if needed, then choose **Retry transcription**. Only the original Mac pairing can receive it. A successful retry appears in History for manual copy and leaves the current keyboard field alone. If the transcript is already available, choose **Review** to copy it without resending audio.

**Keep failed recordings** is on by default. Turn it off for future failures. Clips expire after 24 hours and are removed when History next loads. Discard removes a clip immediately. An unfinished capture, an explicit discard or a missing approval cannot be recovered.

## Pause timing since build 46

In **Foil → Setup & tools → Stop after pause**, choose the pause length on each iPhone. It applies to Foil Keyboard and the five-minute session. Foil keeps the saved choice on each iPhone. If there is no saved choice, both modes use Manual. In automatic modes, speech restarts the wait and you can tap again to finish sooner.

| Setting | When a dictation finishes |
| --- | --- |
| Manual (default) | Tap again to finish, even after a long pause |
| Short | 2 seconds of quiet |
| Normal | 5 seconds of quiet |
| Long | 10 seconds of quiet |

Manual disables silence detection. In [build 48](testflight-48.md), both modes show a countdown for the final 30 seconds and finish automatically at ten minutes. Stay in the field while Foil transcribes. The five-minute session window limits when you can start a clip. A clip already underway gets its own ten minutes. Dismissing the keyboard, losing contact or tapping Discard still cancels capture.

In TestFlight 47, direct recordings finish at 60 seconds. The session discards an unfinished clip at 90 seconds or session expiry.

## Review decisions

[App Review 4.4.1](https://developer.apple.com/app-store/review/guidelines/#extensions) requires input and keyboard switching, independent functionality with restricted access, and limits launching other apps. The Release keyboard has native keys and never opens Foil. The user controls both app switches.

Apple’s [extension guide](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionOverview.html) documents restrictions on microphone access. [Full Access](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard) allows shared state and networking. The bundled WebKit recorder uses getUserMedia. Apple has not confirmed support for this use in a keyboard. Disclose the recorder, consent, failure behavior, data flow and session alternative in review notes. The launch link remains limited to Debug and Local. An internal build does not establish App Review acceptance.

[App Review 2.5.4 and 2.5.14](https://developer.apple.com/app-store/review/guidelines/#software-requirements) also matter for background audio, consent and recording indicators. Explain the time limit, system microphone indicator, listening state, discarded idle input, local destination and stop control in review notes. Apple must assess background use and the complete app. No submission or approval is implied.

## Historical session-only evidence on December 20, 2026

| Risk | Check and result |
| --- | --- |
| Development recorder ships by mistake | Ran `scripts/check-keyboard-release.sh "/path/to/Foil iOS.app"` on the normal signed device Release build. The app and extension signatures and App Group matched. The extension had typing and globe identifiers, no recorder resource, WebKit or audio framework, mic or network permission keys, or launch link markers. Debug retained the recorder and purpose string. |
| Keyboard unusable before Full Access | Fresh trial build 33 on iPhone-preview typed four expected letters into a blank practice field with Full Access off. Cleared the field before speech. |
| Pairing stalls on first Local Network prompt | Observed a failed first connection. Added a temporary retry. With trial build 34, paused the isolated listener until the request failed. Resumed the listener and tapped Retry without re-entering the invitation. Verified matching digits, one approval and a healthy connection. |
| A success label masks missing or duplicate text | After granting mic and Full Access, started a five-minute session, tapped the keyboard mic once and played synthetic speech from the Mac. Local Whisper Medium English completed one request. The practice field matched the expected words exactly once after normalization, and the insertion receipt appeared. Ended the session. |
| Trial changes the regular installation | Used a separate bundle, keyboard and temporary local listener. Cleared trial credentials, confirmed unpaired state, switched off Full Access and the trial keyboard, uninstalled the trial and verified the regular build 32 remained. Stopped the listener and phone automation. |

The isolated trial used a shared Keychain adapter for app–keyboard messages. The normal build uses App Group files. The physical test exercised manual invitation entry and Foil’s practice field. Phase 2I below covers the production App Group and fresh optical QR pairing. Check the signed archive again before distribution. No Mac UI tests ran.

## Phase 2I · Production identity on iPhone-preview

The development-signed Release builds used the normal bundle and App Group.
Build 35 kept the earlier saved Mac. The user scanned a new QR code from the
installed Mac app and approved it. The phone reported a successful authenticated
check. Build 36 retained the new pairing across an in-place update. The earlier
approval remains on the Mac. Revoke only the older entry once identified.

Hold the icon and choose **Start 5-Minute Mic**. This [Home Screen quick
action](https://developer.apple.com/documentation/uikit/add-home-screen-quick-actions)
worked with the app terminated and already running. The signed app also contains
a foreground [App Shortcut](https://developer.apple.com/documentation/appintents/appshortcutsprovider)
called **Start Five-Minute Mic Session**. Siri and Shortcuts invocation still
need a device check. Requests expire after ten seconds, stay in memory and are
canceled on backgrounding. The action requires prior setup, a local Mac, mic
permission, keyboard access and a successful connection check. It never starts
a dictation clip. The user switches back to the intended app.

[Device checks](evidence/keyboard-mic/phase-2i.json) covered Safari single-line
and multiline fields, an unsaved Reminders draft and two fresh Notes drafts.
The existing Notes editor stopped the first run. The Home Screen New Note
action supplied a clean field, then the harness repeated that path. Each mic
tap reached Listening. Discard left each field blank and the session ready.
Network logs contained health traffic and zero matching audio transfers. The
Safari password field excluded Foil. The Mac remained muted during that run. See the audible checks below.

The signed keyboard check passed. Simulator unit tests passed in Release (88)
and Debug (89). No Mac UI tests ran. This was an on-device Release test.
TestFlight delivery and App Review remain separate steps.

With Foil still backgrounded, both App Group command and status files were
present before expiry and absent 2.52 seconds after the deadline. Reopening
Foil normally showed a connected Mac and the start button. Both files stayed
absent. Manual End session also returned the app to idle.

### Audible checks on December 21, 2026

[Release build 36 receipts](evidence/keyboard-mic/phase-2i-audible.json) cover
the repeat runs on iPhone-preview. The Mac played synthetic speech through its
speakers. The phone captured each phrase after one keyboard tap and sent it
over Wi-Fi to local Whisper. Notes and Reminders each passed once. Safari
passed twice in a single-line field and twice in a multiline field. The password
field excluded Foil. Each spoken test matched the expected words after
normalization, with a fresh insertion receipt, matching field length and one
transfer each to Foil and Whisper. Safari also reported exactly one input event.
All test fields were cleared, the temporary tab closed and the session ended.

The first Safari trial timed out waiting for automatic stop. The harness
discarded it. The same phrase stopped automatically on retry and in the final
run. The cause remains unconfirmed. The app's pause threshold was unchanged.
An initial Notes check inserted the expected words but missed the harness's
two-second network window by about 52 ms. The harness now matches network
traffic to the observed duration of each trial and rejects overlapping trials.
The repeat run passed with those checks. These results cover synthetic speech
near a Mac speaker. They do not measure real-world speech accuracy.


## Phase 2K · Start from the keyboard

The signed Release keyboard writes a single expiring request to the App Group. The foreground app consumes that request once. The 20-second deadline starts at the keyboard tap and includes Mac verification. The app checks for a paired local destination, microphone access, keyboard access and outstanding work. A request never carries field identifiers or grants permission to record a clip. An ordinary launch without a fresh request stays idle. The keyboard keeps typing and switching available when the session ends.

For local development only, adding the Swift compilation condition `FOIL_LOCAL_HANDOFF` to both targets enables a SwiftUI Link. The app requires a matching one-use keyboard request and the same foreground checks. This variant excludes the direct WebKit recorder, keyboard credentials and transport when built in Release configuration. It must fail the distribution keyboard check. Do not distribute it. The user returns to the previous app. No host identity lookup or automatic return is attempted.

### Physical and simulator verification

On iPhone-preview, standard build 41 retained the existing Mac pairing and stayed idle on ordinary launch. Canceling on the keyboard and opening Foil left the mic off. A new tap in an empty Safari fixture followed by a user app switch armed the session without tapping Start in Foil. The session reported the Mac route, pause stopping and no clip request. Returning to Safari, tapping the mic and discarding produced a new discard receipt and zero field edits. The signed distribution keyboard check passed.

The development-signed local build 41.1 opened Foil directly from the Safari keyboard after installation and again with Foil running. The harness observed Ready after 2.764 and 2.649 seconds, including automation overhead. It switched back to Safari and refocused the field when necessary. No text was inserted by activation. A synthetic speaker trial reached Listening but timed out waiting for automatic stop. The harness discarded the clip. A separate explicit discard passed. End session cleared the launch, status and command files. The temporary folder contained zero mic clips. All temporary tabs were closed. Audible insertion on this build remains unverified.

The local variant failed the release check as intended because the keyboard contains a launch link. The signed extension had no WebKit or audio framework dependency. Simulator tests passed in Release (101), Debug (102) and Release with the local link (101). Coverage includes an expired session, cancellation, replay and mismatched URL rejection, the original request deadline, pending transcripts, typing and the active recording path. No Mac UI tests ran.


## In-place dictation and microphone feedback · December 21, 2026

Local build 42.1 enables the keyboard recorder and launch link for development. In **Setup & tools**, **Dictate in place** grants the keyboard access to the selected Mac pairing in the device-only Keychain. Switch it off to remove that access. With Full Access and a paired Mac, tap the keyboard mic, wait for **Listening**, speak, then tap again to finish. **Use app** switches to the session flow. If Foil opens, wait for **Mic ready**, swipe right along the bottom edge and tap the keyboard mic to speak. The app does not automate a return gesture.

The red bars reflect microphone input during recording. Reduce Motion changes the feedback to opacity only. The app and keyboard exchange a single coarse level with recording status. The activity log contains no meter values.

### Verification on iPhone-preview

- **False success or duplicate insertion.** In an empty Safari test field, the first synthetic phrase produced one insertion with different wording. After updating request logging, a second trial with “The blue train arrives at seven” stayed in Safari, stopped on a pause and matched all words after normalization. The fixture observed one edit, 32 characters and a new consumed request. Recording, send, receive and insertion on the phone matched the Mac’s transcript event by request ID. The Mac logged 162 ms for that event. This excludes speech and pause detection.
- **Unresponsive feedback.** On the second trial, red side-bar pixels measured 0 while idle, 760 while listening before speech, up to 4,040 during speech and 0 afterward. The stop control stayed the same size. Measurements used the blank Safari fixture only.
- **Fallback exposes settings or starts dictating by mistake.** Tapping **Use app** and the mic opened **Mic ready** with the Mac route and pause detection enabled. Setup, connection and practice controls were absent. Turning off the mic left zero edits, no remaining session files in the shared Library and no temporary mic clips in the app’s tmp directory. The test returned to Safari through automation. Both temporary tabs closed.
- **Accidental distribution.** The signed Release build passed the keyboard guard. The Local build failed it as expected on the mic usage key. Simulator suites passed in Local (104), Debug (104) and Release (103), plus nine recorder tests. No Mac UI tests ran. This verifies a development build on one phone in Safari. It does not establish Notes behavior, App Review acceptance or speech accuracy across environments.

## Local pause retest on iPhone-preview, December 22, 2026

Development-signed Release 45.3 was installed over 45.2. TestFlight was on 45 at the time. [Sanitized results](evidence/keyboard-mic/pause-retest.json) separate successful insertion from timing.

- **A click restarts the wait.** On the old fallback, a single 20 ms peak reset the clock. The new timer waits for 80 ms of activity, allowing brief gaps. It defers a stop while a possible syllable is in progress. The direct keyboard also timed out twice on 45.2. Its 50 ms meter now needs a second active frame to confirm a restart. The causes of the two physical timeouts were not measured directly.
- **Quiet speech gets cut off.** All three fallback detectors now use one timer. In deterministic tests, a softer second phrase spanning the deadline exposed an early stop in the previous code. All 115 iOS Release tests, 20 keyboard recorder tests and 19 offline harness checks passed after the changes.
- **Missing or duplicate text.** On 45.3, two direct and four session trials used Mac synthetic speech and local Mac transcription in disposable Safari fields. All six kept both phrases across 3 or 4.15 seconds, stopped automatically and inserted all 14 normalized words in one edit. Each matched one Mac send.
- **Delayed stop.** With Normal (5s), five inserts took 5.07–5.31 seconds after synthetic speech ended. One fallback run took 11.75 seconds. Its level meter showed additional sound 5.5 seconds after speech. Two repeats with the same 20 ms tone at 3.5 seconds took 5.08 and 5.07 seconds. The samples cannot establish what caused the longer wait. Sustained sound can still delay stopping. Timings include processing and use playback completion as the reference, adjusted for the tone and trailing gap.
- **Cleanup.** The test tabs closed. The shared state was idle with no transcript, active session files or temporary Foil mic clips. No Mac UI tests ran.
