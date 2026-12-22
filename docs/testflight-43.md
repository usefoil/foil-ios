# Foil Dictation 0.1.0 (43) · Internal TestFlight

## Getting started

Install **Foil Dictation** from TestFlight on each phone. Open Foil once. If prompted, select **Enable one-tap dictation** to let the keyboard use the approved Mac pairing. Check the microphone permission and keyboard Full Access. In Notes, select Foil Keyboard, tap the mic, speak when **Listening** appears and pause. Keep the same field focused.

The opt-in is per device. Open **Setup & tools** and turn off **Dictate in place** to remove the keyboard’s pairing and use sessions. For a temporary session, tap **Use app** and switch to Foil within 20 seconds. Swipe back when the microphone is ready. Tap again to finish if a quiet phrase does not stop automatically.

## Distribution evidence

- On December 21, 2026 Apple validated and processed the signed IPA. The upload state was COMPLETE. Import and build status were VALID. Build audience was INTERNAL_ONLY. The owner approved recording false for usesNonExemptEncryption for 43. Both existing internal groups included 43. Internal status was IN_BETA_TESTING and external status was NOT_APPLICABLE. No external submission or new tester.
- SHA-256 of the uploaded IPA was `4b336e6a3d41ae40fc2feff4ab84d70b0ad23ae99833085bd8534e23aa172e89`. The package verifier checked signatures, versions, shared group, permissions, privacy manifests and policy, current recorder HTML, Foil icons and absence of the development launch link. The keyboard guard rejected both the old session-only 39 archive and the Local variant with the launch link.
- All 105 iOS tests passed in Release, Debug and Local. An additional Release upgrade regression passed with 106 tests total. Nine recorder tests and 19 offline physical harness tests passed. No Mac UI tests ran.

## iPhone-preview

TestFlight displayed 43. Install and the replacement confirmation changed device metadata from development-signed 42.2 to 43. Open in TestFlight launched the app, connected to the existing Mac and kept the authorized keyboard pairing. This was an upgrade from a phone with direct access previously enabled. The second phone and fresh installation were not tested.

- **Staying in place and inserting once.** In a disposable Safari field, tapping the mic started listening with Safari still active. The meter rose from 760 to 3,664 red side pixels and cleared to zero. After a pause, one edit matched the synthetic words after normalization. The four keyboard events and the Mac transcript event matched by request ID. The Mac reported 171 ms for that event, excluding pause detection.
- **Wrong field or duplicate insertion.** The harness refused to use an existing Notes editor. A separate New Note shortcut created a verified blank draft. A single tap produced one matching copy, one Wi-Fi transfer and one local Whisper transfer. Playback end to insertion took 1.4 seconds. The test draft was cleared and closed.
- **Session alternative.** Use app showed the manual switch prompt. Switching to Foil brought up Mic ready with no setup controls. The same low-volume phrase missed automatic stop on both the development rehearsal and 43. On 43 a second tap finished recording and produced the expected words in one edit. The microphone was turned off and the disposable field cleared and closed.

The checks used synthetic speech from the Mac speaker on private Wi-Fi. See [keyboard behavior and review considerations](app-store-keyboard.md). Internal distribution does not establish App Review acceptance.

## Quiet fallback follow-up

Build 43 can require a second tap to end a quiet session recording. The [phone checks](evidence/keyboard-mic/testflight-43.json) distinguish matched text from automatic stopping. The session detector now also recognizes several quiet peaks separated by dips. It still requires 1.5 seconds of trailing quiet. This change is confined to the app session recorder.

The new quiet-phrase test failed on the prior detector. All 108 Release tests passed after the change, including rejection of continuous quiet noise, rapid taps and widely separated bursts. With development-signed Release 42.3 on iPhone-preview, two repeats of the same fallback phrase stopped automatically and each matched in a single edit. Both sessions ended and the temporary Safari fields were cleared and closed. The development tests used synthetic speech and do not establish real-world accuracy.

The local 44 internal-only IPA passed package checks with SHA-256 `04d70e6f24e8f0968727a61d6eb9069368cce0d940f1a3ce91f767cc7c8276d6`. The 43 archive does not include this follow-up.

After the development checks, TestFlight reinstalled 43 over 42.3. The device reported 0.1.0 (43), Foil reconnected to the Mac and no session files or temporary microphone clips remained. Local exports are in `build/TestFlight43.6CChyl` and `build/TestFlight44.30GEll`.
