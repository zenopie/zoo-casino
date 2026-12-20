#!/usr/bin/env bash
set -euo pipefail

# Archive Zoo Casino for iOS Release and upload to TestFlight via App Store Connect.
#
# Prerequisites:
#   1. Create an App record in App Store Connect with Bundle ID: network.erth.ZooCasino
#   2. Sign in to Xcode (Settings -> Accounts) with Team XD8VH8WKVX, OR pass
#      ASC_KEY_PATH, ASC_KEY_ID, and ASC_ISSUER_ID for headless CI/CLI upload.

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
IOS_DIR="$ROOT_DIR/ios"
ARCHIVE_PATH="$IOS_DIR/build/ZooCasino.xcarchive"
EXPORT_PATH="$IOS_DIR/build/export"

mkdir -p "$IOS_DIR/build"

# Auto-load ASC_KEY_ID / ASC_ISSUER_ID from sibling earth-network-mobile/.env if present
if [[ -z "${ASC_KEY_ID:-}" && -f "$ROOT_DIR/../earth-network-mobile/.env" ]]; then
  # shellcheck disable=SC1091
  source "$ROOT_DIR/../earth-network-mobile/.env"
fi
if [[ -z "${ASC_KEY_PATH:-}" && -n "${ASC_KEY_ID:-}" && -f "$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8" ]]; then
  ASC_KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
fi

AUTH_FLAGS=()
if [[ -n "${ASC_KEY_PATH:-}" && -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; then
  AUTH_FLAGS+=(
    -authenticationKeyPath "$ASC_KEY_PATH"
    -authenticationKeyID "$ASC_KEY_ID"
    -authenticationKeyIssuerID "$ASC_ISSUER_ID"
  )
fi

echo "==> 1. Archiving ZooCasino (Release / iOS)..."
xcodebuild archive \
  -project "$IOS_DIR/ZooCasino.xcodeproj" \
  -scheme ZooCasino \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE_PATH" \
  -allowProvisioningUpdates \
  ${AUTH_FLAGS[@]+"${AUTH_FLAGS[@]}"}

echo "==> 2. Exporting signed IPA..."
rm -rf "$EXPORT_PATH"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportOptionsPlist "$IOS_DIR/ExportOptions.plist" \
  -exportPath "$EXPORT_PATH"

IPA_PATH=$(find "$EXPORT_PATH" -name '*.ipa' | head -n1)
echo "==> 3. Uploading $IPA_PATH to TestFlight via altool..."
xcrun altool --upload-app \
  -f "$IPA_PATH" \
  -t ios \
  --apiKey "$ASC_KEY_ID" \
  --apiIssuer "$ASC_ISSUER_ID"

echo "==> Upload complete! Check App Store Connect -> TestFlight."
