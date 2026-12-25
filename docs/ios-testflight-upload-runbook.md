# iOS TestFlight Upload Runbook

See the [build 48 handoff](testflight-48.md) for long dictation and the [build 47 handoff](testflight-47.md) for the original public beta.
The [build 46 handoff](testflight-46.md) covers the last internal distribution. This page documents packaging and the earlier
upload procedure. A validation request transfers a package to Apple.
An upload can distribute a build to testers automatically.

## Account

- Foil Dictation, Apple ID `6777069277`, bundle `com.neonwatty.FoilIOS`.
- On December 22, 2026 Apple received internal-only `0.1.0 (46)`. Build 48 joined the approved public beta on December 25, 2026. Use a new number for the next upload.
  One internal group has all-build access. Check distribution before uploading.
- Keep credentials outside the repository. The upload and tester examples below
  are separate actions. Check existing groups and testers before creating any.

## Required Authentication

Use one of these authentication paths. Do not commit the values.

### API Key

Required values:

- API key ID
- issuer ID
- private key file `AuthKey_<api_key>.p8`

`altool` searches for private key files in:

- `./private_keys`
- `~/private_keys`
- `~/.private_keys`
- `~/.appstoreconnect/private_keys`
- `$API_PRIVATE_KEYS_DIR`

### Apple ID App Password

Required values:

- App Store Connect username
- app-specific password
- provider public ID if the account has multiple providers

The password can be supplied from keychain with:

```bash
xcrun altool --store-password-in-keychain-item <keychain_item_name> \
  -u <apple_id_email> \
  -p <app_specific_password>
```

Then commands can refer to:

```bash
-p @keychain:<keychain_item_name>
```

## Regenerate Archive And IPA

These commands prepare an external-capable export for build 48. For an internal-only
build set testFlightInternalTestingOnly to True and omit --external. Keep the
original export directory intact. The settings check reads the adjacent Xcode
plist, so also verify the IPA checksum before upload and confirm the actual
audience after processing in App Store Connect.

Run from the iOS repo. Generate a new local directory for each candidate.
Automatic provisioning can refresh profiles on the Apple developer team.

```bash
set -e
umask 077
mkdir -p build
out=$(mktemp -d "$PWD/build/TestFlight.XXXXXX")
python3 - "$out/ExportOptions.plist" <<'PYEND'
import plistlib, sys
with open(sys.argv[1], "wb") as handle:
    plistlib.dump(dict(method="app-store-connect", teamID="B3A6AN2HA4",
                       destination="export", signingStyle="automatic",
                       manageAppVersionAndBuildNumber=False, uploadSymbols=True,
                       testFlightInternalTestingOnly=False), handle)
PYEND
(cd FoiliOS && xcodegen generate)
xcodebuild archive -project FoiliOS/FoilIOS.xcodeproj -scheme FoilIOS \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$out/Foil.xcarchive"
xcodebuild -exportArchive -archivePath "$out/Foil.xcarchive" \
  -exportPath "$out/export" -exportOptionsPlist "$out/ExportOptions.plist" \
  -allowProvisioningUpdates
ipa="$out/export/Foil iOS.ipa"
python3 -B scripts/check-testflight.py "$ipa" --version 0.1.0 --build 48 --external
```

The package check requires the distribution-signed app and keyboard, matching
version and build, the shared App Group, privacy manifests, permission and
background keys, the in-app policy, both icon sizes and shortcut metadata.
The keyboard check for 48 requires the bundled WebKit recorder and permission keys, typing, keyboard switching and the session fallback. It verifies the pause picker in the containing app and the duration input in the recorder, and rejects the development launch link.
From build 39 onward, the verifier compares the rendered iPhone and iPad icons with the current catalog. Update the expected build with each release.

## Validate With API Key

```bash
xcrun altool --validate-app "$ipa" --type ios \
  --api-key "$ASC_KEY_ID" --api-issuer "$ASC_ISSUER_ID" --output-format json
```

## Upload With API Key

Only run after validation succeeds and the build upload side effect is intended:

```bash
xcrun altool --upload-app \
  -f "$ipa" \
  --type ios \
  --api-key <api_key_id> \
  --api-issuer <issuer_id>
```

## Check Uploaded Build Status

Use the delivery UUID returned by upload. Request plain text here. Xcode 27.3
failed to serialize a processing rejection as JSON during the build 37 run.
Check both build and import status. Neither an upload success message nor
a successful process exit alone establishes that Apple processed the IPA.

