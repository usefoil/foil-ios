# Studio 52.1 · physical UX checks

27 December 2026 · iPhone 18 Pro Max (iPhone19,3) · iOS 27.2.1 · dark appearance · Xcode 27.3

The owner selected this device instead of iPhone-preview. Each command resolved one connected physical iPhone19,3, excluding the identically named 16e. Build 0.1.0 (52.1) was installed in place after an approved provisioning refresh. Both embedded profiles included the intended device and shared group. The app source matched the [simulator verification](receipts.md). The owner saw the new mark and gold microphone on the phone.

Tests used a temporary XCUITest runner for the installed app. Decisions below use individual UI observations and independent checks. A successful runner exit alone does not establish a pass. The initial automation timeout ran no checks. After the operator approved the iOS prompt, the retry worked.

| Risk | Physical check | Result |
| --- | --- | --- |
| A saved pairing falsely appears connected | Open History, then Settings → My Mac → Check connection. Return to History. | The first pass missed the status message. A focused repeat found the verification element, read “Mac connected.”, found the verified phone label and saw Connected again on History. |
| Search opens dictation or traps the user | Focus Search and look for a Foil letter key. Return to Settings. | Foil typing keys appeared. The initial tap could not reach Settings while editing. Return on the empty query restored access to the tabs. Settings then opened. |
| Preferences are stale after upgrade | Open Keyboard setup and focus the empty practice field. Check the shared health report independently. | The initial report was stale. The new check-in during this run showed Full Access enabled, idle, manual stop and no pending transcript. The hardware UI exposed Tap to dictate, Mac over Wi-Fi and the recorder. |
| Keyboard controls overlap or fail to return | Open Recents and options separately and go back. Switch to ABC and press q. Read the destination, delete and return to dictation. | Recents and Copy last were distinct. Both panels reopened the mic view. The field matched exactly one q. Delete cleared it and the layout controls returned. No clipboard action. |
| Sensitive input exposes the custom keyboard | In My Mac expand Change Mac → Pairing options. Focus the empty secure field. Do not paste, request, revoke or scan. | The software keyboard appeared with no Foil root, letter keys, options or recorder. Request connection was disabled. Back on History the original Mac was still connected. |
| Layout changes hide controls or persist unexpectedly | In practice, switch Balanced → Thumb-first → Balanced. Measure the microphone frame in each layout. | The mic moved more than 50 pt off center without touching Copy last or Recents. Its restored center and width matched the initial values within 2 pt. |
| Settings no longer reflect saved choices | Check Dictate in place, pause choices, Settings links and About. Return to History. | Dictate in place was enabled. Manual, 2, 5 and 10 seconds were available. Reselected Manual. Permissions, Activity, Setup & tools and Privacy were visible. About showed 52.1. |
| Automation disturbs the installation or history | Remove the temporary runner. Query installed apps and shared keyboard health. Compare sorted History JSON and clip filename fingerprints before and after the run. | Foil 0.1.0 (52.1) remained installed and the runner was absent. The fingerprints matched. Full Access was enabled, the keyboard was idle with no pending transcript and pause remained Manual. Activity showed zero recording starts, transfers or insertion requests during the run. |

**UX observation** — When Search had focus, the Settings tab was hard to reach. Pressing Return in empty Search brought the tabs back. Consider making dismissal more obvious.

**Scope** — This was a silent check in Foil's own fields. It did not test live dictation, insertion into third-party apps, new pairing, camera access or deletion. The filename comparison covers inventory only. No private transcript or clip contents were compared. Light appearance was checked on simulators.

## Search follow-up · Studio 52.2

27 December 2026 · iPhone 18 Pro Max (iPhone19,3) · iOS 27.2.1 · Xcode 27.3

The 52.1 walk above needed Return to reach Settings. A first attempt to add a keyboard toolbar failed the visible button assertion on the simulator. The installed revision keeps the native search field and uses a focus-bound Done button above the keyboard on iOS 18 and later. iOS 17 retains native dismissal. Interactive scroll dismissal is enabled for both.

- The FoiliOS diff against HEAD 3acea50 had SHA-256 `0869a4d5c9917bd6f49f431f3a02eae216374f78303e9c90e708867fcb39bdc1`. Built Release with a local CURRENT_PROJECT_VERSION override of 52.2. No distribution version change.
- Strict signing, scripts/check-keyboard-release.sh, both bundle IDs, both 52.2 versions, shared group and both provisioning profiles passed. The phone reported 52.1 before the in-place update and 52.2 afterwards. History filename fingerprints matched.
- A simulator initially reported Busy before launch. After boot completed, retryFocus.xcresult passed all three focused tests for History search, the initial letter keyboard and stale search context.

| Risk | Check | Result |
| --- | --- | --- |
| Empty Search still hides Settings | Open Search, tap the field and wait for Foil's letter keys. Tap the labeled Done button without pressing Return. | The keyboard and letter keys disappeared. History and Settings were hittable. Opening Settings exposed the dictation toggle. |
| Done loses the filter or only hides the keyboard visually | Reopen Search, type q with Foil Keyboard and tap Done. Read the field, then refocus and read it again. | Both reads matched q exactly. The keyboard was absent and tabs were hittable before refocusing. |
| Return stops working or the keyboard remains active | Delete the synthetic character, press Return and switch to History. | Keyboard hidden, tabs reachable and connection card still Connected. All 27 physical assertions passed. |
| Filtered results reset even when the query remains visible | On an isolated iOS 26.5 simulator, search four synthetic entries for TrAiN. Check a match and a nonmatch before and after Done, then switch to History. | finalDark.xcresult and finalLight.xcresult passed. The train entry remained, coffee was absent and full History showed coffee again. [Light](screens/Search-light.png) · [Dark](screens/Search-dark.png) |
| Test runner or data changes persist | Remove only the test runner. Requery apps, shared keyboard health, activity and the filename inventory. | Runner absent, Foil 52.2 installed, Full Access enabled, idle, Manual and no pending transcript. History JSON and clip filenames matched the pre-update inventory. Zero recording starts, transfers or insertion requests. |

The physical run used Foil's own Search field without audio. Screenshots only show synthetic simulator data. No private transcript contents were compared. The iOS 17 fallback and interactive drag were not exercised.
