#!/usr/bin/env python3
"""Check a locally exported Foil App Store IPA without uploading it."""
import argparse
import hashlib
import json
import re
import plistlib
from pathlib import Path
import subprocess
import tempfile

TEAM = "B3A6AN2HA4"
BUNDLE = "com.neonwatty.FoilIOS"
GROUP = "group." + BUNDLE


def require(value, reason):
    if not value:
        raise SystemExit("FAIL " + reason)


def plist(path):
    return plistlib.loads(path.read_bytes())


def check_bundle(part, identifier, version, build):
    info = plist(part / "Info.plist")
    require(info["CFBundleIdentifier"] == identifier, "bundle identifier")
    require(info["CFBundleShortVersionString"] == version and info["CFBundleVersion"] == build,
            f"{identifier} does not match {version} ({build})")
    entitlements = plistlib.loads(subprocess.check_output(
        ["codesign", "-d", "--entitlements", "-", "--xml", part], stderr=subprocess.DEVNULL))
    require(entitlements.get("application-identifier") == TEAM + "." + identifier, "signed identifier")
    require(entitlements.get("com.apple.security.application-groups") == [GROUP], "App Group")
    require(not entitlements.get("get-task-allow") and entitlements.get("beta-reports-active") is True,
            "TestFlight distribution entitlements")
    privacy = plist(part / "PrivacyInfo.xcprivacy")
    require(privacy.get("NSPrivacyTracking") is False, "tracking setting")
    defaults = [r for r in privacy["NSPrivacyAccessedAPITypes"]
                if r["NSPrivacyAccessedAPIType"] == "NSPrivacyAccessedAPICategoryUserDefaults"]
    require(len(defaults) == 1 and set(defaults[0]["NSPrivacyAccessedAPITypeReasons"]) == {"CA92.1", "1C8F.1"},
            "preferences privacy reasons")
    return info


def check(app, version, build):
    subprocess.run([Path(__file__).with_name("check-keyboard-release.sh").resolve(), app], check=True)
    info = check_bundle(app, BUNDLE, version, build)
    # Apple accepted validation but rejected processing with 90626.
    # Inspect the exported Siri text itself, independently of Swift source.
    actions = json.loads((app / "Metadata.appintents/extract.actionsdata").read_bytes())["actions"]
    require("StartFoilSession" in actions, "missing session shortcut")
    for name, action in actions.items():
        description = action.get("descriptionMetadata", {}).get("descriptionText", {})
        if name == "StartFoilSession":
            require(description.get("key"), "missing session description")
        require(not re.search(r"\bmac\b", json.dumps(description), re.IGNORECASE),
                f"Siri support 90626 in {name} description")
    keyboard = app / "PlugIns" / "Foil Keyboard.appex"
    ext = check_bundle(keyboard, BUNDLE + ".Keyboard", version, build)["NSExtension"]
    require(ext["NSExtensionPointIdentifier"] == "com.apple.keyboard-service" and
            ext["NSExtensionAttributes"]["RequestsOpenAccess"] is True, "keyboard configuration")
    require(info["CFBundleIconName"] == "AppIcon", "icon name")
    for resource in ["Assets.car", "AppIcon60x60@2x.png", "AppIcon76x76@2x~ipad.png", "PrivacyPolicy.txt"]:
        require((app / resource).stat().st_size > 0, resource)
    policy = (app / "PrivacyPolicy.txt").read_bytes()
    source = Path(__file__).resolve().parent.parent / "FoiliOS/FoilIOSApp/PrivacyPolicy.txt"
    require(policy == source.read_bytes(), "stale offline privacy policy")
    require(all(term in policy for term in (b"WebKit", b"Keychain", b"Dictate in place", b"Use app")),
            "missing keyboard microphone or fallback disclosure")
    if version != "0.1.0" or int(build) >= 39:
        icons = Path(__file__).with_name("check-app-icons.swift").resolve()
        result = subprocess.run(["xcrun", "swift", icons, app])
        require(result.returncode == 0, "app icon comparison")
    for key in ["NSCameraUsageDescription", "NSLocalNetworkUsageDescription", "NSMicrophoneUsageDescription"]:
        require(info.get(key, "").strip(), key)
    require(info["UIBackgroundModes"] == ["audio"] and "_foil-dict._tcp" in info["NSBonjourServices"],
            "session audio and local discovery")
    require(not any(path.suffix in {".m4a", ".p8", ".p12", ".aiff", ".wav", ".xctest"} for path in app.rglob("*")),
            "unexpected test material or signing key")
    print(f"PASS distribution signing, privacy, resources and identities for {version} ({build})")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--external", action="store_true",
                        help="Check Xcode's adjacent ExportOptions.plist for external testing")
    args = parser.parse_args()
    if args.external:
        export = args.ipa.with_name("ExportOptions.plist")
        require(export.is_file(), "missing ExportOptions.plist beside IPA")
        options = plist(export)
        require(options.get("method") == "app-store-connect"
                and options.get("destination") == "export"
                and options.get("testFlightInternalTestingOnly") is False,
                "expected an explicit external-capable App Store Connect export")
        print("PASS external TestFlight export settings")
    with tempfile.TemporaryDirectory() as directory:
        subprocess.run(["ditto", "-x", "-k", args.ipa, directory], check=True)
        check(Path(directory) / "Payload" / "Foil iOS.app", args.version, args.build)
    print("SHA-256", hashlib.sha256(args.ipa.read_bytes()).hexdigest())