```bash
xcrun altool --build-status \
  --delivery-id "$DELIVERY_ID" \
  --api-key "$ASC_KEY_ID" \
  --api-issuer "$ASC_ISSUER_ID"
```

[Apple permits reuse of a failed build number](https://developer.apple.com/help/app-store-connect/reference/app-uploads/build-upload-statuses/).
Only retry after confirming a processing failure. Error 90626 on build 37
required changing the Siri intent description. The local check now tests the
description from the actual exported IPA.

## Export compliance

Review the shipping binary and use Apple's encryption questionnaire for
this build. Get an answer for this build before recording a declaration. See the [build 37 handoff](testflight-37.md) for implementation details.

## Historical group and upload examples for build 1

Create an internal group if none exists:

```bash
curl -X POST \
  -H "Authorization: Bearer <jwt>" \
  -H "Content-Type: application/json" \
  -d '{"data":{"type":"betaGroups","attributes":{"name":"Foil Internal Testers","isInternalGroup":true,"feedbackEnabled":true},"relationships":{"app":{"data":{"type":"apps","id":"6777069277"}}}}}' \
  "https://api.appstoreconnect.apple.com/v1/betaGroups"
```

Attach the uploaded build to the group:

```bash
curl -X POST \
  -H "Authorization: Bearer <jwt>" \
  -H "Content-Type: application/json" \
  -d '{"data":[{"type":"builds","id":"b6ee56d7-a91a-4183-9552-0a725a77d46e"}]}' \
  "https://api.appstoreconnect.apple.com/v1/betaGroups/<group_id>/relationships/builds"
```

Historical group receipt for build 1

- group name: `Foil Internal Testers`
- group ID: `bcca568d-167d-44cb-b952-a410e9c9e10f`
- attached build ID: `b6ee56d7-a91a-4183-9552-0a725a77d46e`
- group build count: `1`
- group tester count: `1`
- tester state: `INVITED`

## Validate With Apple ID App Password

```bash
xcrun altool --validate-app \
  -f "$ipa" \
  --type ios \
  -u <apple_id_email> \
  -p @keychain:<keychain_item_name> \
  --provider-public-id <provider_public_id>
```

## Upload With Apple ID App Password

Only run after validation succeeds and the build upload side effect is intended:

```bash
xcrun altool --upload-app \
  -f "$ipa" \
  --type ios \
  -u <apple_id_email> \
  -p @keychain:<keychain_item_name> \
  --provider-public-id <provider_public_id>
```

## Historical build 1 receipt

Claim: Foil iOS can be validated and uploaded to App Store Connect/TestFlight
from this machine.

Strongest realistic failure mode: local archive/export works, but App Store
Connect rejects the package because the app record, authentication, icon
catalog, signing, version metadata, or upload pipeline is still wrong.

Evidence:

- `xcrun altool --list-apps --filter-bundle-id com.neonwatty.FoilIOS ...`
  returned App Store Connect app `6777069277`, name `Foil Dictation`.
- Local IPA inspection found `CFBundleIconName => AppIcon`, bundle ID
  `com.neonwatty.FoilIOS`, version `0.1.0`, build `1`,
  `AppIcon60x60@2x.png`, `AppIcon76x76@2x~ipad.png`, and `Assets.car`.
- `xcrun altool --validate-app ...` reported `VERIFY SUCCEEDED with no errors`.
- `xcrun altool --upload-app ...` reported `UPLOAD SUCCEEDED with no errors`
  and delivery UUID `b6ee56d7-a91a-4183-9552-0a725a77d46e`.
- `xcrun altool --build-status --delivery-id b6ee56d7-a91a-4183-9552-0a725a77d46e ...`
  reported `build-status: VALID`, `import-status: VALID`,
  `is-on-app-store-connect: true`, and `uses-non-exempt-encryption: false`.
- App Store Connect API `PATCH /v1/builds/b6ee56d7-a91a-4183-9552-0a725a77d46e`
  accepted `usesNonExemptEncryption: false`.
- App Store Connect API reported `internalBuildState:
  READY_FOR_BETA_TESTING`.
- App Store Connect API created internal group `Foil Internal Testers` and
  attached the uploaded build to it.
- WDA confirmed the preview phone's App Store account, and App Store Connect API
  created a matching beta tester directly in `Foil Internal Testers`.
- App Store Connect API reported the group has one attached build and one beta
  tester in `INVITED` state.
- `devicectl` found App Store installed but not TestFlight on `iPhone-preview`;
  opening the TestFlight App Store listing reached an Apple Account password
  prompt.

The original sign-in issue was resolved before the [build 37 installation](testflight-37.md).
