#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${OUTPUT_DIR:-dist}/WinAmp-mac.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res" .build
cp Info.plist "$app/Contents/"
# Discard the obsolete bitmap resources from incremental builds.
rm -rf "$res/Skin"
rm -f "$res/Player.html"
cp Assets/Modern-License.txt Assets/Icon-Credits.txt Assets/Bookmarks.json Assets/ColorThemes.json Assets/ytms-License.txt "$res/"
iconInfo="$app/Contents/IconInfo.plist"
xcrun actool Assets/AppIcon.icon --compile "$res" --platform macosx --target-device mac \
  --minimum-deployment-target 14.0 --app-icon AppIcon --output-partial-info-plist "$iconInfo" \
  --output-format human-readable-text --warnings --notices
/usr/libexec/PlistBuddy -c "Merge $iconInfo" "$app/Contents/Info.plist"
rm "$iconInfo"
swiftc -swift-version 5 -enable-bare-slash-regex -target "$(uname -m)-apple-macos14.0" ${SWIFT_FLAGS:--O} Sources/*.swift -o "$app/Contents/MacOS/WinAmp-mac"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
