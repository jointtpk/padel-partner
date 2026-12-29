#!/bin/bash
# Usage: ios_add_entitlements.sh <Runner.xcarchive> <team id>
#
# `flutter build ipa --no-codesign` leaves the app's entitlements out (push
# notifications, shared links). The App Store export copies them from the app
# in the archive, so this puts them there under a placeholder signature.
set -euo pipefail
ARCHIVE=$1
TEAM_ID=$2
APP="$ARCHIVE/Products/Applications/Runner.app"
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")
ENTITLEMENTS=$(mktemp)
cp "$(dirname "$0")/../ios/Runner/Runner.entitlements" "$ENTITLEMENTS"
/usr/libexec/PlistBuddy \
  -c "Add :application-identifier string $TEAM_ID.$BUNDLE_ID" \
  -c "Add :com.apple.developer.team-identifier string $TEAM_ID" "$ENTITLEMENTS"

# Everything inside the app has to be signed before the app itself.
find "$APP/Frameworks" -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) -print0 |
  while IFS= read -r -d '' item; do codesign --force --sign - "$item"; done
codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APP"
rm -f "$ENTITLEMENTS"

codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -convert xml1 -o - - |
  tee /dev/stderr | grep -q "applinks:"
