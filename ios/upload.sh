#!/usr/bin/env bash
# Build Reading Log and upload it to TestFlight.
#   TEAM_ID=ABCDE12345 BUNDLE_ID=com.yourname.readinglog ./upload.sh
# Signs in with the Apple ID in Xcode > Settings > Accounts, or with an
# App Store Connect API key if ASC_KEY_PATH, ASC_KEY_ID and ASC_ISSUER_ID are set.
set -euo pipefail
cd "$(dirname "$0")"

: "${TEAM_ID:?Set TEAM_ID to your Apple Developer Team ID (developer.apple.com > Membership)}"
: "${BUNDLE_ID:?Set BUNDLE_ID to the bundle ID of your app in App Store Connect}"
export TEAM_ID BUNDLE_ID
command -v xcodegen >/dev/null || { echo "XcodeGen is missing: brew install xcodegen"; exit 1; }

xcodegen generate

BUILD=$(date +%Y%m%d%H%M)
AUTH=()
if [[ -n "${ASC_KEY_PATH:-}" ]]; then
  AUTH=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi

rm -rf build
xcodebuild -project ReadingLog.xcodeproj -scheme ReadingLog -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/ReadingLog.xcarchive \
  CURRENT_PROJECT_VERSION="$BUILD" -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"} archive

sed "s/__TEAM_ID__/$TEAM_ID/" ExportOptions.plist > build/ExportOptions.plist
xcodebuild -exportArchive -archivePath build/ReadingLog.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist -exportPath build/export \
  -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"}

echo "Uploaded build $BUILD. It shows up under TestFlight in App Store Connect once Apple finishes processing (usually 5–30 minutes)."
