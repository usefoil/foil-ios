# Foil Dictation 0.1.0 (37) · TestFlight handoff

Distributed internally December 21, 2026. The corrected IPA processed successfully. App Store Connect reported **IN_BETA_TESTING** internally and **READY_FOR_BETA_SUBMISSION** externally. No external group, invitation or review submission was made.

## Internal distribution

- Both existing internal groups included build 37. They shared the same single tester. The automatic group received it at processing and the existing Foil Internal Testers group was assigned explicitly.
- With the owner's approval, App Store Connect recorded `usesNonExemptEncryption=false` for this build. Pairing uses system TLS with a pre-shared key. Bonjour discovery uses Apple CryptoKit HMAC and HTTPS uses URLSession. Review this again if encryption changes.
- On iPhone-preview the Foil Dictation listing showed version 0.1.0 and build 37. Install and the replacement confirmation changed the installed build from 36 to 37. Open in TestFlight brought Foil to the foreground. The device metadata flag `builtByDeveloper` stayed true across the replacement, so installation evidence relies on the TestFlight UI and observed build transition. No Xcode installation was performed.
- The saved Mac reconnected without another QR scan. The session stayed off until explicitly started. The privacy policy opened in Setup & tools, including recording retention and Groq information. The development-only direct microphone toggle was absent.

## On-device dictation

App Store Connect reported the internal tester as **INSTALLED**. The [sanitized test results](evidence/keyboard-mic/testflight-37.json) cover synthetic speech from the Mac speaker, five-minute microphone sessions and the saved local Mac pairing on iPhone-preview.

| Playback and stop method | Outcome |
| --- | --- |
| Standard voice, automatic | One Safari insert. Three timeouts across Safari, Notes and Reminders. All three recordings were discarded. |
| Standard voice, tap again to stop | All three apps inserted the expected words once. |
| More even voice level, automatic | Four of four passed across two Safari fields, Notes and Reminders. The test compressed the synthetic waveform without raising its peak or changing system volume. |

All eight successful insertions matched the expected words after normalization. Each had one Wi-Fi transfer and one local Whisper request. The three discarded trials had no matching transfers. The Safari password field excluded Foil. The temporary tabs and empty test drafts were closed. Foil showed the session was off. Both session files were absent from the App Group and there were zero Foil microphone clips in the app’s temporary directory. No real user speech or cloud route was tested.

**Known issue in 37.** Quiet speech can leave the keyboard listening. Tap the mic again to finish, or tap Discard. The phone trials show sensitivity to playback level. They do not establish the exact microphone level in the failed trials.

## Follow-up source changes after distribution

The first revision considered quieter syllables if the phrase includes at least 120 ms of stronger sound. It required 320 ms total sound and 1.5 seconds of quieter audio for this additional path.

The quiet-syllable test failed with the original detector. The first revision passed 95 Release and 96 Debug iOS simulator tests, including checks for isolated taps over low noise, interrupted bursts and pauses. In a separate offline comparison, nine synthetic phrases from the speech matrix were scaled to ten levels and divided into 480- and 2,205-sample buffers at 22,050 Hz. With 1.6 seconds of trailing quiet, the original code detected 118 of 180 endings and the revised code detected 123. No original success was lost and no phrase stopped early. The weakest signals still failed. These are deterministic detector checks, not a recognition accuracy estimate.

The harness now closes a timed-out native draft only after confirming a new discard in the same session and an empty original field. The Reminders timeout exercised this path. All 19 harness checks passed.

### Physical microphone comparison

A temporary app on iPhone-preview ran the build 37 logic and the first revision on the same live buffers. The Mac played synthetic speech at unchanged system volume. The app used Foil’s audio session settings and built-in microphone, saved no audio and performed no transcription. The phone delivered 100 ms buffers at 48 kHz. Averaging that much audio obscured short peaks. The updated detector measures levels in windows of at most 20 ms, retaining the final partial window and the existing pause thresholds.

| Same-input comparison | Build 37 logic | First revision | 20 ms windows |
| --- | --- | --- | --- |
| Initial reproduction | 0/5 | 0/5 | Not run |
| Experiment | 1/5 | 1/5 | 5/5 |
| Final Foil source | 0/7 | 2/7 | 7/7 |

The [timing receipt](evidence/keyboard-mic/pause-check-37.json) records the first detection per trial. Zero means no detection in 6.4 seconds. No detector fired in the two silent controls per round. The shorter windows produced no stops before synthetic playback ended. Playback elapsed time includes Mac speech startup. The phone's last buffer at or above 0.002 RMS is a level reference, not an independently labeled speech boundary.

The final detector source matched the temporary app byte for byte. A regression test using 100 ms buffers failed before the fix and passed afterward. The suite passed 97 Release and 98 Debug iOS simulator tests, including partial windows and interleaved audio. The helper was removed and Foil stayed on TestFlight 37. The new detector still needs an end-to-end keyboard test in a new build, including longer phrases and natural pauses.

## Before inviting external testers

