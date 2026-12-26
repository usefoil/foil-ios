#!/bin/bash
# Inspect the embedded extension, independently of build settings.
set -euo pipefail
app=${1:?Pass the path to the signed Release iOS app}
keyboard="$app/PlugIns/Foil Keyboard.appex"
plist="$keyboard/Info.plist"
binary="$keyboard/$(plutil -extract CFBundleExecutable raw "$plist")"
codesign --verify --strict --deep "$app"
codesign --verify --strict "$keyboard"
action=$(plutil -extract UIApplicationShortcutItems.0.UIApplicationShortcutItemType raw "$app/Info.plist")
[[ "$action" == "com.neonwatty.FoilIOS.start-mic-session" ]]
grep -qF 'StartFoilSession' "$app/Metadata.appintents/extract.actionsdata"
for part in "$app" "$keyboard"; do
    codesign -d --entitlements - "$part" 2>/dev/null | grep -F 'group.com.neonwatty.FoilIOS' >/dev/null
done
for key in NSMicrophoneUsageDescription NSLocalNetworkUsageDescription; do
    [[ -n "$(plutil -extract "$key" raw "$plist")" ]] || { echo "Missing $key" >&2; exit 1; }
done
[[ "$(plutil -extract NSBonjourServices.0 raw "$plist")" == "_foil-dict._tcp" ]]
cmp "$(dirname "$0")/../FoiliOS/FoilKeyboard/Record.html" "$keyboard/Record.html"
grep -qF 'window.foilPauseSeconds' "$keyboard/Record.html"
strings "$app/$(plutil -extract CFBundleExecutable raw "$app/Info.plist")" | grep -F 'foil-dictation-pause' >/dev/null
otool -L "$binary" | grep -F 'WebKit.framework' >/dev/null
symbols=$(strings "$binary")
if grep -E 'foil-keyboard-session-link|foilios://|SessionLink' <<<"$symbols" >/dev/null; then
    echo "Development app launch link in Release" >&2
    exit 1
fi
for id in foil-typing-hint foil-typing-next-keyboard foil-keyboard-next foil-use-session foil-keyboard-recorder foil-keyboard-start foilPauseSeconds \
    foil-keyboard-options foil-keyboard-layout foil-keyboard-flip foil-keyboard-recents foil-keyboard-copy foil-keyboard-elapsed; do
    grep -F "$id" <<<"$symbols" >/dev/null || { echo "Missing $id" >&2; exit 1; }
done
echo "PASS signed keyboard, App Group, bundled recorder, session fallback, typing and keyboard switch. No app launch link."
