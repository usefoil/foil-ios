# Ten-minute dictation checks · December 24, 2026

The release order matters. Mac 1.17.0 and earlier enforce a 92-second file limit. Install the updated Mac listener before using long recordings on iPhone. The public TestFlight build remains 47.

## Physical checks

iPhone-preview ran iOS 27.2.1. The destination was a disposable Safari field. The paired Mac ran local Whisper Medium English. Checks compared the receiving field, its edit counter, the other two blank fields, and Mac network and transcription activity. No Mac UI tests ran.

| Development-signed build | Failure checked | Result |
| --- | --- | --- |
| 48.0 with a 45-second cutoff and 25-second standby | Standby interrupts the mic, or a stop requires a second tap | Both live microphones showed the final countdown and stopped automatically. Both sent one clip, made one local Whisper request and edited the intended field once. Playback close to the cutoff missed words in the first direct trial. With earlier playback, eight of nine words matched directly and all nine matched in fallback. |
| 48.2 with a 20-second cutoff and 28-second standby | A full-length file fails after the timer fires | A test-only copy substituted the same 600-second AAC fixture at the recording boundary in both modes. The old Mac rejected both before Whisper. Mac commit 4c2b75f accepted both. Each run returned 20 phrase markers, 180 words and 918 characters in one field edit, with one Wi-Fi transfer and one Whisper request. The fallback insertion receipt appeared on a later read with a timestamp inside the test window. |
| 48.1 with the normal 600-second cutoff | A test override or stale extension remains on the phone | The normal signed build replaced the instrumented copy. The embedded page matched the repo, the fixture was absent and device inventory reported 48.1. Both modes stopped on a second tap and inserted one nine-word result each. Fallback matched exactly. Direct differed from the expected sentence. |
| 48.3 to 48.5 | Voice recognition differs in the direct mode | Slower playback and 48 kbps both left a one-word mismatch on the direct speaker test. Disabling echo cancellation resulted in no speech detected. Both experiments were reverted. Build 48.5 restores the same 40 kbps settings and normal WebKit processing as 48.1. The direct replay inserted nine words in one edit, with eight matching the fixture. |

The full-length fixture used the Mac project's existing synthetic speech sample every 30 seconds. It was 3,082,339 bytes with SHA-256 `13b84cc40ba29efcca16c7d1562993dc7fd6df0391caab1fa74e8609a2a71d86`. The live microphone checks and the full-length transport checks were separate. Continuous ten-minute microphone capture and background execution under device pressure remain unverified.

The Mac built locally as 1.17.1 (58.1). After the first restart its saved local-provider flags were off. Restoring the existing Medium English selection reopened the listeners with the original approvals. A subsequent normal relaunch started Whisper and restored the same listener count. Only iPhone-preview was tested. Cleanup confirmed the fixture tab had closed, the session was off and no transcript was pending.

## Repeatable checks

- Run the iOS Release tests with testability enabled. The 121 passing tests include real AAC encoding of 600 seconds of samples within 4 MiB, expiry with a pending upload, a late start, countdown boundaries, cancellation at the deadline, keyboard loss, and a changed insertion target.
- Run `node --test scripts/test-keyboard-recorder.mjs` and `python3 -B scripts/test_ios_dictation_matrix.py`. All 22 recorder and 20 offline harness tests passed.
- Run the isolated Mac WiFiDictationTests methods `testTenMinuteClipAcceptedAndOverLimitRejected`, `testTwoSameNamePhonesIdentifyRenameAndSendLegacyAndTaggedAudio` and `testActivityPersistenceRotationAndLimits`. All three passed. The listener accepted 600 seconds and rejected 604 seconds.
