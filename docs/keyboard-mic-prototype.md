# Keyboard mic prototype

For the current distribution flow see [Release setup and review checks](app-store-keyboard.md). The steps and evidence below describe earlier prototypes.

## Earlier setup

1. On the same private Wi-Fi, start local Whisper on the Mac. In iPhone Dictation enable **Allow iPhone connections**. Choose **Pair iPhone** only for a new device.
2. New iPhone installations start on the Mac guide. Existing explicit route choices are preserved. Use **Setup & tools → Use my Mac** to switch destinations and **Walk through Mac setup** to repeat the guide. Scan the QR code or use manual invitation entry, compare the six digits and approve on Mac. A saved Mac only needs a successful connection check.
3. Grant microphone access. Tap **Open Foil Settings → Keyboards** and turn on **Foil Keyboard** and **Allow Full Access**. Tap **Practice here**, hold the globe or smiley and select Foil Keyboard. Wait for a fresh check. Set **Stop after a 1.5-second pause** if desired. The preference persists. Tap **Start practice session**, tap the keyboard mic, speak and pause or tap stop.
4. Confirm the words in the field and tap **Finish setup** before switching to another app. Backgrounding during practice ends the session. Finishing keeps the remaining five-minute session active. **Practice later** skips the guide for this launch only. On later launches, tap the large mic, switch to a blank text field and dictate from Foil Keyboard. Retry and discard are explicit actions if a Mac transfer fails.
5. End the session in the app. Turning sharing off disconnects phones and keeps approvals. Use **Revoke** on the Mac to remove access for a phone. **Forget Mac** removes the credential from the iPhone’s device-only Keychain. A phase 2B pairing needs a new invitation. Phase 2E builds can rediscover address changes on networks that support Bonjour. Only the optional direct keyboard mode needs a shared Mac pairing.

The Mac route has no cloud fallback. The separate iPhone API key route can run a mic test with no upload or, with a saved Groq key and the Groq switch enabled, send stopped clips to Groq. Verify the destination label before starting.

## Dictate directly from the keyboard (phase 2F)

1. Once paired, allow microphone access, enable Foil Keyboard and Allow Full Access, then turn on **Setup & tools → Dictate in the keyboard**. The setting defaults to off. End any active Foil session.
2. In a normal text field, select Foil Keyboard and tap the mic. Wait for **Listening**, speak, then pause for 1.5 seconds or tap to stop. Keep the field focused. **Discard** cancels the request. If the insertion target changes, check **Insert latest**.
3. **Use Foil session** selects the previous flow for this keyboard appearance. Starting a session from the app also takes precedence. Turn off direct mode in Setup & tools to return to sessions permanently.

The keyboard counts down the final 30 seconds and finishes each direct clip at ten minutes. The visible microphone control runs in a local WebKit page. The page has no external dependencies, camera permission, or network destinations. Microphone permission and sharing consent are collected in Foil. The native extension reads a separate, device-only copy of the Mac pairing in the shared Keychain while unlocked. Disabling direct mode, switching away from the Mac route or forgetting the Mac clears that copy. No pairing data goes to the page.

The extension sends a completed audio clip from memory using the same authenticated local Wi-Fi transport as Foil. A failed direct transfer discards the audio. There is no automatic retry. Dismissing the keyboard cancels capture or an outstanding request. It cannot retract audio that has reached the Mac. The WebKit recording path is experimental. Recheck it on each iOS version before release.

### Phase 2F acceptance checks

The simulator suite passed 83 tests. Run `node --test scripts/test-keyboard-recorder.mjs` for four additional checks with simulated media devices. They cover permission denial, dismissal while starting or recording, silence and automatic stop. Debug and Release builds compiled.

On iPhone-preview a first permission-prompt experiment crashed because keyboard extensions cannot present the WebKit alert. The revised permission delegate checks the local main frame, audio permission and shared pairing. Live capture reached Listening and the fallback showed Start a session. Two temporary synthetic audio builds fed a known phrase to MediaRecorder, with the Foil app process stopped. One tap in an empty Safari field sent one request to the Mac and inserted a 28-character result matching the phrase after normalizing a spoken number. Both runs produced the same result. Signed build 29 restored the live microphone page, verified byte-for-byte against the source. No synthetic phrase is bundled. The session fallback appeared on demand, and direct mode returned when the field was reopened. Phone-speaker playback paused or produced no usable signal during the live trials. One attempt produced a nonmatching insertion, so these tests do not establish live speech accuracy.

## Start a five-minute session from another app in Debug

With Full Access, an approved Mac and microphone permission, tap **Start a session** on Foil Keyboard. The development build uses a native SwiftUI link to open Foil. Wait for **Keyboard ready**, return to the original app, then tap the mic to dictate. The first tap prepares a five-minute session. It never starts a clip or reserves the original text field.

