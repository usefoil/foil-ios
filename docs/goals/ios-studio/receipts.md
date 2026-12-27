# Studio verification · iOS 26.5

Tested from main 3acea50 on 27 December 2026, Xcode 27.3. The diff of FoiliOS against that base had SHA-256 `248e9526b3debcfad5bba5646cf0bf30721b796fcaa7afb525e6d0d26721b621`. This local build retains the main branch version (0.1.0 build 48). No distribution build number was assigned.

## Screen review

Images are from the built app on a disposable iPhone 17 Pro simulator and the hosted keyboard controller with a simulated ready session. All content is synthetic. The Mac was unpaired, so the card correctly offers setup. The keyboard harness shows the optional globe key.

| Light | Dark |
| --- | --- |
| ![History in light mode](screens/History-light.png) | ![History in dark mode](screens/History-dark.png) |
| ![Settings in light mode](screens/Settings-light.png) | ![Settings in dark mode](screens/Settings-dark.png) |
| ![Pairing in light mode](screens/Pairing-light.png) | ![Pairing in dark mode](screens/Pairing-dark.png) |
| ![Balanced in light mode](screens/BalancedLight.png) | ![Balanced in dark mode](screens/BalancedDark.png) |
| ![Right hand](screens/RightLight.png) | ![Left hand](screens/LeftDark.png) |

## Repeat the checks

Use a disposable iPhone simulator only. The unit tests replace shared fixtures. Set SIM to its UDID and run from the repository root. Run the suites one at a time. Keep UI fixtures on a different empty simulator.

```sh
for config in Debug Release; do
  xcodebuild test -project FoiliOS/FoilIOS.xcodeproj -scheme FoilIOS \
    -destination "platform=iOS Simulator,id=$SIM" -configuration "$config" \
    -parallel-testing-enabled NO ENABLE_TESTABILITY=YES || exit 1
done
xcodebuild build -project FoiliOS/FoilIOS.xcodeproj -scheme FoilIOS \
  -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
node --test scripts/test-keyboard-recorder.mjs
python3 -B scripts/test_ios_dictation_matrix.py
scripts/ios-physical-harness.py self-test
scripts/source-line-ratchet.py
scripts/source-whitespace-check.py
git diff --check
```

For a development-signed Release build, run `scripts/check-keyboard-release.sh "$APP"` on the resulting Foil iOS.app. Debug/testability settings are not used in that build.

## Failure checks

| Risk | Challenge and expected observation | Evidence |
| --- | --- | --- |
| A saved or stale Mac appears ready | Cross the provider, pairing, failure and verified flags. Only a verified active Mac can display the model. | StudioTests covers all 16 combinations. KeyboardMacPairingTests also exercises denied and malformed invitations, explicit sharing and route changes. |
| Pairing instructions lead to the wrong place | From Settings, choose Keyboard setup, find Scan QR code and expand Pairing options. An empty manual invitation must disable Request connection. Go back to Settings and open Search. | Light and dark XCUITest walks passed. Matched copy to the Mac sidebar and both Pair buttons. Actual scanning and approval require hardware. |
| A keyboard change moves a touch target | Inspect Balanced and left and right Thumb-first at four widths in each appearance. Check hit tests and mic geometry. | StudioTests and ThumbControlsTests. The first off-window images were identical. The final test attaches a window and samples the rendered surface, catching wrong-mode captures. |
| Audio behavior changes with branding | Compare the recorder script to main. Exercise cancellation, timeout, interrupted insertion, changed destination and session-only Recents. | Only HTML and CSS presentation changed in Record.html. The JavaScript is unchanged. Controller tests, 22 recorder fixtures and 20 offline matrix tests passed. No recorded speech was used. |
| Extension missing in a device build | Build without signing, then build Release with local signing and inspect the embedded extension. | Both succeeded. Signature, shared group, bundled recorder, WebKit, keyboard controls, session fallback and absence of the development launch link passed the release checker. |
| A copy toast hides a bad pasteboard value | Open the early train transcript, cancel Delete, then copy. Read the dedicated simulator pasteboard with simctl pbpaste. | SHA-256 matched the expected UTF-8 bytes exactly, `81952b67bd7a537adebbb05055a0553606add3a1e2423c3be71a76ac5d3800e2`. |
| Cancel removes data or preferences revert | Cancel single deletion and Clear history. Flip Keep failed recordings, relaunch and confirm the new value before restoring. Search for TrAiN. | XCUITest saw the value survive relaunch. All four JSON file hashes matched the initial manifest. Only the train entry appeared in the filtered list. |
| A saved clip reaches another Mac | Add a non-audio fixture for a different pairing. Open recovery and cancel Discard. | No Retry or Reconnect action appeared. The original file still held exactly the fixture bytes. No audio was sent. |
| Accessibility text hides actions | On an iPhone SE (3rd generation) at accessibility-large, open setup from empty History. Scroll, check Scan is hittable, expand manual entry, return to Settings and open About. | Passed. The original white-on-mint scan label was hard to read. Rechecked the corrected dark label on both phone sizes. |

[Transcript detail](screens/Detail.png) · [Search result](screens/Filtered.png) · [Recovery](screens/Recovery.png) · [Manual entry at large text](screens/PairManual.png)

**Limits of this simulator run.** See [the subsequent physical tests](physical.md). Simulator tests and an installed simulator UI walk cannot establish an actual camera scan, live Wi-Fi reconnection, keyboard availability in third-party fields, secure-field exclusion or end-to-end dictation. No device replacement, real permission changes, audio or network transcription were performed. iOS 17 was not installed. The project still targets iOS 17.
