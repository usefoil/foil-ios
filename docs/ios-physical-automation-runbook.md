# iOS Physical Automation Runbook

This runbook captures the current Foil iOS physical-device automation path for
future GoalBuddy/Codex runs. It is for safe, repeatable readiness checks and
privacy-preserving physical proof on `iPhone-preview`.

## Privacy Boundaries

- Do not commit raw WDA accessibility trees from Messages, Reminders, Safari, or any app that may expose private content.
- Do not commit screenshots unless the target context is sterile and intentionally created for evidence.
- Do not print or commit API keys, transcript bodies, phone numbers, contacts, reminder titles, message text, or private URLs.
- Prefer boolean/hash evidence for host apps: keyboard visible, insert button enabled, target value changed, App Group state reset.
- Messages remains out of scope until a dedicated safe self/test thread exists.

## Device Readiness

List paired/connected devices:

```bash
xcrun devicectl list devices
```

Expected useful state:

- `iPhone-preview` is `connected`.
- Device identifier is currently `5320F5AD-2A71-50AC-94FE-207B544B6247`.
- xcodebuild destination id used by WDA has been `00008030-001A0C980A33C02E`.

If the device is unavailable, locked, or preparation fails, stop the run and
record the exact `devicectl` output.

## Tooling Checks

Check the local WebDriverAgent project:

```bash
test -d /Users/neonwatty/.appium/node_modules/appium-xcuitest-driver/node_modules/appium-webdriveragent/WebDriverAgent.xcodeproj
```

Check for `iproxy`:

```bash
command -v iproxy
```

Xcode's Python does not currently include `pymobiledevice3`; do not assume it is
available:

```bash
/Applications/Xcode.app/Contents/Developer/usr/bin/python3 -m pymobiledevice3 --help
```

## WDA Readiness

First check whether WDA is already reachable:

```bash
curl -sS --max-time 2 http://127.0.0.1:8100/status
```

A failed connection means WDA is down or not forwarded. That is a normal starting
state between physical test runs.

The preferred repo-native readiness check is:

```bash
scripts/ios-physical-harness.py status
```

It prints sanitized JSON for device visibility, WDA reachability, WDA project
presence, and `iproxy` presence. It hashes the raw device line instead of
printing the full `devicectl` row.

Before touching any host app, use the stricter preflight gate:

```bash
scripts/ios-physical-harness.py preflight
```

It classifies the run as `healthy`, `device_unavailable`, `tooling_missing`,
`redaction_self_test_failed`, or `wda_unreachable`. The receipt includes device
visibility, `iproxy`, WDA project presence, WDA reachability, fixture-only
redaction self-test status, automation-process hashes/counts, and explicit
privacy booleans. It does not start WDA, install apps, open host apps, print raw
WDA source, print screenshots, or print transcript bodies.

Use strict mode as an automation gate:

```bash
scripts/ios-physical-harness.py preflight --strict
```

Strict mode exits non-zero unless the classification is `healthy`; record that
receipt and stop before opening Safari, Notes, Messages, Reminders, Mail, or any
other host app.

## Start WDA

Use the Appium-bundled WebDriverAgent project and keep this command running
while physical UI automation is needed:

```bash
xcodebuild \
  -project /Users/neonwatty/.appium/node_modules/appium-xcuitest-driver/node_modules/appium-webdriveragent/WebDriverAgent.xcodeproj \
  -scheme WebDriverAgentRunner-nodebug \
  -destination 'id=00008030-001A0C980A33C02E' \
  -configuration Debug \
  IPHONEOS_DEPLOYMENT_TARGET=17.0 \
  DEVELOPMENT_TEAM=B3A6AN2HA4 \
  CODE_SIGN_STYLE=Automatic \
  PRODUCT_BUNDLE_IDENTIFIER=com.neonwatty.WebDriverAgentRunner \
  -allowProvisioningUpdates \
  test 2>&1 | tee /tmp/foil-ios-wda.log
```

To print this command from the harness:

```bash
scripts/ios-physical-harness.py wda-command
```

Then poll the URL printed by WDA. When the log includes a line like
`ServerURLHere->http://192.168.1.40:8100<-ServerURLHere`, use that direct
device URL:

```bash
curl -sS --max-time 2 http://192.168.1.40:8100/status
```

