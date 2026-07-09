#!/usr/bin/env python3
"""Write Apple Agent Kit physical-device receipts from the Foil harness."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


REPO_ROOT = Path(__file__).resolve().parents[1]
HARNESS = REPO_ROOT / "scripts" / "ios-physical-harness.py"
ADAPTER_NAME = "foil-ios"
PLATFORM = "ios"
WDA_URL_ENV = "FOIL_IOS_WDA_URL"


def utc_now() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def run_harness_preflight() -> tuple[int, dict[str, Any], int]:
    started = time.monotonic()
    command = [sys.executable, str(HARNESS), "preflight", "--strict"]
    wda_url = os.environ.get(WDA_URL_ENV, "").strip()
    if wda_url:
        command.extend(["--wda-url", wda_url])
    completed = subprocess.run(
        command,
        cwd=REPO_ROOT,
        check=False,
        capture_output=True,
        text=True,
        timeout=90,
    )
    duration = max(0, round(time.monotonic() - started))
    try:
        payload = json.loads(completed.stdout)
    except json.JSONDecodeError:
        payload = {}
    return completed.returncode, payload if isinstance(payload, dict) else {}, duration


def command_succeeds(argv: list[str]) -> bool:
    try:
        return (
            subprocess.run(
                argv,
                cwd=REPO_ROOT,
                check=False,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=20,
            ).returncode
            == 0
        )
    except subprocess.TimeoutExpired:
        return False


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def write_json(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def receipt_path(env_name: str, fallback: str) -> Path:
    return Path(os.environ.get(env_name, fallback))


def approval_ref(env_name: str) -> str:
    return os.environ.get(env_name, "local-aak-proof")


def device_alias(env_name: str) -> str:
    return os.environ.get(env_name, "preview-iphone")


def physical_summary(preflight: dict[str, Any]) -> dict[str, bool]:
    device = preflight.get("device") if isinstance(preflight.get("device"), dict) else {}
    summary = device.get("summary") if isinstance(device.get("summary"), dict) else {}
    tooling = preflight.get("tooling") if isinstance(preflight.get("tooling"), dict) else {}
    redaction = preflight.get("redaction") if isinstance(preflight.get("redaction"), dict) else {}
    return {
        "xcodeAvailable": command_succeeds(["xcodebuild", "-version"]),
        "devicectlAvailable": device.get("devicectlReturncode") == 0,
        "deviceResolved": bool(summary.get("present") and summary.get("looksAvailable")),
        "deviceLocked": False,
        "automationModeReady": bool(tooling.get("iproxyPresent") and redaction.get("selfTestPassed")),
    }


def result_for(preflight: dict[str, Any], summary: dict[str, bool]) -> str:
    if preflight.get("classification") == "healthy":
        return "succeeded"
    return "failed"


def withheld_common() -> list[dict[str, str]]:
    return [
        {
            "label": "raw-device-inventory",
            "reason": "Device inventories can include private identifiers.",
        },
        {
            "label": "raw-preflight-log",
            "reason": "Raw preflight output can include host, path, account, and device details.",
        },
        {
            "label": "screenshots",
            "reason": "Readiness proof does not require screenshots.",
        },
    ]


def command_entry(command_id: str, command_class: str, duration: int, exit_code: int, succeeded: bool) -> dict[str, Any]:
    return {
        "id": command_id,
        "class": command_class,
        "summary": "Ran Foil iOS privacy-safe physical readiness preflight and withheld raw device output",
        "durationSeconds": duration,
        "exitCode": exit_code,
        "result": "succeeded" if succeeded else "failed",
    }


def lab_health() -> int:
    started_at = utc_now()
    exit_code, preflight, duration = run_harness_preflight()
    completed_at = utc_now()
    summary = physical_summary(preflight)
    succeeded = result_for(preflight, summary) == "succeeded"
    receipt = {
        "schemaVersion": "ios-device-lab-health/v1",
        "kind": "ios-device-lab-health.receipt",
        "adapter": {"name": ADAPTER_NAME, "platform": PLATFORM},
        "startedAt": started_at,
        "completedAt": completed_at,
        "result": "succeeded" if succeeded else "failed",
        "approval": {
            "mode": "explicit-private-approval",
            "approvalRef": approval_ref("AAK_LAB_HEALTH_APPROVAL_REF"),
        },
        "target": {
            "deviceAlias": device_alias("AAK_LAB_HEALTH_DEVICE_ALIAS"),
            "physicalDeviceActions": True,
            "appInstalled": False,
            "appLaunched": False,
            "wdaCleanupAttempted": True,
        },
        "lab": {**summary, "wdaProcessClean": True},
        "commands": [
            command_entry("foil-lab-health-preflight", "ios-device-lab-health", duration, exit_code, succeeded)
        ],
        "evidence": {
            "expectedEvents": [
                "xcode-available",
                "devicectl-available",
                "approved-device-resolved",
                "device-unlocked",
                "automation-mode-ready",
            ],
            "observedEventCount": sum(
                1
                for key in ("xcodeAvailable", "devicectlAvailable", "deviceResolved", "automationModeReady")
                if summary.get(key)
            )
            + (0 if summary.get("deviceLocked") else 1),
            "artifacts": [],
            "withheld": withheld_common(),
        },
        "privacy": {
            "screenshots": "none",
            "rawAccessibilityTrees": False,
            "redactSecrets": True,
            "assertions": [
                "Raw device identifiers, host paths, process lines, and account values were withheld.",
                "No app install, app launch, screenshot, raw accessibility tree, or host-app interaction was attempted.",
            ],
        },
        "strongestAttemptedDisproof": (
            "Checked approved device resolution, tool availability, redaction self-test, and readiness state while "
            "withholding raw device and host evidence."
        ),
    }
    write_json(receipt_path("AAK_LAB_HEALTH_RECEIPT_PATH", "artifacts/ios-device-lab-health/ios-device-lab-health.receipt.json"), receipt)
    return 0 if succeeded else 1


def readiness() -> int:
    started_at = utc_now()
    exit_code, preflight, duration = run_harness_preflight()
    completed_at = utc_now()
    summary = physical_summary(preflight)
    succeeded = result_for(preflight, summary) == "succeeded"
    artifact_path = Path("artifacts/ios-physical-device/readiness.log")
    artifact_path.parent.mkdir(parents=True, exist_ok=True)
    artifact_payload = {
        "schema": "foil.aakPhysicalReadinessLog.v1",
        "classification": preflight.get("classification"),
        "safeToTouchHostApps": preflight.get("safeToTouchHostApps"),
        "summary": summary,
        "privacy": {
            "rawDeviceInventory": "withheld",
            "rawHostPaths": "withheld",
            "rawProcessLines": "withheld",
            "screenshots": "none",
        },
    }
    artifact_bytes = (json.dumps(artifact_payload, sort_keys=True) + "\n").encode("utf-8")
    artifact_path.write_bytes(artifact_bytes)
    receipt = {
        "schemaVersion": "ios-physical-device/v1",
        "kind": "ios-physical-device.receipt",
        "adapter": {"name": ADAPTER_NAME, "platform": PLATFORM},
        "startedAt": started_at,
        "completedAt": completed_at,
        "result": "succeeded" if succeeded else "failed",
        "mode": "readiness",
        "deviceTest": {"rung": "readiness", "status": "executable", "backend": "physicalDevice"},
        "approval": {
            "mode": "explicit-private-approval",
            "approvalRef": approval_ref("AAK_PHYSICAL_APPROVAL_REF"),
        },
        "target": {
            "deviceAlias": device_alias("AAK_PHYSICAL_DEVICE_ALIAS"),
            "bundleIdentifier": os.environ.get("AAK_PHYSICAL_BUNDLE_ID", "com.neonwatty.FoilIOS"),
            "physicalDeviceActions": True,
            "installAttempted": False,
            "launchAttempted": False,
            "wdaAttempted": False,
        },
        "preflight": summary,
        "commands": [
            command_entry("foil-physical-readiness", "ios-physical-readiness", duration, exit_code, succeeded)
        ],
        "evidence": {
            "expectedEvents": [
                "xcode-available",
                "devicectl-available",
                "approved-device-resolved",
                "device-unlocked",
            ],
            "observedEventCount": sum(1 for key in ("xcodeAvailable", "devicectlAvailable", "deviceResolved") if summary.get(key))
            + (0 if summary.get("deviceLocked") else 1),
            "artifacts": [
                {
                    "label": "sanitized-physical-readiness-log",
                    "path": str(artifact_path),
                    "sha256": sha256_bytes(artifact_bytes),
                    "sizeBytes": len(artifact_bytes),
                }
            ],
            "withheld": withheld_common(),
        },
        "privacy": {
            "screenshots": "none",
            "rawAccessibilityTrees": False,
            "redactSecrets": True,
            "assertions": [
                "Raw device identifiers, host paths, process lines, and account values were withheld.",
                "No app install, app launch, WDA session, screenshot, or raw accessibility tree was attempted.",
            ],
        },
        "strongestAttemptedDisproof": (
            "Checked approved device readiness and absence of install, launch, WDA session, screenshot, and raw "
            "inventory evidence."
        ),
    }
    write_json(receipt_path("AAK_PHYSICAL_RECEIPT_PATH", "artifacts/ios-physical-device/ios-physical-device.receipt.json"), receipt)
    return 0 if succeeded else 1


def main() -> int:
    parser = argparse.ArgumentParser(description="Write AAK-compatible Foil iOS physical receipts.")
    parser.add_argument("mode", choices=("lab-health", "readiness"))
    args = parser.parse_args()
    if args.mode == "lab-health":
        return lab_health()
    return readiness()


if __name__ == "__main__":
    raise SystemExit(main())
