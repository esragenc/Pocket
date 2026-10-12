#!/bin/zsh
# Pocket'ı arşivleyip TestFlight'a yükler. Kullanım: scripts/testflight.sh <ISSUER_ID>
# Anahtar: ~/.private_keys/AuthKey_<KEY_ID>.p8 (App Store Connect API, App Manager yetkisi).
set -euo pipefail
ISSUER_ID="${1:?Issuer ID gerekli}"
KEY_FILE=$(ls ~/.private_keys/AuthKey_*.p8 | head -1)
KEY_ID=$(basename "$KEY_FILE" .p8 | sed 's/AuthKey_//')
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
xcodegen generate >/dev/null
rm -rf build/Pocket.xcarchive
xcodebuild -project Pocket.xcodeproj -scheme Pocket -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/Pocket.xcarchive \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
  -authenticationKeyPath "$KEY_FILE" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER_ID" \
  archive
xcodebuild -exportArchive -archivePath build/Pocket.xcarchive -exportPath build/export \
  -exportOptionsPlist scripts/ExportOptions.plist -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY_FILE" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER_ID"
echo "Yüklendi. App Store Connect > TestFlight'ta 10-15 dakika içinde görünür."
