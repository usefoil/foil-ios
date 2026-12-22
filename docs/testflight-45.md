# Foil Dictation 0.1.0 (45) · Pause settings

**Setup & tools → Stop after pause** applies to the direct keyboard and the five-minute session on this iPhone. The default is Normal (5s). Choose Short (2s), Long (10s), or Manual. Tap again to finish early. Manual ignores silence and preserves the existing time limits. Direct recording finishes at 60 seconds. A session discards unfinished clips at 90 seconds or session expiry.

## Verification

- Build 44 missed the second phrase after a three-second pause. In [physical test results](evidence/keyboard-mic/pause-45.json) on iPhone-preview, 44.1 captured both phrases across three seconds on Normal and six seconds on Long. Manual held across 11.3 seconds and waited for another tap. Short finished automatically after a single phrase. Every setting was tested in each mode.
- Each trial used synthetic speech from the Mac speaker, an empty Safari test field and local Mac transcription. All eight setting checks each produced a single edit, a fresh insertion matching the expected normalized words and one Mac send with the same request ID. Playback-end to insertion includes transcription and device scheduling. It does not directly measure the silence threshold.
- After the picker label cleanup, 44.2 restored Normal (5s) using the on-device picker. Both early-stop checks completed in a single matching edit after a tap less than a second after playback ended. The two inserts took 1.82 and 1.92 seconds from playback end.
- The fallback now uses default iOS audio processing. Both modes passed with the Mac output at 19%. These checks cover the connected phone only, with synthetic speech. Human pauses, different audio routes and noisy rooms can change results.
- All 111 iOS Release tests, 17 direct recorder checks and 19 offline physical harness checks passed. The tests cover silence, steady noise, resumed speech, early finish and Manual. No Mac UI tests ran.

## Package

The export under `build/TestFlight45.stqIl3` is internal-only. SHA-256 of the uploaded IPA is `17dd952a056721692cc15d82d6262703ec4d9d597ee27c44a8c89bb91c8d6c75`. The package check verified the setting control, bundled HTML and duration input, absence of the development launch link, icon, privacy policy, app group and signing. Executable code sections in the IPA matched the archive. Apple validated the package, completed the upload and marked the build and import VALID. No external distribution or review request.

## Internal distribution

On December 21, 2026, the owner approved recording No for non-exempt encryption on build 45. App Store Connect confirmed `usesNonExemptEncryption=false`, `INTERNAL_ONLY`, `IN_BETA_TESTING` internally and `NOT_APPLICABLE` externally. Both existing internal groups included 45.

TestFlight offered 45 on iPhone-preview. Install and the replacement confirmation changed the installed build from development-signed 44.2 to 45. Open in TestFlight launched Foil with the existing Mac connected and no new pairing prompt.

## TestFlight on iPhone-preview

Each run used Normal (5s) and two synthetic phrases separated by three seconds in an empty Safari field. Both modes showed the five-second hint. The Mac recorded exactly one matching transcript send per run, taking 225–251 ms. The direct keyboard inserted all 14 words once, 5.15 seconds after playback ended.

The five-minute fallback session had mixed results across four runs.

- Two finished automatically with one correct 14-word edit each, after 10.54 seconds and about five seconds. The latter time is approximate because the level sampler polled for playback completion.
- One was still listening when the test tapped to finish. It inserted 14 words in one edit with one word different.
- On the last run the phone was still recording at 8.06 seconds after playback, with a sound level of 6 out of 12. The test timed out waiting for the keyboard to become ready. The phone logged a send 21.96 seconds after recording started and an insertion request at 22.92 seconds. The field result is unverified.

The delay was before the Mac request. The detector needs consecutive quiet input and sound can restart the wait. These samples do not identify the sound source or establish the cause of every delay. The five-second setting is a silence threshold. Tap again for an immediate finish if the room is noisy. Follow up on fallback timing with controlled noise and resumed speech before changing sensitivity.

The temporary fields were cleared and tabs closed. The phone returned to idle with no shared session files or temporary Foil microphone clips. Normal (5s) remains selected.
