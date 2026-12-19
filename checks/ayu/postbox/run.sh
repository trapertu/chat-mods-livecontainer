#!/usr/bin/env bash
# Exercise PreferencesEntry with the actual Postbox containers from the pinned
# checkout. This is separate from the JSON migration and settings logic tests.
set -euo pipefail
tmp="$(mktemp -d "$RUNNER_TEMP/ayu-postbox.XXXXXXXX")"
sources=Telegram-iOS/submodules
pb="$sources/Postbox/Sources"
hash="$sources/MurMurHash32"
mkdir -p "$tmp/include/MurMurHash32"
cp "$hash/PublicHeaders/MurMurHash32/MurMurHash32.h" "$tmp/include/MurMurHash32/"
printf '%s\n' 'module MurMurHash32 { header "MurMurHash32/MurMurHash32.h" export * }' > "$tmp/include/module.modulemap"
xcrun clang -I"$tmp/include" -fobjc-arc -c "$hash/Sources/MurMurHash32.m" -o "$tmp/hash.o"
swiftc -I "$tmp/include" "$tmp/hash.o" \
    "$pb/Coding.swift" "$pb/PreferencesEntry.swift" "$pb/PostboxLogging.swift" \
    "$pb"/Utils/Encoder/*.swift "$pb"/Utils/Decoder/*.swift \
    "$sources/TelegramCore/Sources/TelegramEngine/Messages/ChatModsGhostSettings.swift" \
    checks/ayu/postbox/Support.swift checks/ayu/postbox/main.swift -o "$tmp/check"
"$tmp/check"