The distribution build leaves the app switch to the user because of [App Review Guideline 4.4.1](https://developer.apple.com/app-store/review/guidelines/#extensions). Open Foil and tap **Start five-minute session**. The development link requires a matching, single-use request from the shared app group. Simply opening the keyboard or receiving a URL without the request cannot start this session.

On iPhone-preview with development build 22, tapping the inactive keyboard in an empty Safari test field opened Foil directly. The phone showed **Keyboard ready** and **Medium English**. Ending the session left the field empty, with no session files or temporary microphone clips. This test covered the handoff only. The release keyboard compiled with the manual switch. Its physical flow still needs verification.

The keyboard attempts automatic insertion only for its own completed request with an unchanged document and no observed text, selection or visibility change. Otherwise use Insert latest. A host can reject an insertion. iOS provides no confirmation that the host accepted it.

The app discards idle input. It saves a temporary AAC file only during a clip. Dismissing the keyboard during capture cancels the clip. Lost keyboard contact for over three seconds or an audio interruption cancels capture. The five-minute deadline prevents new recordings. A clip in progress can run up to ten minutes, with a 30-second countdown before the usual finish and transcription path. Force quitting can leave a temporary clip. The app removes abandoned keyboard recordings at next launch. Ending during upload cannot retract audio already sent.

Automatic stop measures audio level. It waits for at least 0.22 seconds of sound followed by 1.5 seconds of quiet. Noise can trigger it and quiet speech can miss the threshold. Tap stop manually if needed. The current Release Mac flow enables automatic stop.

## Evidence from this branch

- The iPhone 17 simulator suite passed 73 tests, including the keyboard controller with simulated Full Access, document changes, selection changes, dismissal, duplicate delivery, expired commands, microphone loss, AAC encoding with synthetic audio and a stub transcription response. The real controller produced the [ready](evidence/keyboard-mic/foil-mic-dictation.png) and [recording](evidence/keyboard-mic/foil-mic-recording.png) images under test. The [app screen](evidence/keyboard-mic/app.png) came from the simulator.
- A separate signed probe on iPhone-preview used the same audio input, session controller and mic view. A UI test started the session, pressed Home, waited ten seconds and reopened the probe. Six seconds into the background the probe sent a local start command, checked the recording state, sent a stop after about 1.8 seconds, and verified nonempty audio frames and deletion while still backgrounded. No provider was configured. The temporary app and test runner were removed. The existing Foil build 16 remained installed. Xcode warned that synchronous audio session activation on the main thread can stall the UI.

## Physical keyboard integration, December 19, 2026

The second test ran on iPhone-preview (iPhone 11, iOS 27.2.1). It used a separate signed Foil app and real keyboard extension, plus a dedicated second app with two initially empty UIKit fields. The host counted edits and hashed each field independently. We enabled Full Access for the test keyboard. The keyboard had to be selected before the first tap.

| Check | Observed result |
| --- | --- |
| Background recording, manual stop, fixed response | One edit in the first field. The second field stayed empty. |
| Prerecorded speech, manual stop, local Mac Whisper | The 28-character result matched the first field. One edit, none in the other field. |
| Same input, automatic stop | One mic tap. The pause detector stopped the clip. The Mac returned the expected phrase 5.63 seconds after the tap, including playback, pause, test polling and USB transfer. The first field and returned text shared SHA-256 prefix `c26d5847d2b2`. A second read still showed one edit. |
| Change focus while awaiting the Mac | Both fields stayed empty with zero edits. After refocusing the first and tapping Insert latest it matched the same hash with one edit. |
| Playback through the air | The phone reported output volume zero even on retry. Captured clips had very low levels. The Mac did not recognize the phrase and neither field changed. Live speech remains unverified. |

For the successful speech checks, the test supplied prerecorded synthetic PCM to the recorder at the audio tap before AAC encoding. The real keyboard, background session, pause detector, encoding, recognition and text insertion ran. A temporary USB file exchange used the Mac’s installed whisper.cpp base.en model. No cloud provider was called. This timing is a single test measurement.

Xcode rejected the account login for registering a separate App Group. The temporary build exchanged commands, status and results through its own shared Keychain group. The branch still uses the normal App Group files. The test adapter and USB transfer are outside the shipping app. The next check needs the normal signed App Group, a live speaker in a quiet room and a real Mac transport. Other host apps and long-running sessions remain unverified.

After the test we stopped the microphone, revoked the temporary keyboard’s Full Access, verified deletion of test data and removed both temporary apps. The test keyboard disappeared from Settings and the original Foil build 16 remained installed.

## Phase 2A and 2B Wi-Fi check, December 19, 2026

A separate signed Foil build with the keyboard and a two-field UIKit app ran on iPhone-preview. The Mac ran the app’s WiFiDictationServer with managed Whisper base.en. Both endpoints required Wi-Fi. USB controlled the UI, supplied the temporary setup code and staged prerecorded input for the designated fixture cases only. Each stopped clip and response traveled through the authenticated Wi-Fi connection. The listener reported five completed replies.

| Test | Evidence |
| --- | --- |
| Live mic, first attempt | Speaker playback reported zero output volume. A 100-character insertion did not match the target. |
| Live mic, user spoke the blue train phrase | The first field contained the expected 28 characters with SHA-256 prefix `c26d5847d2b2` and exactly one edit. The second field had zero edits. A second read confirmed no duplicate. This was before any fixture was staged. The precise tap sequence between the first and second replies was not observed. |
| Live repeat | The recording stopped and inserted 24 unrelated characters before the user confirmed where to speak. This is an early-stop failure. It does not measure accuracy on the second phrase. |
| Prerecorded input, change focus while listening | Both fields stayed empty. After returning to the first field and tapping Insert latest, it contained the matching hash and one edit. |
| Prerecorded input, one tap and pause | The first field matched the expected hash and had one edit on two reads. The second stayed empty. Approximately 4.9 seconds from tap to observation including speech, pause, recognition and test polling. |
| Stop Mac sharing with iPhone session armed | A staged clip produced no edits. The session ended. The app showed Mac unavailable and offered Retry on Mac and Discard clip. Discard returned to the start screen. |

Xcode rejected the signing login for a separate App Group. A temporary shared Keychain replaced the app-to-extension files for physical testing. The verified code was supplied by the harness to the real verification method. The normal app and extension built with Swift warnings as errors and passed signature verification with the same group.com.neonwatty.FoilIOS entitlement. The normal App Group and manual pairing UI have not yet run together on hardware. The isolated test apps were removed after revoking Full Access and confirming deletion of the test pairing, command, status and result. The installed Foil build 16 was unchanged.

The simulator suite checks the App Group path, refused microphone startup with a missing Mac, a failed dictation with a configured but forbidden cloud client, explicit discard, verified pairing persistence, manual insertion after a successful retry and launch-time cleanup. The pairing and retry unit test uses an injected response and the simulator Keychain. The Mac tests cover invalid pairing, incorrect TLS keys, oversized frames and disabled sharing when there is no managed model.


## Phase 2C device authorization

Both apps require the updated wire protocol. Only the containing iPhone app scans codes and receives its own approved credential. Neither a QR invitation nor a previous generation code works as a saved credential. The Mac resolves the active managed or built-in external local Whisper route on each request. Use the managed model unless you trust the service running at 127.0.0.1 port 8080.

The simulator suite verifies denial and invalid invitations preserve a previously approved Mac, and only a verified device credential gets saved. Mac loopback tests verify separate credentials, selective revocation, cancellation, restart and switching to the installed Whisper model. The phase 2B device evidence above predates this flow. Camera scanning and approval with a physical iPhone remain unverified.


## Phase 2D evidence

On the iPhone 11 simulator a clean install displayed the guide and QR action. The 79-test iOS simulator suite passed, including stale keyboard health, failed Mac health, legacy replies, cloud exclusion and practice verification. The test used synthetic audio input and an injected Mac response. The same request must produce a keyboard insertion receipt and matching practice field contents. A stale receipt, empty field, different words and duplicated text all failed verification. The transient comparison text is cleared on completion or session end. Signed build 19 and the keyboard both verified with the same App Group and the updated app launched on iPhone-preview. Live voice through the new guide remains a manual check.

## Phase 2E reconnection

On the Mac, opt into **Resume sharing when Foil opens** after approving a phone. Leave the iPhone app open on its main screen with the mic off. Restart Foil on the Mac. Check that the same Mac and active model return without scanning again. The app checks when foregrounded, then waits 5 seconds after a failed health check and 30 seconds after a successful one. Starting a session runs its own check. The keyboard sends no background probes. A failed upload stays pending for an explicit retry to its original pairing or discard.

The 80 simulator tests passed, including automatic recovery without clip replay and refusal to retry after forgetting a pairing. A temporary iPhone-preview diagnostic used the same wire file as build 21, a stale address and empty requests. After one initial lookup failure, it found the fixture Mac and recovered again after a listener restart on a different port. The second ready response took 4.618 seconds. No microphone, user transcript or production credentials were used. The standalone diagnostic was removed. The installed pair still needs a manual restart and dictation test.

## Direct keyboard setup in build 32

The [fresh simulator screen](evidence/keyboard-mic/setup-first-launch.png) opens on QR pairing. Microphone consent and sharing the Mac pairing with the keyboard require an explicit action. Full Access still needs iOS Settings. The practice field checks a new insertion receipt, cleared storage and matching field length. This confirms an edit without scoring speech recognition.

All 85 iOS simulator tests passed. On iPhone-preview the existing pairing opened directly on the connected Mac and practice field. Focusing the blank field showed a ready Foil keyboard, with no recording or session start. The Settings link and optional session were present. Opening the session screen and tapping Back restored the practice field. The signed Mac build 57.7 resumed sharing and sent a ready response to the approved phone. No Mac UI tests ran. A new physical QR approval, permission prompts and live dictation on these builds remain manual checks.