- Supply a trusted installable Mac companion with **iPhone Dictation**, local Whisper setup steps and reviewer access to both platforms. The tested Mac build is 57.7. The public [1.16.2 release](https://github.com/usefoil/foil/releases/tag/v1.16.2) lacks the server and pairing UI. Its source tag has no matches for `WiFiDictationServer`, `iPhone Dictation` or `_foil-dict._tcp` under Foil. A short screen recording can supplement the working setup. QR invitations expire in two minutes. Never publish a live code.
- Publish and review the [in-app policy](../FoiliOS/FoilIOSApp/PrivacyPolicy.txt) at a public HTTPS address. Add the URL in App Store Connect. Confirm contact details, retention language and the [privacy disclosures](https://developer.apple.com/app-store/app-privacy-details/) for optional Groq processing, including [provider retention](https://console.groq.com/docs/your-data). Do not assume all routes are local. The policy URL was empty on the English app record.
- Enter a monitored feedback email, beta description, reviewer contact and review notes. The account returned no beta localization or review contact. Create an external group when appropriate and submit for [TestFlight App Review](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information). Verify the Mac download location and include it in the notes before submitting.

## Copy for App Store Connect

### Beta description

Dictate on your iPhone with speech recognition running on your Mac. Pair over Wi-Fi, start a five-minute microphone session in Foil, then tap the Foil Keyboard mic in an ordinary text field. A compatible Foil Mac beta with a running local Whisper model is required for local dictation.

### What to test

Try pairing, reconnecting and starting a session from the Foil icon. Dictate a short sentence in a blank note, a reminder draft and a Safari field. Pause and check that the words appear once. Check that Discard leaves the field unchanged and the mic turns off after five minutes. Please report the app, iOS version and steps. Omit private text, audio, keys and pairing codes.

### Review notes

Foil requires no account for local dictation. On a compatible Mac, start local Whisper and open Foil → iPhone Dictation → Pair iPhone. On iPhone, scan the QR code. Approve on Mac only if both numbers match. Allow local network and microphone access. Enable Foil Keyboard and Allow Full Access in Settings. Select Foil Keyboard in the practice field using the globe.

Start a five-minute session in Foil and return to a text field. Tap the mic, speak and pause. The containing app uses background audio so dictation works while another app is in front. The iOS microphone indicator remains visible. Foil discards idle audio between clips. End session switches the mic off early. A paired Mac receives finished clips over encrypted Wi-Fi. The keyboard uses Full Access to share commands and text with Foil. Without it, users can type and switch keyboards. The optional Groq route uses a separate user-supplied key. It is unnecessary for the Mac test.

## Validation evidence

The original IPA passed local checks and Apple validation but failed import with **90626 Invalid Siri Support**. Apple rejected “Mac” in the App Intent description. The replacement says “paired computer”. A regression check in the package verifier rejected the old IPA and passed the new one. The change was confined to description text in the generated App Intents metadata. Apple permits [reusing the build number after a failed upload](https://developer.apple.com/help/app-store-connect/reference/app-uploads/build-upload-statuses/).

The second delivery reported VALID for build and import, with no processing errors or warnings. App Store Connect confirmed COMPLETE for that upload and VALID for the resulting build. The failed upload remains visible in upload history.

## Local evidence

- Xcode 27.3 archived the Release app for iOS 17 and later. Xcode automatic provisioning resolved mismatched cached distribution profiles for both targets. App Store Connect export succeeded with automatic build renumbering disabled.
- [Package verification](../scripts/check-testflight.py) passed on the signed IPA, including both bundle IDs, version 0.1.0 and build 37, App Group and beta entitlements, icons, permissions, privacy resources, shortcuts and absence of the experimental keyboard recorder. Negative controls rejected the wrong version and the development-signed archive.
- 91 Release and 92 Debug iOS simulator tests passed, including new offline policy, permission declaration and transcription confirmation checks. 18 physical harness unit tests passed at packaging. No Mac UI tests or live cloud transcription ran.
- Uploaded IPA SHA-256 is `42e98d1a02feb9781b22cbdb863c7d47e99f1d06e5f39f019dd210d12d8641d1`. The exported IPA and archive are local, ignored artifacts. Keep the exact build inputs together before sharing a release. Both the iOS and Mac working trees include uncommitted source.

```bash
python3 -B scripts/check-testflight.py "build/TestFlight37/Foil iOS.ipa" --version 0.1.0 --build 37
```

The app and keyboard each include [required-reason API declarations](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest) for private and App Group preferences. The in-app policy and manifests in the IPA matched the sources. XcodeGen reproduced the project and plists unchanged. Xcode skipped App Intents extraction on the keyboard target, which has no App Intents dependency. The package check separately found the foreground shortcut in the containing app.

Generate the hosting copy with `python3 -B scripts/render-privacy.py > build/TestFlight37/privacy.html`. Its headings and paragraphs match the bundled policy.

See the [packaging runbook](ios-testflight-upload-runbook.md) for regeneration and separate validation and upload commands.