If a local tunnel/forward is active, localhost may also work:

```bash
curl -sS --max-time 2 http://127.0.0.1:8100/status
```

If WDA reports ready, later WDA HTTP calls can use `http://127.0.0.1:8100`.
Older receipts also used `http://192.168.1.40:8100`; prefer localhost when a
tunnel/forward is active.

If localhost fails but the direct `ServerURLHere` URL succeeds, pass it to the
harness explicitly:

```bash
scripts/ios-physical-harness.py status --wda-url http://192.168.1.40:8100
scripts/ios-physical-harness.py session --wda-url http://192.168.1.40:8100
```

## Known Automation-Mode Timeout

The v0.24 recovery board reproduced a physical-device WDA failure where the
runner builds, signs, installs, and reaches `Running tests`, but XCTest exits
with:

```text
Timed out while enabling automation mode.
```

This failure boundary is after local build/signing and before WDA starts
serving. A fresh local DerivedData path reproduced the same failure, so do not
spend more time on Foil product code or stale build products until the
device-side automation state is checked. After the operator confirmed the device
looked healthy, WDA recovered and printed `ServerURLHere` for
`http://192.168.1.40:8100`; localhost remained unavailable, but the direct URL
accepted status, session, source, and tap commands.

Operator-side recovery checklist:

- In Xcode, open Devices and Simulators and confirm `iPhone-preview` is paired,
  trusted, and prepared with no outstanding warning.
- On the phone, confirm Developer Mode remains enabled in Settings > Privacy &
  Security. Apple documents Developer Mode as required for running apps on a
  real device from Xcode:
  <https://developer.apple.com/documentation/Xcode/enabling-developer-mode-on-a-device>.
- If the phone shows any developer, trust, or automation prompt, approve it on
  device and rerun `scripts/ios-physical-harness.py status` before starting WDA.
- After any Xcode/device pairing change, rerun the WDA command from this
  runbook and require `curl -sS --max-time 2 http://127.0.0.1:8100/status` to
  return JSON before host-app matrix testing resumes.

## Cleanup

Before handing off or ending a run, stop WDA and any sterile local test server:

```bash
pgrep -af 'WebDriverAgent.xcodeproj.*WebDriverAgentRunner-nodebug|xcodebuild.*WebDriverAgent|secure-field-test-server|8945' || true
```

Terminate only matching automation processes that this run started:

```bash
kill <pid>
```

Verify they are gone:

```bash
pgrep -af 'WebDriverAgent.xcodeproj.*WebDriverAgentRunner-nodebug|xcodebuild.*WebDriverAgent|secure-field-test-server|8945' || true
```

## Foil App Install Pattern

After building a physical-device `.app`, install it with:

```bash
xcrun devicectl device install app \
  --device 5320F5AD-2A71-50AC-94FE-207B544B6247 \
  '<path-to-built>/Foil iOS.app'
```

Record the command and the installed app path in the GoalBuddy receipt.

## App Group State Proof

Copy the canonical keyboard snapshot after insert/reset checks:

```bash
xcrun devicectl device copy from \
  --device 5320F5AD-2A71-50AC-94FE-207B544B6247 \
  --domain-type appGroupDataContainer \
  --domain-identifier group.com.neonwatty.FoilIOS \
  --source Library/foil-keyboard-snapshot.json \
  --destination /tmp/foil-keyboard-snapshot.json
```

Receipts should record sanitized state such as phase, message category,
`hasTranscript`, and whether the keyboard returned to idle/no transcript. Avoid
recording transcript bodies.

The preferred harness commands are:

```bash
scripts/ios-physical-harness.py stage-transcript \
  --transcript-file /tmp/sterile-transcript.txt

scripts/ios-physical-harness.py app-group-summary

scripts/ios-physical-harness.py reset-transcript
```

`stage-transcript` and `reset-transcript` both write to the canonical
`Library/foil-keyboard-snapshot.json` path, copy that snapshot back, and print
only sanitized summaries: phase, hasTranscript, message hash, transcript hash,
transcript length, file hash, and copy result metadata.

## Sanitized WDA Evidence Helper

After a target-app probe, save WDA source to a local artifact path and convert it
to a sanitized receipt. The helper reports source hashes, accessibility
identifier presence, private-text hashes, and value-attribute counts without
printing transcript or host-app text.

