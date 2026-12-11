#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 2 ]]; then
    echo "Usage: bash scripts/build-ipa.sh SOURCE_DIR OUTPUT_IPA" >&2
    exit 2
fi

if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
    echo "Building this target requires macOS on Apple Silicon with Xcode." >&2
    exit 2
fi

archive="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
temp_dir="$(mktemp -d)"
trap 'rm -rf -- "$temp_dir"' EXIT

cd "$1"

python3 - "$temp_dir/telegram-config.json" <<'PY'
import json
import os
from pathlib import Path
import re
import sys

api_id = os.environ.get("TELEGRAM_API_ID", "")
api_hash = os.environ.get("TELEGRAM_API_HASH", "")
if api_id or api_hash:
    if not re.fullmatch(r"[1-9][0-9]{0,9}", api_id) or int(api_id) > 2_147_483_647 or not re.fullmatch(r"[0-9a-fA-F]{32}", api_hash):
        sys.exit("Set both TELEGRAM_API_ID and TELEGRAM_API_HASH to valid app credentials.")
else:
    print("Using placeholders for a compile-only build. Telegram login requires app credentials.")
    api_id, api_hash = "0", "0" * 32

config = json.loads(Path("build-system/template_minimal_development_configuration.json").read_text())
config.update(
    bundle_id="org.chatmods.client",
    api_id=api_id,
    api_hash=api_hash,
    team_id="0000000000",
    is_internal_build="false",
    app_specific_url_scheme="chatmods",
)
Path(sys.argv[1]).write_text(json.dumps(config), encoding="utf-8")
PY

python3 build-system/Make/Make.py build \
    --configurationPath "$temp_dir/telegram-config.json" \
    --xcodeManagedCodesigning \
    --unsignedDeviceIPA \
    --configuration debug_arm64 \
    --buildNumber "${GITHUB_RUN_NUMBER:-1}"

ipa="bazel-bin/Telegram/Telegram.ipa"
ditto -x -k "$ipa" "$temp_dir"
apps=("$temp_dir/Payload/"*.app)
if [[ ${#apps[@]} != 1 || ! -d "${apps[0]}" ]]; then
    echo "Expected one app bundle in the IPA." >&2
    exit 1
fi

app="${apps[0]}"
executable="$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$app/Info.plist")"
local_data="$(/usr/libexec/PlistBuddy -c 'Print ChatModsLocalAppData' "$app/Info.plist")"
extensions=("$app/PlugIns/"*.appex)
if [[ "$local_data" != true || -d "${extensions[0]}" ]]; then
    echo "Expected local app data and no bundled extensions in the IPA." >&2
    exit 1
fi
xcrun lipo -verify_arch arm64 "$app/$executable"
xcrun vtool -show-build "$app/$executable" | tee "$temp_dir/build-version.txt"
grep -Eq '^[[:space:]]*platform[[:space:]]+IOS[[:space:]]*$' "$temp_dir/build-version.txt"
cp "$ipa" "$archive"
