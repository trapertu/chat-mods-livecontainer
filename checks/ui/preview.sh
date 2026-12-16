#!/usr/bin/env bash
set -euo pipefail

root="$PWD"
build="$RUNNER_TEMP/preview"
out="$RUNNER_TEMP/editor-captures"
app="$build/Editors.app"
bundle=org.chatmods.editorcheck
svg="$RUNNER_TEMP/renderer/submodules/Svg"
headers="$svg/LegacyImpl/PublicHeaders"
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
target=arm64-apple-ios15.0-simulator
mkdir -p "$app" "$out"
python3 checks/ui/sources.py "$build/src"
src="$build/src/submodules"

cat > "$headers/module.modulemap" <<'MODULE'
module LegacyImpl {
    header "Svg/Svg.h"
    export *
}
MODULE
cc=(xcrun --sdk iphonesimulator clang -isysroot "$sdk" -target "$target" -I"$headers" -fmodules)
"${cc[@]}" -fobjc-arc -c "$svg/LegacyImpl/Sources/Svg.m" -o "$build/SvgLegacy.o"
"${cc[@]}" -c "$svg/LegacyImpl/Sources/nanosvg.c" -o "$build/nanosvg.o"
swift=(xcrun --sdk iphonesimulator swiftc -sdk "$sdk" -target "$target" -swift-version 5 -parse-as-library -I "$build" -I "$headers")
module() {
    local name="$1"
    shift
    "${swift[@]}" -whole-module-optimization -emit-object -emit-module -module-name "$name" \
        -emit-module-path "$build/$name.swiftmodule" "$@" -o "$build/$name.o"
}
module Svg "$svg/Sources/Svg.swift"
module Display "$src/Display/Source/ChatModsInterfaceIcons.swift" "$src/Display/Source/Navigation/ChatModsSplitLayout.swift"
module TelegramUIPreferences "$src/TelegramUIPreferences/Sources/ChatModsAppearance.swift"
"${swift[@]}" -module-name EditorCheck "$root/checks/ui/Host.swift" \
    "$src"/SettingsUI/Sources/*.swift "$src"/GalleryUI/Sources/Items/*.swift \
    "$build"/*.o -o "$app/Editors"
cp checks/ui/Info.plist branding/ExteraInterfaceIcons.plist "$app/"
plutil -lint "$app/Info.plist"
codesign --force --sign - "$app"

xcrun simctl list devices available -j > "$build/devices.json"
udid="$(python3 - "$build/devices.json" <<'PY'
import json, re, sys
devices = json.load(open(sys.argv[1]))["devices"]
phones = []
for key, items in devices.items():
    # Recent runtimes can include a hardware suffix, such as iPhone19,1.
    match = re.search(r"iOS-(\d+(?:-\d+)*)", key)
    if not match:
        continue
    version = tuple(map(int, match.group(1).split("-")))
    for item in items:
        if item.get("isAvailable") and item["name"].startswith("iPhone"):
            phones.append((version, item["name"], item["udid"]))
if phones:
    print(max(phones, key=lambda x: (x[0], x[1] in ("iPhone 18 Pro", "iPhone 17 Pro"), x[1]))[2])
PY
)"
if [[ -z "$udid" ]]; then
    xcrun simctl list runtimes
    runtime="$(xcrun simctl list runtimes -j | python3 -c 'import json,sys; print(max((r for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS-" in r["identifier"]), key=lambda r: tuple(map(int,r["version"].split("."))))["identifier"])')"
    udid="$(xcrun simctl create EditorPreview com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "$runtime")"
fi
xcrun simctl bootstatus "$udid" -b
xcrun simctl list devices | grep "$udid"
xcrun simctl install "$udid" "$app"
data="$(xcrun simctl get_app_container "$udid" "$bundle" data)/Documents"
mkdir -p "$data"
rec=""
finish() {
    if [[ -n "$rec" ]]; then
        kill -INT "$rec" 2>/dev/null || true
        wait "$rec" || true
    fi
    if [[ -f "$data/report.txt" ]]; then cp "$data/report.txt" "$out/"; cat "$data/report.txt"; fi
}
trap finish EXIT
xcrun simctl io "$udid" recordVideo --codec=h264 --force "$out/editors.mp4" > "$out/recorder.log" 2>&1 &
rec=$!
for i in {1..100}; do
    if grep -q 'Recording started' "$out/recorder.log"; then break; fi
    kill -0 "$rec" || { cat "$out/recorder.log"; exit 1; }
    sleep 0.1
done
xcrun simctl launch "$udid" "$bundle" -AppleLanguages '(ru)' -AppleLocale ru_RU
previous=""
for i in {1..800}; do
    stage="$(cat "$data/stage.txt" 2>/dev/null || true)"
    case "$stage" in
        done) exit 0 ;;
        failed) echo "::error::Editor check failed"; exit 1 ;;
        [0-9][0-9]-*)
            if [[ "$previous" != "$stage" && "$stage" =~ ^[0-9][0-9]-[a-z]+$ ]]; then
                echo "Capturing $stage"
                xcrun simctl io "$udid" screenshot "$out/$stage.png"
                previous="$stage"
                touch "$data/ack-$stage"
            fi
            ;;
    esac
    sleep 0.15
done
xcrun simctl io "$udid" screenshot "$out/timeout.png" || true
echo "::error::Simulator did not complete the editor sequence"
exit 1
