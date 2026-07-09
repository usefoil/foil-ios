# Apple Agent Kit Physical Adopter

Foil iOS uses Apple Agent Kit for the manual, approved physical-device readiness lane.
The checked-in workflows are reusable AAK templates rendered from a private adapter;
the adapter itself stays in `APPLE_AGENT_KIT_ADAPTER_JSON`.

## Current Scope

- `ios-device-lab-health.yml` proves the shared device lane is healthy.
- `ios-physical-device.yml` exposes only `mode=readiness`.
- The physical workflow keeps `require_lab_health` enabled by default.
- The workflows pin Apple Agent Kit to `578d50c5115a26ff596672f5102eab7370e6b66f`.
- The receipt bridge is `scripts/aak-ios-physical-receipt.py`.

The readiness lane must not install or launch Foil, start WDA/Appium sessions, take
screenshots, publish raw device inventory, publish local paths, or upload raw logs.
It writes sanitized AAK receipts and, for readiness, one hash-verified sanitized log.

## Private Adapter Requirements

The secret adapter must include:

- `ci.appleAgentKitRef` set to `578d50c5115a26ff596672f5102eab7370e6b66f`.
- `ci.physicalRunnerLabels` matching the approved self-hosted physical runner.
- `platforms.ios.physicalDeviceName` for the approved preview phone.
- `physicalDevice.deviceAlias` as an opaque alias.
- `physicalDevice.labHealthCommand` set to `python3 scripts/aak-ios-physical-receipt.py lab-health`.
- `physicalDevice.readinessCommand` set to `python3 scripts/aak-ios-physical-receipt.py readiness`.
- `physicalDevice.privateEnv.FOIL_IOS_WDA_URL` set only when the approved WDA endpoint is not reachable through the default localhost tunnel.
- `physicalDevice.labHealthReceiptPath` set to `artifacts/ios-device-lab-health/ios-device-lab-health.receipt.json`.
- `physicalDevice.receiptPath` set to `artifacts/ios-physical-device/ios-physical-device.receipt.json`.
- `physicalDevice.allowedEvidence` containing `hashes`.
- `physicalDevice.allowedArtifactGlobs` allowing the physical receipt and sanitized readiness log.

Do not add provider keys, signing secrets, raw device identifiers, account content,
or private local paths to committed files.

## Dry Proof

Before dispatching the physical workflow, materialize the private adapter outside
the repo and run:

```bash
python3 /path/to/apple-agent-kit/scripts/aak.py prove-ios-physical-adopter \
  --adapter /path/to/private-adapter.json \
  --repo . \
  --mode readiness \
  --json
```

Expected result: `ok: true`, `physical_device_actions: false`, and all workflow
assertions true.

## Dispatch

Use `ios-physical-device.yml` manually with:

- `approval`: `ios-physical-device`
- `mode`: `readiness`
- `require_lab_health`: `true`
- `approval_ref`: an opaque sanitized approval id

The same approval reference is used for lab-health and physical-readiness receipt
validation. If lab health fails or writes a failed receipt, physical readiness is
not prepared.
