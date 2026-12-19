#!/usr/bin/env bash
# Optional artifact privacy for a public repository. Only the public
# certificate is provided to Actions. The private key stays off GitHub.
set -euo pipefail
umask 077
file="$1"
[[ -s "$file" ]]
cert="$(mktemp "$RUNNER_TEMP/extera-cert.XXXXXXXX")"
trap 'rm -f -- "$cert"' EXIT
printf '%s' "$IPA_RECIPIENT" | openssl base64 -d -A | openssl x509 -inform DER -out "$cert"
openssl cms -encrypt -binary -aes-256-cbc -in "$file" -outform DER -out "$file.cms" "$cert"
[[ -s "$file.cms" ]]
digest="$(openssl dgst -sha256 -r "$file" | cut -d' ' -f1)"
echo "IPA SHA-256: $digest" | tee -a "$GITHUB_STEP_SUMMARY"
