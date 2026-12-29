#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${OUTPUT_DIR:-dist}/winamp.app"
res="$app/Contents/Resources"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$res" .build
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp Info.plist "$app/Contents/"
cp Assets/Modern-License.txt Assets/Icon-Credits.txt Assets/Bookmarks.json Assets/ColorThemes.json Assets/ytms-License.txt \
  Assets/Real-ESRGAN-License.txt Assets/SkinEnhancer.bin \
  SKINS.md "$res/"
iconInfo="$app/Contents/IconInfo.plist"
xcrun actool Assets/AppIcon.icon --compile "$res" --platform macosx --target-device mac \
  --minimum-deployment-target 14.0 --app-icon AppIcon --output-partial-info-plist "$iconInfo" \
  --output-format human-readable-text --warnings --notices
/usr/libexec/PlistBuddy -c "Merge $iconInfo" "$app/Contents/Info.plist"
rm "$iconInfo"
pids=()
for arch in arm64 x86_64; do
  swiftc -swift-version 5 -enable-bare-slash-regex -target "$arch-apple-macos14.0" ${SWIFT_FLAGS:--O} Sources/*.swift -o "$tmp/$arch" &
  pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done
lipo -create "$tmp/arm64" "$tmp/x86_64" -output "$app/Contents/MacOS/winamp"
identity=$(security find-identity -v -p codesigning | grep -o 'Developer ID Application: .*(2DRA3464QW)' | head -1 || true)
if [ -n "$identity" ]; then
  codesign --force --options runtime --timestamp --sign "$identity" "$app"
else
  echo "No Developer ID certificate, so this build is ad hoc signed"
  codesign --force --options runtime --sign - "$app"
fi
codesign --verify --strict "$app"
