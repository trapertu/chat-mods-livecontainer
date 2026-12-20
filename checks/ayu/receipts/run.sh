#!/usr/bin/env bash
# Compile the production action and RPC code against a deterministic
# transport. No credentials, account, network access or messages are needed.
set -euo pipefail
tmp="$(mktemp -d "$RUNNER_TEMP/ayu-receipts.XXXXXXXX")"
src=Telegram-iOS/submodules/TelegramCore/Sources/TelegramEngine/Messages
sed -n '/^struct ChatModsActionRead {$/,/^}$/p' "$src/ChatModsHistory.swift" > "$tmp/Action.swift"
sed -e '/^import Postbox$/d' -e '/^import SwiftSignalKit$/d' -e '/^internal import TelegramApi$/d' \
    "$src/ChatModsReadReceipts.swift" > "$tmp/Sender.swift"
swiftc "$src/ChatModsGhostSettings.swift" "$tmp/Action.swift" "$tmp/Sender.swift" \
    checks/ayu/receipts/Store.swift checks/ayu/receipts/Transport.swift \
    checks/ayu/receipts/main.swift -o "$tmp/check"
"$tmp/check"
