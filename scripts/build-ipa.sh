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
scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
build_command=(build-system/Make/Make.py)
if [[ -n "${CHAT_MODS_BAZEL_CACHE_DIR:-}" ]]; then
    mkdir -p -- "$CHAT_MODS_BAZEL_CACHE_DIR"
    cache_dir="$(cd "$CHAT_MODS_BAZEL_CACHE_DIR" && pwd)"
    build_command+=(--cacheDir "$cache_dir")
fi
temp_dir="$(mktemp -d)"
trap 'rm -rf -- "$temp_dir"' EXIT

cd "$1"

python3 - "$temp_dir/telegram-config.json" <<'PY'
import json
import os
from pathlib import Path
import re
import sys

login_mode = os.environ.get("CHAT_MODS_LOGIN_MODE", "registered-app")
if login_mode == "test-login":
    example = Path("build-system/example-configuration/variables.bzl").read_text(encoding="utf-8")
    values = dict(re.findall(r'^telegram_(api_id|api_hash)\s*=\s*"([^"]+)"\s*$', example, re.MULTILINE))
    api_id = values.get("api_id", "")
    api_hash = values.get("api_hash", "")
    print("Using the upstream Telegram sample app for a private login test.")
elif login_mode == "registered-app":
    api_id = os.environ.get("TELEGRAM_API_ID", "")
    api_hash = os.environ.get("TELEGRAM_API_HASH", "")
else:
    sys.exit("Set CHAT_MODS_LOGIN_MODE to test-login or registered-app.")

if not re.fullmatch(r"[1-9][0-9]{0,9}", api_id) or int(api_id) > 2_147_483_647 or not re.fullmatch(r"[0-9a-fA-F]{32}", api_hash) or not any(c != "0" for c in api_hash):
    sys.exit("Missing or invalid Telegram application credentials for the selected login mode.")

# Only the non-sensitive configuration name is used by push diagnostics.
build_path = Path("Telegram/BUILD")
build_text = build_path.read_text(encoding="utf-8")
updated, count = re.subn(
    r"(<key>ChatModsLocalAppData</key>\s*<true/>)(?:\s*<key>ChatModsLoginMode</key>\s*<string>[^<]*</string>)?",
    lambda match: match.group(1) + "\n    <key>ChatModsLoginMode</key>\n    <string>" + login_mode + "</string>",
    build_text,
)
if count != 1:
    sys.exit("Expected the local app data plist fragment in Telegram/BUILD.")
if updated != build_text:
    build_path.write_text(updated, encoding="utf-8")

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

python3 "${build_command[@]}" build \
    --configurationPath "$temp_dir/telegram-config.json" \
    --xcodeManagedCodesigning \
    --unsignedDeviceIPA \
    --configuration release_arm64 \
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
python3 - "$app" <<'PY'
import json
import os
import plistlib
import sys
from pathlib import Path

app = Path(sys.argv[1])
info = plistlib.loads((app / "Info.plist").read_bytes())
assert info.get("ChatModsLoginMode") == os.environ.get("CHAT_MODS_LOGIN_MODE", "registered-app")
catalog = json.loads((app / "ExteraIcons.json").read_text(encoding="utf-8"))
interface_icons = plistlib.loads((app / "ExteraInterfaceIcons.plist").read_bytes())
import hashlib
assert hashlib.sha256((app / "ExteraRegistrationDates.bin").read_bytes()).hexdigest() == "9af137c6b30fc22111d37718123e92d8271eadf9fd0727abfa8b46e69ad3f3e8"
rules = plistlib.loads((app / "ExteraBrowserRules.plist").read_bytes())
assert 20000 < len(rules["domains"]) <= 60000 and 100 < len(rules["selectors"]) <= 15000
assert len(interface_icons["masks"]) == 997
assert set(interface_icons["aliases"]) == {"solar", "remix"}
assert info["CFBundleDisplayName"] == "exteraGram" and (app / "ExteraPreview.png").is_file()
for device in ("CFBundleIcons", "CFBundleIcons~ipad"):
    group = info[device]
    assert group["CFBundlePrimaryIcon"].get("CFBundleIconFiles"), device
    for icon in catalog[1:]:
        assert icon["name"] in group["CFBundleAlternateIcons"], icon["name"]
        assert (app / (icon["name"] + "@3x.png")).is_file(), icon["name"]
print("Verified exteraGram name and", len(catalog), "icons for iPhone and iPad")
PY

xcrun lipo -verify_arch arm64 "$app/$executable"
xcrun vtool -show-build "$app/$executable" | tee "$temp_dir/build-version.txt"
grep -Eq '^[[:space:]]*platform[[:space:]]+IOS[[:space:]]*$' "$temp_dir/build-version.txt"
python3 "$scripts_dir/compress-ipa.py" "$ipa" "$archive"