```bash
curl -sS http://127.0.0.1:8100/session/$WDA_SESSION_ID/source \
  > /tmp/foil-ios-notes-after-insert.json

scripts/ios-physical-wda-evidence.py \
  --source /tmp/foil-ios-notes-after-insert.json \
  --target notes \
  --expect-value-count "$STERILE_PHRASE=1" \
  --require-identifier foil-keyboard-root \
  --expect-identifier-state foil-keyboard-insert-latest.enabled=false \
  --write-json /tmp/foil-ios-notes-after-insert-receipt.json
```

Use `--require-identifier foil-keyboard-insert-latest` before insertion when the
row needs to prove Insert latest is available, and
`--expect-identifier-state foil-keyboard-insert-latest.enabled=false` after
insertion to prove the button is no longer actionable. Use
`--forbid-identifier foil-keyboard-root` for secure-field rejection rows where
iOS should replace custom keyboards with the native secure keyboard, plus
`--require-text "secure length: 0"` and `--forbid-text "secure length: 19"` when
using the sterile Safari fixture. The command exits non-zero when any
expectation fails, so future GoalBuddy boards can treat the receipt as a real
gate instead of a narrative note.

The harness can create the current-app WDA session and fetch source without
printing raw XML:

```bash
scripts/ios-physical-harness.py session

scripts/ios-physical-harness.py fetch-source "$WDA_SESSION_ID" \
  --output /tmp/foil-ios-target-source.json
```

For sensitive apps, especially Messages, use `session` only after the operator
has already focused a sterile field. Do not create a WDA session with a Messages
`bundleId`; that can relaunch Messages into a private list/search surface.

The harness can also wrap the evidence helper:

```bash
scripts/ios-physical-harness.py receipt \
  --source /tmp/foil-ios-target-source.json \
  --target notes \
  --expect-value-count "$STERILE_PHRASE=1" \
  --require-identifier foil-keyboard-root \
  --expect-identifier-state foil-keyboard-insert-latest.enabled=false \
  --write-json /tmp/foil-ios-target-receipt.json
```

The wrapper preserves the evidence helper's fail-closed exit status.

Fixture-only confidence check:

```bash
scripts/ios-physical-harness.py self-test
```

The self-test proves a good WDA fixture passes, a bad count fails, and App Group
summaries omit raw transcript text.

## Safe Target-App Evidence

Use sterile contexts only:

- Notes: create a fresh note and record hash/boolean insertion proof.
- Safari: use a blank/search field or a sterile local fixture.
- Reminders: create a new safe reminder row and record sanitized proof only.
- Secure fields: use a sterile password-field fixture and prove the custom keyboard is absent.
- Messages: skip unless the operator provides a dedicated safe self/test thread.

For target apps, record the smallest proof that rules out the failure:

- Foil keyboard visible or absent as expected.
- Insert latest enabled/disabled as expected.
- Target field changed when insertion should occur.
- Target field did not change when insertion should be blocked.
- App Group state returned to ready/no transcript after insertion.

## Receipt Checklist

Every physical automation receipt should include:

- branch and app build/install command;
- device identifier and device readiness output;
- WDA status before and after startup;
- exact WDA command or exact blocker;
- sanitized target-app proof;
- App Group state after insertion/reset;
- cleanup command and confirmation;
- `git diff --check` and secret/private-string scan results.

## Phase 2G audible dictation matrix

Use the connected iPhone-preview in portrait (414 × 896 points) with a paired
Mac on private Wi-Fi, sharing enabled, local Whisper running, and Foil Keyboard
already authorized for direct dictation. Keep the phone beside the audible Mac
speaker in a quiet room. The command plays synthetic speech and briefly opens
the phone microphone. Nearby speech could be captured. Leave the phone alone
while it runs. Close existing editors first. Use the Reminders home screen and
a Notes screen with the New note button visible. Use English UI labels.

Start the physical WDA runner above and forward its port over USB in a separate
terminal if needed. Set `IPHONE_UDID` to the connected test phone’s UDID.
The matrix expects WDA on localhost.

```bash
iproxy -u "$IPHONE_UDID" 8100:8100
```

Run the offline checks or the full physical pass from the iOS repo root.

