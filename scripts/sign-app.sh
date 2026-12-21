#!/usr/bin/env bash
# Re-sign a built Nits.app ad-hoc with a stable designated requirement.
#
# Without this, each build is ad-hoc signed with a requirement built from the
# current code hashes, so every update changes the TCC identity and macOS asks
# for Accessibility permission again. Signing with an identifier-only
# designated requirement keeps the grant across updates.

set -euo pipefail

BUNDLE_ID="com.arthurboss.nits"

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "usage: $0 <path/to/Nits.app> [path/to/Nits.entitlements]" >&2
  exit 64
fi

app="$1"
script_dir="$(cd "$(dirname "$0")" && pwd)"
entitlements="${2:-$script_dir/../Nits/Resources/Nits.entitlements}"

if [ ! -d "$app" ]; then
  echo "App bundle not found: $app" >&2
  exit 1
fi

if [ ! -f "$entitlements" ]; then
  echo "Entitlements not found: $entitlements" >&2
  exit 1
fi

codesign --force --sign - \
  --identifier "$BUNDLE_ID" \
  --requirements "=designated => identifier \"$BUNDLE_ID\"" \
  --options runtime \
  --timestamp=none \
  --entitlements "$entitlements" \
  "$app"

codesign --verify --deep --strict --verbose=2 "$app"

details="$(codesign -d --verbose=4 "$app" 2>&1)"
if ! printf '%s\n' "$details" | grep -q 'flags=.*runtime'; then
  echo "Hardened runtime is missing from the signature." >&2
  exit 1
fi

expected_requirement="designated => identifier \"$BUNDLE_ID\""
actual_requirement="$(codesign -d -r- "$app" 2>&1 | sed -n 's/^#\{0,1\} *designated =>/designated =>/p')"
if [ "$actual_requirement" != "$expected_requirement" ]; then
  echo "Unexpected designated requirement: $actual_requirement" >&2
  echo "Expected: $expected_requirement" >&2
  exit 1
fi

if ! codesign -d --entitlements :- "$app" 2>/dev/null | grep -q 'disable-library-validation'; then
  echo "The disable-library-validation entitlement is missing." >&2
  exit 1
fi

echo "Signed $app with designated requirement: $actual_requirement"
