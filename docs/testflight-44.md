# Foil Dictation 0.1.0 (44) · Internal TestFlight

Build 44 improves automatic stopping after quiet speech in the optional five-minute session. [Build 43](testflight-43.md) required another tap for the same test phrase in that mode. The visible one-tap keyboard mic remains the default after setup. See [setup and use](app-store-keyboard.md).

## Distribution

- On December 21, 2026, Apple validated the signed IPA. The upload completed, and import and processing were VALID. App Store Connect reported INTERNAL_ONLY, IN_BETA_TESTING internally, and NOT_APPLICABLE externally. Both existing internal groups included 44. No new invitations or external review.
- App Store Connect initially reported MISSING_EXPORT_COMPLIANCE. The owner authorized No for non-exempt encryption for this build. The API confirmed usesNonExemptEncryption was false after the update.
- SHA-256 of the uploaded IPA was `04d70e6f24e8f0968727a61d6eb9069368cce0d940f1a3ce91f767cc7c8276d6`. The local export is under `build/TestFlight44.30GEll`. Both executable code sections matched the signed archive. Compared with build 43, the app code section changed and keyboard code section remained identical. Package checks passed for signatures, shared group, permissions, privacy disclosures, recorder, app icons, fallback, keyboard switching and absence of the development launch link.
- The prior Release test run covered 108 tests, including quiet speech and rejection of steady noise and rapid taps. Nine recorder tests and 19 offline harness tests passed again. No Mac UI tests ran.

## iPhone-preview

The connected phone reported 43 before the update. TestFlight offered 44, then showed Open for 44. Device metadata confirmed 0.1.0 (44). Foil launched and reconnected to the saved Mac without another pairing or keyboard access prompt.

### Physical results

The [sanitized test receipt](evidence/keyboard-mic/testflight-44.json) separates automatic stopping from correct insertion. The phone heard synthetic speech from the Mac speaker over the air. The paired Mac processed the clips on the local network.

- **One-tap dictation.** Safari stayed in place, showed input feedback and received one edit. A new blank Notes draft received one matching copy 1.38 seconds after playback ended. Both stopped on a pause without a second tap. Each consumed request matched a single Mac transcript event. Notes also had one Wi-Fi and one local Whisper transfer.
- **Optional session.** Use app showed a manual switch prompt. After switching, Foil showed Mic ready and the local Mac route. Two Safari repetitions of the original phrase each needed a second tap to finish. Each produced one matching edit and one matching Mac request. The Mac output setting was 19% during testing, compared with 31% during the previous local checks. All sampled input levels were in the lowest bucket. This result does not reproduce the earlier playback conditions.
- **Additional check.** A leveled recording at the same system volume also needed a manual stop. The field had one matching edit. The first receipt check timed out. A later read showed a 32-character insertion timestamped nine seconds before the test report, 209 ms after the matching Mac event. The automated check remains marked as missing the fresh receipt in its polling window.
- **Cleanup.** The disposable note and temporary Safari fields were cleared and closed. Both sessions were turned off. Device checks found no session files in the shared Library or temporary mic clips in the app’s tmp directory. Build 44 remained installed. No user voice, second phone or external distribution was tested.
