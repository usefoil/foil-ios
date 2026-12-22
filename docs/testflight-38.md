# Foil Dictation 0.1.0 (38) · Internal TestFlight

On December 21, 2026, the owner authorized `usesNonExemptEncryption=false` for 38. App Store Connect confirmed `IN_BETA_TESTING`. The existing internal groups had the same single tester. The manual group reflected the assignment first. Apple's automatic group took about ten minutes to show it. The separate individual assignment was rejected and unnecessary.

On iPhone-preview, the TestFlight Foil listing initially offered only 37. The Previous Builds list subsequently showed Install beside 0.1.0 (38). Confirming Install changed the device build number from 37 to 38. Open on the 38 row launched Foil. The saved Mac connected without scanning a new QR code, and the session remained off until started.

## What changed

The iPhone can deliver audio in 100 ms buffers. Averaging an entire buffer can hide syllables and leave the keyboard listening. Foil now estimates sound levels in windows of at most 20 ms and accounts for the final partial window. The app keeps the five-minute session and the option to tap again to finish.

In the [separate microphone comparison](evidence/keyboard-mic/pause-check-37.json), the final source detected all seven pauses on the same input where build 37 detected none. The comparison measured pause detection alone. The TestFlight trials below tested the whole path.

## Device results

All [five synthetic phrases](evidence/keyboard-mic/testflight-38.json) stopped automatically after a single tap. The Mac played ordinary synthetic speech with no level compression. Safari received a sentence, a two-word greeting and a 16-word two-sentence passage. Notes and Reminders each received the train sentence. Each field matched the expected words once after normalization. Each insertion had a fresh receipt, exactly one Mac transfer and one local Whisper transfer. The two Safari password checks excluded Foil.

Measured time from playback end to the phone insertion receipt ranged from 0.69 to 1.75 seconds. These times depend on clock alignment, speech playback and the test hardware. The harness closed its temporary tabs and cleared and closed its fresh note and reminder. After ending the microphone session, the two session files were absent and the temporary directory contained no Foil microphone clips.

## Package checks

- The source of the detector matched the SHA-256 recorded in the physical comparison. Regeneration changed only the build number in the Xcode project.
- The signed package passed the distribution checks for both targets. The negative check expecting build 37 failed. The app and extension Info.plists differed from 37 only in CFBundleVersion. Both privacy manifests, the privacy policy and the shortcut metadata matched build 37.
- The iOS simulator passed 97 Release and 98 Debug tests. All 19 physical harness unit checks passed. No Mac UI tests ran.
- Apple validation and upload succeeded on December 21, 2026. The local upload tool logged a missing resume file. Apple independently reported VALID for both the build and the import, and App Store Connect listed 0.1.0 (38) as VALID.
- IPA SHA-256 is `6aa6ac60f0ac7e5f35663622a95c5cd25113dbb2aff593efd18d0d428d912eb3`. Local build artifacts are ignored under `build/TestFlight38`.

See the [build 37 handoff](testflight-37.md) for pairing, tester instructions and external review prerequisites.
