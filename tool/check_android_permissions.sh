#!/usr/bin/env bash
# Fails when a release APK requests a permission that is not listed in
# tool/allowed_android_permissions.txt (for example INTERNET in Phase 1).
set -euo pipefail

apk="${1:-build/app/outputs/flutter-apk/app-release.apk}"
allowed_file="$(dirname "$0")/allowed_android_permissions.txt"
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
aapt2="$(ls "$sdk"/build-tools/*/aapt2 2>/dev/null | sort -V | tail -1)"
[ -x "$aapt2" ] || { echo "aapt2 not found under $sdk/build-tools" >&2; exit 2; }

requested="$("$aapt2" dump permissions "$apk" |
  sed -n "s/^uses-permission: name='\([^']*\)'.*/\1/p" | sort -u)"
allowed="$(grep -vE '^\s*(#|$)' "$allowed_file" | sort -u)"

echo "Permissions requested by $(basename "$apk"):"
echo "${requested:-  (none)}" | sed 's/^/  /'

unexpected="$(comm -23 <(printf '%s\n' "$requested" | sed '/^$/d') <(printf '%s\n' "$allowed"))"
if [ -n "$unexpected" ]; then
  echo "::error::Permission(s) not allowed by tool/allowed_android_permissions.txt:" >&2
  echo "$unexpected" | sed 's/^/  /' >&2
  exit 1
fi
echo "OK: no unexpected permissions."
