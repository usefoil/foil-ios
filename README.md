# Foil iOS

**The good Whisper models are just too big for your iPhone.**

So run them on your Mac and dictate seamlessly from your iPhone.

**Private. Self-hosted. Free.**

**[Join the iPhone beta](https://testflight.apple.com/join/uraQHmqj)** · [Download Foil for Mac](https://github.com/usefoil/foil/releases/latest) · [Pair your devices](https://github.com/usefoil/foil/blob/main/docs/iphone-wifi-dictation.md)

Open the beta link on an iPhone running iOS 17 or later. Install TestFlight
and Foil Dictation. For local transcription, run Foil for Mac 1.17.1 or later
on the same private Wi-Fi network.

Foil iOS pairs with Foil on your Mac for local dictation. Tap the microphone
in Foil Keyboard, speak, then tap again to finish. Your Mac transcribes the clip over Wi-Fi
and the keyboard inserts the text into the focused field.

This repository was split out of `mean-weasel/foil` so the iOS app can evolve
independently from the macOS menu bar app, with separate TestFlight, signing,
privacy, and physical-device automation workflows.

## Keyboard dictation

Manual is the default for both recording modes. Foil keeps any saved choice on
this iPhone. For automatic stopping after 2, 5 or 10 seconds of quiet, go to
**Setup & tools → Stop after pause**. In [build 48](docs/testflight-48.md),
both modes count down the last 30 seconds and automatically transcribe at
ten minutes. The five-minute session window only limits when you can start.
Update your Mac before recording longer clips. Earlier versions reject them.

See [setup and review checks](docs/app-store-keyboard.md) for one-tap dictation
and the optional five-minute session. The [prototype notes](docs/keyboard-mic-prototype.md)
cover earlier experiments.

## Project details

- Native iOS app target: `com.neonwatty.FoilIOS`
- Custom keyboard extension: `com.neonwatty.FoilIOS.Keyboard`
- App Group: `group.com.neonwatty.FoilIOS`
- Project generator: XcodeGen via `FoiliOS/project.yml`
- [Public TestFlight beta 0.1.0 (48)](docs/testflight-48.md)
- [Internal TestFlight build 0.1.0 (46)](docs/testflight-46.md)

The beta supports:

- recording with the visible keyboard mic or a session in the containing app;
- transcribing on a paired Mac over Wi-Fi or through the optional Groq-compatible provider;
- sharing transcript state with the keyboard extension;
- inserting the transcript exactly once with `Insert latest`;
- resetting stale shared state; and
- physical iPhone proof through sanitized WDA/App Group receipts.

## Layout

- `FoiliOS/` - XcodeGen spec, generated Xcode project, app, keyboard, shared
  code, and tests.
- `scripts/` - physical iPhone/WDA evidence helpers.
- `docs/` - iOS runbooks, TestFlight notes, host-app matrix, and acceptance
  evidence guidance.
- `docs/goals/` - GoalBuddy boards and receipts from the iOS prototype work.
- `.github/ISSUE_TEMPLATE/ios_beta_feedback.yml` - privacy-safe closed-beta
  feedback form.

## Build And Test

```bash
cd FoiliOS
xcodegen generate --spec project.yml
xcodebuild -list -project FoilIOS.xcodeproj
xcodebuild test -project FoilIOS.xcodeproj -scheme FoilIOS \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

Physical-device testing requires the local WDA setup described in
`docs/ios-physical-automation-runbook.md`.
The Apple Agent Kit physical readiness workflow and private adapter contract are
documented in `docs/apple-agent-kit-physical-adopter.md`.

Closed-beta feedback triage is documented in
`docs/ios-beta-feedback-triage.md`.

## Historical build 13 evidence

The archived TestFlight evidence shows that build `0.1.0 (13)` can
complete the route-first setup, record-in-Foil, return-to-keyboard, and
Insert-latest loop on a physical iPhone for the sterile Safari normal-field
fixture, and secure fields are expected to reject the custom keyboard. The
preview also has physical build 13 onboarding/setup proof, provider-route
readiness, keyboard-health recovery, App Group idle/no-transcript recovery, and
exact-once Safari insertion proof.

Do not claim arbitrary app support. Earlier builds proved sterile Notes
insertion and fake-recipient Messages draft insertion without sending, but the
current safe claim remains gated to sterile surfaces: Notes and Messages are
tester feedback targets only when a blank note or fake/dedicated draft is
prepared first. Messages delivery and existing private-thread behavior are not
claimed. Mail compose proof is intentionally deferred in
`https://github.com/usefoil/foil-ios/issues/12`. Full Access, keyboard
cycling, and host-app refresh friction remain expected beta caveats.
