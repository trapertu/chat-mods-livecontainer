#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
    echo "Usage: bash scripts/prepare-source.sh SOURCE_DIR" >&2
    exit 2
fi

port_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_dir="$1"
revision="$(tr -d '\r\n' < "$port_dir/upstream-revision.txt")"

if [[ -e "$source_dir" ]]; then
    echo "Choose a new source directory: $source_dir already exists." >&2
    exit 2
fi

git init --quiet "$source_dir"
git -C "$source_dir" config core.longpaths true
git -C "$source_dir" config core.autocrlf false
git -C "$source_dir" remote add origin https://github.com/TelegramMessenger/Telegram-iOS.git
git -C "$source_dir" fetch --no-tags --depth=1 origin "$revision"
git -C "$source_dir" checkout --quiet --detach FETCH_HEAD
git -C "$source_dir" apply --check "$port_dir/telegram-ios.patch"
git -C "$source_dir" apply "$port_dir/telegram-ios.patch"
cp -R "$port_dir/branding/." "$source_dir/Telegram/Telegram-iOS/"
git -c core.longpaths=true -c core.autocrlf=false -C "$source_dir" submodule update --init --recursive --depth=1 --jobs=4
git -C "$source_dir/build-system/bazel-rules/rules_apple" apply "$port_dir/rules-apple.patch"

python3 "$port_dir/scripts/compile-extera-plugins.py" "$port_dir/plugins" \
    "$source_dir/submodules/TelegramUIPreferences/Sources/ChatModsPythonPluginCatalog.swift"