```bash
python3 -B scripts/test_ios_dictation_matrix.py
results=$(mktemp -d)
scripts/ios-dictation-matrix.py --hosts safari reminders notes --output "$results/run.json"
```

The default host is Safari alone. Use `--cases slow technical` to shorten its
sequence and `--native-case train` to repeat one phrase in both native editors.
Each run requires a new output path. The runner checks strict preflight, lock
state and audio output. It never changes system volume. Stop the USB forward
and WDA when finished. No Mac UI automation is involved.

- Safari opens one temporary tab served on the Mac's private en0 address.
  The static page has no form submission. It counts input events and lengths
  for single-line, multiline and password inputs. The password check only
  focuses the field and verifies Foil is absent and no text was entered.
- Reminders and Notes create new drafts. The runner rechecks the field before
  clearing, verifies it is empty and dismisses it. A changed or unexpected
  draft stops the run. Inspect the test draft or tab manually after a block
  before rerunning. Notes and Reminders may sync edits under the phone's
  existing account settings. Use test accounts for sensitive environments.
- Each spoken trial taps once, waits for Listening, plays a temporary AIFF
  through the Mac speaker, then taps again in Manual or waits for automatic
  completion. For noise trials select **Short (2s)** so the pause can finish
  within the five-second noise tail. A pass needs
  matching words in order (ignoring punctuation, case and defined numeric
  variants), a fresh completed insertion receipt, matching length, cleared
  App Group state, and one Wi-Fi and one loopback Whisper transfer in the
  insertion window. Safari additionally requires one input event and unchanged
  neighboring fields. Native editors expose the final value, not event counts.
- Transfer counts come from local Foil connection logs between observing
  Listening and observing Ready on the Mac. These windows must be disjoint.
  The phone's insertion timestamp must fall within the window with a half
  second of tolerance for clock skew. A duplicate transfer fails the trial.
  Keep clocks synchronized and avoid concurrent transcription. Missing logs,
  ambiguous transfers and stale receipts cannot pass. Timing includes playback
  padding and device clock skew. It is not a calibrated latency measurement.
- Exit status is nonzero on mismatch, failed cleanup or missing evidence.
  Receipts omit audio, field contents, device IDs and network addresses.
  Keep raw automation logs private. Do not use personal Messages threads.

### Phase 2G physical evidence

[Sanitized receipts](evidence/keyboard-mic/phase-2g.json) cover development
trials followed by five command runs in order. The last command was
`--hosts notes safari reminders --cases list --native-case list`. All three
matched the same phrase, returned to idle, had one transfer of each kind,
and verified cleanup. Safari recorded one input event. The password field
excluded Foil in all three recorded checks.

Across 19 recorded speech trials, 16 matched the words. Two early matching
Safari trials lacked a fresh persisted receipt, leaving 14 fully corroborated
insertions. A separate early Reminders probe lost the field reference before
scoring and is excluded. Three Reminders trials returned different words
despite matching receipt lengths and transfer counts. A short speaker lead-in
preceded the final successful comparison. This sample cannot establish the
cause of the recognition misses or an accuracy rate for real users.

The blocked runs preserve the initial Safari startup race, a mismatched
draft left untouched by the runner, and two Notes navigation issues. The
test fields were subsequently cleared or verified empty and dismissed.
The final pass exercised the updated waits, element lookup and cleanup.
Messages needs a dedicated test thread. Mail was unavailable on this device.

### Repetition, interruption and automatic stopping

Use the same physical setup and one temporary Safari tab per command. Run
these commands sequentially. The noise option requires ffmpeg. The clean
sequence uses adjacent identical inputs to expose stale or duplicated edits.

```bash
results=$(mktemp -d)
python3 -B scripts/ios-dictation-matrix.py --output "$results/repeat.json" \
  --cases train train train train list list list list short number fast long
python3 -B scripts/ios-dictation-matrix.py --output "$results/noise.json" \
  --cases train train train short fast long --noise 20 10 5
python3 -B scripts/ios-dictation-matrix.py --output "$results/retest.json" \
  --interrupt discard dismiss home --recovery-case list-slow --cases train --noise 5
```

