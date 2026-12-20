#!/usr/bin/env bash
# Run the shipping controller with a virtual clock and deterministic RPC replies.
set -euo pipefail
tmp="$(mktemp -d "$RUNNER_TEMP/ayu-offline.XXXXXXXX")"
src=Telegram-iOS/submodules/TelegramCore/Sources/TelegramEngine/Messages
sed -e '/^import Postbox$/d' -e '/^import SwiftSignalKit$/d' -e '/^internal import TelegramApi$/d' -e '/^import MtProtoKit$/d' \
    "$src/ChatModsOfflineController.swift" > "$tmp/Controller.swift"
swiftc "$src/ChatModsGhostSettings.swift" "$tmp/Controller.swift" \
    checks/ayu/offline/Transport.swift checks/ayu/offline/main.swift -o "$tmp/check"
"$tmp/check"
