# Foil Dictation 0.1.0 (46) · Manual by default

Tap the mic to start and tap again to finish. Manual disables silence detection in the direct keyboard and app session. Existing recording limits remain in effect. A direct clip finishes at 60 seconds. An unfinished session clip is discarded at 90 seconds or when the session ends.

**Setup & tools → Stop after pause** is saved per phone. An unset or invalid value falls back to Manual. Foil retains an explicit Manual, Short (2s), Normal (5s) or Long (10s) choice using the existing storage key. A phone that used the old default without storing it will now use Manual.

## Checks

- **An update resets a saved choice.** The Release simulator exercised a missing key and each stored value through the shared preference and session input. Each value reached the recorder and storage was unchanged. On iPhone-preview, the existing five-second choice remained in storage and in the picker after upgrading from local 45.3 to Release 46 and again after installing 46 from TestFlight.
- **The keyboard silently switches back to automatic.** Tests of the bundled recorder with a missing, invalid or zero duration held through silence until the second tap. Automatic modes still restart their timers on speech. All 117 iOS Release tests, 21 keyboard recorder tests and 19 offline harness tests passed. No Mac UI tests ran.
- **A long pause cuts a sentence in two.** [Physical test results](evidence/keyboard-mic/manual-46.json) use a blank Safari field, two Mac-generated phrases separated by 11 seconds, and local Mac transcription. The first locally signed keyboard run differed by one word. The repeat and the local fallback matched all 14 normalized words. The phone had a saved choice, so the missing-key path was tested in the simulator and the recorder tests.

## TestFlight on iPhone-preview

All three TestFlight trials in Manual held through 11 seconds of silence and finished on the second tap. Each produced one field edit and one matching Mac send. The direct keyboard matched all 14 words. The two fallback transcriptions differed from the reference, with one word different in the first and a variation near the end of the second. The local fallback matched all words. These checks verify stopping and insertion behavior. They do not establish consistent transcription accuracy.

The original Normal (5s) selection was restored and verified in the picker and shared preferences. The Safari test tabs were closed, the session ended, and the phone was idle with no pending transcript, shared session files or temporary Foil mic clips.

## Internal distribution

Apple validated and processed the internal-only export on December 22, 2026. The package checks verified signing, privacy declarations, app and keyboard identity, app group, icons and the embedded recorder. The IPA SHA-256 was `a7149d3e7401d26ab191cdc09420fc8d1a70350039239e983fc7356fbb9ff834`.

App Store Connect reported `VALID`, `INTERNAL_ONLY`, `usesNonExemptEncryption=false` with owner approval, `IN_BETA_TESTING` internally and `NOT_APPLICABLE` externally. Both existing internal groups included 46. TestFlight showed 0.1.0 (46) on iPhone-preview. Install and Open launched Foil with the Mac still paired.
