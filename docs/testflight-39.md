# Foil Dictation 0.1.0 (39) · Internal TestFlight

Build 39 replaces the placeholder blue slash with the teal Foil waveform. The icon uses the Mac app’s 1024 px artwork. Transparent corners were filled with the existing teal background so iOS can apply its own mask. All 18 iPhone, iPad and App Store catalog entries have opaque artwork at the declared sizes.

## iPhone-preview

TestFlight displayed Update for build 39. Updating in place changed the device metadata from 38 to 39. TestFlight's Open button launched Foil with the saved Mac connected and the session off. The [icon shown on the phone](evidence/keyboard-mic/testflight-39-icon.png) matches the teal waveform. Both internal groups ultimately listed 38 and 39 and contained the same single tester. No local app installation was needed.

All [five synthetic speech trials](evidence/keyboard-mic/testflight-39.json) passed. After starting the five-minute microphone session, each trial used one keyboard tap and stopped automatically. The Mac played the standard synthetic voice with no added compression. Safari received a sentence, a two-word greeting and a two-sentence passage. Notes and Reminders each received a sentence. All expected words matched after normalization. Each trial produced a fresh insertion, one Wi-Fi transfer to Foil and one local Whisper transfer. Playback end to insertion ranged from 0.94 to 1.40 seconds. Both Safari secure-field checks excluded Foil.

The harness closed the test tabs and cleared and closed the disposable drafts. The mic session ended. Session files were absent and the iPhone app’s temporary directory contained zero Foil microphone clips. These tests cover synthetic speech in the named fields on this phone. They do not establish performance with real voices, longer natural pauses or other apps.

## Release checks

- Validation, upload, import and processing succeeded on December 21, 2026. Apple reported COMPLETE and VALID. With the owner’s approval, App Store Connect recorded `usesNonExemptEncryption=false`. The same existing internal group received 39. Internal state was `IN_BETA_TESTING` and external state was `READY_FOR_BETA_SUBMISSION`. No external submission or new tester.
- [Package verification](../scripts/check-testflight.py) passed. The [icon comparison](../scripts/check-app-icons.swift) decoded the iPhone and iPad icons from the exported app and matched both to the catalog. The old build 38 icon failed the same comparison.
- The compiled app and keyboard code sections matched between 38 and 39 and between each archive and its exported IPA. Each Info.plist changed only in build number. The privacy policy and manifests were unchanged.
- 97 Release and 98 Debug iOS simulator tests passed, plus 19 physical harness tests. No Mac UI tests ran.
- SHA-256 of the uploaded IPA is `9afb600bd99ae8b8047f7efa2f06dfc9bc4f8ea9eb6b9e710ea2aa4b57578ade`. Signed artifacts are local under `build/TestFlight39`.

See [build 38](testflight-38.md) for the pause detection change and [build 37](testflight-37.md) for pairing, tester instructions and external review prerequisites.