- Each interruption starts the actual keyboard microphone and stops during
  a long synthetic phrase. The harness uses Discard, dismisses the keyboard,
  or presses Home and reactivates Safari. Each requires zero field edits,
  unchanged idle storage, no matching transfers in the observation window,
  and a fresh dictation immediately afterward. This checks app and keyboard
  recovery without changing network settings. It does not simulate a call.
- With interruptions alone, ordinary Safari trials are skipped. Adding
  `--noise` runs the specified noise trials after the recovery pairs.
- Noise is seeded pink noise at the requested digital speech-to-noise ratio
  over the synthesized file, followed by five seconds of the same noise.
  The mix never increases the original file's peak. The ratio at the phone
  depends on speaker, microphone and room. The timing check requires insertion
  before noise playback ends. This measures the full path including Whisper
  and clock skew. It cannot isolate microphone stop time.
- Treat a word mismatch separately from input event count, receipt freshness,
  transfer count, and pause timing. Inspect the individual rows even when the
  overall exit status is nonzero.

### Larger reliability run on iPhone-preview

[Sanitized results](evidence/keyboard-mic/reliability.json) include six
sequential runs with the local Mac, including three blocked attempts.
Safari's disposable inputs recorded 23 single insertions across builds 29
and 30. Each had exactly one matching Wi-Fi and local Whisper transfer and a
fresh idle receipt. Seventeen matched the expected words. Four repetitions
of the notebook phrase at 175 words per minute and two noisy trials differed.
A separate digital control using the bundled runtime with Medium English
matched the notebook phrase at 135, 150 and 175 words per minute. This does
not identify where the acoustic recognition errors originated.

On build 29 the high-noise train test inserted about 9.4 seconds after
speech playback. Build 30 added a steady-background pause check after
stronger audio frames. Its one paired retest inserted in about 1.2 seconds
while noise continued. The recorder test also reproduces the old failure
without hardware. More devices and human speech are needed to characterize
premature stops.

All four scored interruptions (Discard, two dismissals and Home) had zero
edits and no matching transfers. The next four dictations all inserted
once and matched. The three password checks excluded Foil. The harness now
waits for the direct mic, refocuses only a verified empty fixture, and
allows for WDA's extended idle wait after app activation. Earlier blocks
remain visible in the receipts. The first Home timeout was unscored.
The network stayed connected. No network-loss recovery, incoming calls,
or Mac UI tests were run.

## Phase 2I Release sessions

Install the signed Release app with the production bundle and App Group. Run
`scripts/check-keyboard-release.sh "/path/to/Foil iOS.app"` first. Use a fresh
QR invitation, compare the numbers, approve on Mac and finish keyboard setup.
For a second pairing, keep the original approval until the new one works.

Start WDA and the USB forward as above. Hold the iPhone app icon and choose
**Start 5-Minute Mic**. Wait for **Keyboard ready**. A regular launch with no
live session should leave the mic off. Run the following from the iOS repo.

```bash
results=$(mktemp -d)
python3 -B scripts/ios-dictation-matrix.py --session --discard-only \
  --hosts safari reminders notes --output "$results/discard.json"
```

The silent check briefly starts the live iPhone microphone in each blank field
and immediately taps Discard. Use a quiet room. The app’s normal pause detector
remains active. The test requires a fresh Mac session, a new discarded request,
an unchanged blank field, readiness to retry and zero matching Mac audio
transfers. It also checks keyboard exclusion in Safari’s password field.
If an existing note is open, the ordinary Notes check stops. With Notes on
the visible Home Screen page, use `--hosts notes --notes-from-icon` with
`--session --discard-only` to create a fresh note via its quick action.

For an authorized audible pass, start a new session and run the same command
without `--discard-only`, adding `--cases train list` for a shorter Safari run.
In session mode two or more phrases exercise both kinds of Safari field.
When device automation runs slowly, split the work across sessions. For example,

```bash
python3 -B scripts/ios-dictation-matrix.py --session --hosts notes reminders \
  --native-case list-slow --output "$results/native.json"
python3 -B scripts/ios-dictation-matrix.py --session --hosts safari \
  --cases train short number slow --output "$results/safari.json"
```

This requires audible Mac speakers and sends stopped clips to the paired Mac.
Apply the same insertion, cleanup and local traffic checks as phase 2G.
End the session in Foil after testing or check that the session expires after
five minutes. Close WDA and the USB forward.
