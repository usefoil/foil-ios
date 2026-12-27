# Foil for iPhone · Studio

The approved History, Settings and pairing, and keyboard designs are the visual reference. Keep native navigation and all existing routes. The initial phase covered local implementation and simulator tests. The owner subsequently chose the physical iPhone 18 Pro Max for an in-place installation and UX verification. Release and distribution remain outside scope.

Mark a box only with evidence. A phase passes when its required rows have observations. For any blocked row record the failed action, reason, risk, owner and next check. Use synthetic data and keep raw device output out of Git.

## 0 · Prove the starting point
- [x] Isolate the branch and compare the release source with main.
- [x] Confirm the agreed design, authorization boundary, toolchain and disposable simulator.
- [x] Run unchanged tests and record any pre-existing failures before editing product code.

Receipt — origin/main 3acea50 matches build 52 b5b7759 in FoilIOSApp, Shared and FoilKeyboard (git diff --exit-code). Build numbers and release notes differ. Separate codex/ios-studio worktree protects the dirty thumb-first checkout. Xcode 27.3, XcodeGen and iOS 26.5 available. Local source and simulator work authorized. Do not infer hardware or release approval. Unchanged Debug xcodebuild test passed 141 tests with zero failures (baseline.xcresult).

## 1 · Visual language and History
- [x] Share the transparent mark and adaptive colors between app and extension. Build both targets.
- [x] Show actual connection and model state. Check saved but unverified, disconnected and no pairing cannot claim Connected.
- [x] Check populated and empty states, Search, copy, detail, deletion safeguards, recovery and return to setup.

Receipt — history.log built both targets. historyTests.xcresult passed 13 History storage and recovery tests plus two Studio tests including all 16 status combinations. The integrated light, dark, verifyData and recovery UI runs passed. Verified pasteboard bytes, exact transcript hashes, filtering and clip retention independently. See [receipts](receipts.md).

## 2 · Settings and pairing
- [x] Expose connection, dictation, retention, privacy, permissions, activity and app information. Keep provider tools and both keyboard modes reachable.
- [x] Match Mac 1.18.2 setup, scan fallback, approval and reconnection wording. Check the manual route and disabled states.
- [x] Verify changes persist and canceled destructive actions preserve data.

Receipt — fixed the first compile failure by using native NavigationLink label closures. settings2.log and ui1.xcresult passed. Real unpaired simulator navigated History → Settings → Keyboard setup → Pairing options → Settings → Search. Scan was present and Request connection disabled without an invitation. Reviewed the numbered steps against Mac 1.18.2. No QR or microphone permission requested. The recovery preference survived relaunch and was restored. Cancel preserved all four seeded files.

## 3 · Foil Keyboard
- [x] Replace branding, match mic and controls to Studio in both appearances. Preserve the tap target and key positions.
- [x] Test Balanced, both Thumb-first sides, recording and cancellation, Recents, Copy last and typing. Check direct and session guards. Real secure-field exclusion is tracked under hardware.

Receipt — keyboard.xcresult passed 27 focused tests. The first light and dark snapshots matched exactly, invalidating that visual result. keyboard2.xcresult used a UIWindow and checked the actual pixels. Verified three layouts across 320, 375, 414 and 430 pt, light and dark, including hit tests and 86 pt centered or 80 pt offset mic. New test covers all 24 cases. Viewed the actual controller captures. Recorder JS tests passed 22 of 22 without audio.

## 4 · Regression and handoff
- [x] Inspect light and dark captures for every surface and check small screens with large type. Check for clipped critical controls.
- [x] Pass Debug and Release simulator tests, unsigned device compilation, recorder tests, repository checks and review the diff.
- [x] Summarize evidence, open limitations and cleanup. No live hardware claim without a separate physical receipt.

Receipt — Debug and Release each passed all 144 XCTest cases. Release testing used ENABLE_TESTABILITY=YES. Separate signed and unsigned Release device builds passed, including scripts/check-keyboard-release.sh on the signed package. Five simulator UI journeys passed. The offline matrix (20), recorder (22), harness self-test, whitespace, 350-line limit and diff checks passed. Reviewed 14 screenshots in [receipts](receipts.md). Removed only the three disposable simulators and temporary build products. Kept the runner, results and logs outside Git.

## 5 · Physical UX on iPhone 18 Pro Max

- [x] Match the physical iPhone19,3 by model and unique device identifier. Confirm both signing profiles, update build 52 in place and query 52.1 independently.
- [x] Recheck the saved Mac in Settings, confirm the response and verify the connection card after returning to History.
- [x] Check the Search typing layout, return to tabs, open Keyboard setup and verify active keyboard health.
- [x] Open Recents and layout options, type and remove a synthetic character in Foil’s empty practice field and return to dictation.
- [x] Check that Foil is absent when the system keyboard is active in the empty secure manual invitation field. Submit nothing and recheck the original connection.
- [x] Check layout position and restore the original selection. Verify Settings and About.
- [x] Verify the history filename inventory, idle keyboard state and installed build after cleanup.

See [physical receipts](physical.md). Keep separate scope for microphone capture, new pairing, destructive actions and external host apps.

## 6 · Dismiss Search without clearing results

- [x] Make dismissal explicit during editing and preserve filtering and Return.
- [x] Verify the empty and filtered paths, keyboard dismissal and tab navigation with synthetic history in both appearances.
- [x] Verify both signed targets, update only the physical iPhone19,3 in place and confirm the new build.
- [x] Repeat Search with Foil Keyboard, check History and Settings, and verify the saved connection, history inventory and runner cleanup.

Receipt — [Studio 52.2 Search verification](physical.md#search-follow-up--studio-522) covers the failed toolbar approach, final simulator checks, in-place installation and 27 physical assertions.
