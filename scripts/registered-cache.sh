#!/usr/bin/env bash
# GitHub cache entries are readable from forks. Never save a registered app's
# raw Bazel disk cache, including on failure. Only this encrypted file is saved.
set -euo pipefail
umask 077
: "${RUNNER_TEMP:?runner temp directory required}"
cache="$RUNNER_TEMP/chat-mods-bazel"
sealed="$RUNNER_TEMP/chat-mods-registered.gpg"
key="${CHAT_MODS_REGISTERED_CACHE_KEY:-}"
if [[ ${#key} -lt 32 ]]; then
    echo 'Registered cache key missing or too short. Skipping private cache.'
    exit 1
fi

export GNUPGHOME
GNUPGHOME="$(mktemp -d /tmp/extera-gpg.XXXXXXXX)"
scratch="$(mktemp -d "$RUNNER_TEMP/extera-cache.XXXXXXXX")"
cleanup() {
    rm -rf -- "$GNUPGHOME" "$scratch"
}
trap cleanup EXIT
# The passphrase never appears in arguments, filenames, or action outputs.
unset CHAT_MODS_REGISTERED_CACHE_KEY
gpg_options=(--no-options --batch --no-tty --no-autostart --no-symkey-cache --pinentry-mode loopback --passphrase-fd 3 --rfc4880 --s2k-count 65011712)
case "$1" in
    restore)
        [[ -s "$sealed" && ! -e "$cache" ]]
        # Authenticate the complete stream before giving any data to tar.
        gpg "${gpg_options[@]}" --status-fd 4 --output "$scratch/cache.zst" --decrypt "$sealed" \
            3<<<"$key" 4>"$scratch/status"
        grep -q '^\[GNUPG:\] GOODMDC$' "$scratch/status"
        rm -f -- "$sealed"
        mkdir "$scratch/data"
        zstd -qd -c "$scratch/cache.zst" | tar -xf - -C "$scratch/data"
        [[ -d "$scratch/data/ac" && -d "$scratch/data/cas" ]]
        mv "$scratch/data" "$cache"
        echo 'Restored and verified the encrypted registered-app cache.'
        ;;
    save)
        [[ -d "$cache/ac" && -d "$cache/cas" ]]
        # Compress before encryption. No plaintext tarball is left on disk.
        COPYFILE_DISABLE=1 tar -cf - -C "$cache" ac cas | zstd -q -T0 -3 -c | \
            gpg "${gpg_options[@]}" --cipher-algo AES256 --compress-algo none \
                --output "$scratch/cache.gpg" --symmetric 3<<<"$key"
        [[ -s "$scratch/cache.gpg" ]]
        mv -f "$scratch/cache.gpg" "$sealed"
        echo 'Encrypted registered-app cache is ready.'
        ;;
    *) exit 2 ;;
esac
