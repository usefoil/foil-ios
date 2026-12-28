# iPad Studio verification · 27 December 2026

Local 0.2.0 (54), Xcode 27.3, iOS and iPadOS 26.5 simulators. Base `cbe3c38`. All transcripts and recovery data were synthetic. The Mac was unpaired. The [checklist](goal.md) separates simulator coverage from hardware work.

## Screen review

These are captures of the running app and hosted keyboard controller. The system keyboard is visible in the search captures. The Foil keyboard captures use a simulated ready session.

| Surface | Light | Dark |
| --- | --- | --- |
| Wide History | ![Reader in light mode](screens/Selected-light.png) | ![Reader in dark mode](screens/Selected-dark.png) |
| Portrait | ![Portrait in light mode](screens/History-light.png) | ![Portrait in dark mode](screens/History-dark.png) |
| Inline search | ![Search in light mode](screens/Filtered-light.png) | ![Search in dark mode](screens/Filtered-dark.png) |
| Settings | ![Settings in light mode](screens/Settings-light.png) | ![Settings in dark mode](screens/Settings-dark.png) |
| Pairing | ![Pairing in light mode](screens/Pairing-light.png) | ![Pairing in dark mode](screens/Pairing-dark.png) |
| Dictation | ![Balanced layout](screens/BalancedLight.png) | ![Right thumb layout](screens/RightDark.png) |
| Typing | ![Typing in light mode](screens/TypingLight.png) | ![Typing in dark mode](screens/TypingDark.png) |

[375 pt floating window](screens/Narrow.png) · [Accessibility Large](screens/Large.png)

## Repeatable UX checks

Use fresh disposable app containers. Unit tests can leave extra synthetic rows. Reset the fixture before UI checks so the first row and the last visible search result are deterministic. The UI runs used a separate local XCUITest runner. The project suite includes the layout and keyboard tests.

| Check | Observed result |
| --- | --- |
| 11-inch iPad Pro, portrait and both landscape rotations | Window measured 834 × 1210 and 1210 × 834. The former 575 pt compatibility window was gone. Both appearances passed selection, detail, Settings, setup, scan affordance and manual options. An empty invitation left Request connection disabled. |
| Select a second transcript, type a mixed-case match for the first, tap Done, rotate twice, then enter a nonmatch | The query survived rotation. Only the filtered entry appeared. No reader existed for no results. Clearing search restored the prior selection. The condensed reader stayed above the software keyboard. |
| Scroll a 64-entry list, select a visible older entry, rotate to portrait and back | The first build scrolled past the selected entry after a row height change. After anchoring on layout changes, both light and dark reruns found the selected row hittable at each step and the same reader text after returning. |
| Copy the second record, cancel deletion, then confirm deletion on the synthetic set | An actual Paste into the search field exactly matched the selected text. Cancel kept the row. After confirmation the reader advanced and independent App Group inspection found records 1, 3 and 4, with only record 2 gone. |
| 13-inch iPad Pro, resize to 375 × 588 and use quick copy | In both appearances a separate temporary editor received the exact first transcript in one paste. Returning to Foil opened the detail sheet, Settings and pairing. The first attempt included extra unit fixtures. Reinstalling on the disposable simulator and seeding only the four expected records resolved that discrepancy. |
| Accessibility Large and unpaired recovery | In landscape the single column and full-size transcript sheet were reachable. A synthetic unmatched clip offered no retry or reconnect. Canceling discard left the recording available. |
| iPhone 17 Pro in both appearances | History, Settings and Search stayed separate. Open, delete cancellation, copy, clear cancellation, preference persistence across relaunch, pairing options and Search Done with empty and mixed-case input passed. One rerun could not see the expected last row among extra unit fixtures. The isolated light rerun passed, as did the clean dark suite. |

## PR review follow-up

- The new hosted History regression test failed against the original tablet observer. After a successful recovery, selecting an older entry, filtering out the recovered one and clearing Search reset the selection. The observer now watches the recovered ID in unfiltered storage. The same test verifies both the initial recovery selection and the later manual selection.
- The compact Mac indicator used to show “Paired Mac” while checking and after failure. A new test verifies that the label distinguishes Pair your Mac, Checking…, Offline and Connected. This uses synthetic connection states.
- The two regression tests passed in the expanded 147-test Debug suite on the iPad Pro 11-inch and iPhone 17 Pro simulators.

## Engineering checks

- Run the project suite on each disposable phone and tablet, serially, with the simulator UDID in SIM. Before the review fixes, all 145 tests passed in each of the four runs, covering Debug and Release on both devices.
- The hosted controller exercises eight widths from 320 to 1376 pt, three mic positions and two appearances. It checks hit targets, mic geometry, bounded iPad key rows and actual rendered colors. The typing check hit-tests letters and controls at 375, 834 and 1210 pt in both appearances.
- The signed generic iOS Release build and its embedded keyboard both report 0.2.0 (54) and device families 1 and 2. The app declares portrait for iPhone, four orientations for iPad and no full-screen requirement. The signed keyboard checker passed and the bundled privacy text matched the source.
- Recorder checks passed 22/22 and the dictation matrix passed 20/20. The source line and whitespace checks passed.

```sh
for config in Debug Release; do
  xcodebuild test -project FoiliOS/FoilIOS.xcodeproj -scheme FoilIOS \
    -destination "platform=iOS Simulator,id=$SIM" -configuration "$config" \
    -parallel-testing-enabled NO ENABLE_TESTABILITY=YES || exit 1
done
node --test scripts/test-keyboard-recorder.mjs
python3 -B scripts/test_ios_dictation_matrix.py
python3 scripts/source-line-ratchet.py
python3 scripts/source-whitespace-check.py
```

No physical device, live audio, actual QR pairing or TestFlight upload was used. Extension activation in another app, external keyboard behavior and real dictation still need hardware verification.
