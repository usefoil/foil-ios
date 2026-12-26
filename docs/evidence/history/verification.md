# History and recovery verification

This is a local QA record. No TestFlight upload, production phone, cloud transcription or Mac UI tests were used. The keyboard layout and dismissal-scoped Recents changes are carried separately in 3be9f42 so this branch can run against the newer keyboard while main is still on build 48.

## Acceptance criteria

- A completed dictation has one stable ID and one transcript after relaunch. Field text must match the saved text. Count input events separately from speech recognition accuracy.
- A failed Mac transfer must leave the destination untouched. A retry must be explicit, restricted to the original pairing, and produce one transcript while removing its source clip. A canceled recording must never be sent.
- Deleting or clearing transcripts must preserve unrelated recordings and concurrent new results. Canceling must leave stored content unchanged.
- On small screens with large text, essential actions must remain reachable. Use system tabs, sheets and confirmation alerts. Check against Apple's [tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars), [sheets](https://developer.apple.com/design/human-interface-guidelines/sheets) and [accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility) guidance.

## Simulator and automated checks

- Debug and Release each passed 135 XCTest cases, up from 126 on the baseline. Release tests enabled testability only for the test run. The signed device app used a separate Release build.
- Retry tests repeated failure, success and overlapping requests ten times. Other tests cover concurrent writes, retention, damaged files, file protection, backup exclusion, disabled recovery, pairing mismatch and expired clips.
- A temporary UI test ran 10 relaunches and 20 detail and foreground cycles, including 10 canceled deletions. The initial dialog lacked a reliable Cancel action on iOS 26. The alert passed the rerun.
- Small-screen accessibility text exposed overlapping controls. Switched to compact actions and larger sheets. Checked the SE, standard and Max simulator layouts across iOS 26.4, 26.5 and 27.0. No iOS 17 runtime was available.
- Compared copied text with the simulator pasteboard. Discarding the middle recording left both neighbors intact. Reducing retention to one day removed five older records and kept two recent ones and both recordings. In a separate run, clearing all seven transcripts left the recording file intact.
- Release storage measurements for 1,000 and 5,000 entries were about 35 and 169 ms to load, and 0.84 and 4.1 ms to filter. These measure storage and filtering only.
- Recorder tests passed 22 cases and the physical matrix harness passed 20 offline checks. The ten-minute limit was tested with a simulated clock.

## iPhone-preview

Used an iPhone 11, a signed local Release build, an approved Mac pairing, built-in speakers and synthetic phrases. Checked destination fields, storage and local transfer counts independently. Build suffixes below identify local installs only.

| Check | Observation |
| --- | --- |
| Upgrade from 50.2 to 50.3 | The pairing and all ten Safari entries survived. Detail matched the newest record. Canceling single and bulk deletion left storage unchanged. Disabling recovery survived a relaunch and enabling it again persisted. |
| Offline recovery | With Wi-Fi off, five completed recordings left Safari empty and added five clips without adding transcripts. Restoring Wi-Fi left all five pending. Five explicit retries produced five matching transcripts and zero remaining clips. The first sheet closed during an automation query, so its evidence is the before and after counts and expected words. The other four also matched the removed clip ID to the new transcript ID and verified the idle bridge. |
| Interruptions | Dismissing the keyboard, discarding and going Home each produced zero field edits, zero Mac transfers and zero Whisper transfers. Each subsequent dictation produced one of each. |
| Host apps | Foil practice, Notes and Reminders each received the expected text with matching history. Verified cleanup of the new test fields. |
| Session mode | Two sessions of five trials each passed across single-line and multiline inputs, including repeated identical words. All ten had fresh insertion receipts, exact history matches and one edit and transfer each. Both password checks excluded Foil. Restored direct dictation. |
| Automatic finish | Two trials each at 2, 5 and 10 seconds passed with exact text and history matches. One prior 10-second attempt exceeded the 16-second test window and was canceled without a transcript or saved failure. With a 30-second observation window the two reruns inserted at 10.799 and 10.783 seconds after playback. Restored Manual. |
| Search | The system search-role tab showed a list with no search field on the phone. Switched to a labeled tab with an always-visible native search drawer. The simulator found one matching item among 31. On 50.4 all 37 entries survived the upgrade. A mixed-case search showed eight matching rows and no unrelated visible rows. The query did not enumerate every offscreen result. |
| Direct Safari | Across 50.2 and 50.4 all 15 trials had one input event, one fresh insertion receipt, one Mac transfer and one Whisper transfer. All five final trials also compared stored text to the destination. Eleven of 15 matched the expected words. The same list phrase differed only at word one on all four attempts at 135 and 175 words per minute. This remains an acoustic recognition discrepancy. |
| Copy, delete and cleanup | Verified all 42 IDs belonged to this test window and the text matched synthetic fixtures within the observed recognition variation. Copied from detail and pasted into the local search field with exact equality. Deleting the newest removed only that ID. Clearing the remaining 41 and relaunching left no transcripts or clips, the Mac paired, direct mode enabled, Manual selected and the mic idle. |

The first Wi-Fi navigation and Safari focus attempts stopped before recording. The first switch automation tapped the settings row instead of the switch. The successful runs verified the setting in storage after relaunch. No private accessibility trees, recordings, transcripts or raw device logs are included.

## Pre-merge review on December 26

Three regression cases failed on the original PR and passed after the review fixes.

- An app-initiated recording without a caller-provided ID saved an entry that the keyboard could not match. The local Mac and stubbed provider paths now share the same ID with the pending result. Each test consumes the exact entry by ID.
- A punctuation-only direct reply created a history item. The keyboard now applies the same speech quality check as the app. The test verifies that no item or insertion is produced and an unrelated pending result survives.
- A damaged transcript with a matching filename caused cleanup to delete the only recovery audio. The test now verifies byte-for-byte recovery, successful replacement, rejection of replay and survival of a clear based on the earlier damaged snapshot.

A fourth regression test checks malformed recording timestamps. Recovery selection now stays bound to the chosen clip during refresh. Retention and recording preferences wait for the initial settings read.

The iOS 26.5 simulator passed 139 XCTest cases in both Debug and Release. A separate temporary iOS 26.4 SE UI test canceled a discard, confirmed a discard, searched with mixed case, canceled transcript deletion and relaunched. The App Group directory held one of two clips and all seven transcripts. The 22 recorder and 20 matrix harness tests passed. A signed iOS Release build passed the keyboard release checks. The physical device results above predate this review. No live cloud service or physical speech run was used for these regressions.
