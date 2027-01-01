#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${OUTPUT_DIR:-dist}/Winamp.app"
res="$app/Contents/Resources"
scripts/codecs.sh
scripts/projectm.sh
scripts/avs.sh
scripts/sparkle.sh
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$res"
library="$app/Contents/Frameworks/libcodecs.dylib"
cp .build/codecs/libcodecs.dylib "$library"
visuals=("$app/Contents/Frameworks/libprojectm.dylib" "$app/Contents/Frameworks/libavs.dylib")
cp .build/projectm/libprojectm.dylib .build/avs/libavs.dylib "$app/Contents/Frameworks/"
sparkle="$app/Contents/Frameworks/Sparkle.framework"
cp -R .build/sparkle/Sparkle.framework "$sparkle"
rm -rf "$sparkle"/{Headers,PrivateHeaders,Modules} "$sparkle"/Versions/B/{Headers,PrivateHeaders,Modules,XPCServices/Downloader.xpc}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp Info.plist "$app/Contents/"
cp Assets/Modern-License.txt Assets/Icon-Credits.txt Assets/Bookmarks.json Assets/ColorThemes.json Assets/ytms-License.txt Assets/cliamp-License.txt \
  Assets/Real-ESRGAN-License.txt Assets/SkinEnhancer.bin \
  SKINS.md "$res/"
cp .build/sparkle/LICENSE "$res/Sparkle-License.txt"
cp -R Assets/Visualizers Assets/AVS Assets/Plugins AgentSkill Skins "$res/"
cp .build/projectm/LICENSE.txt "$res/projectM-License.txt"
cp .build/avs/LICENSE.txt "$res/AVS-License.txt"
{
  echo "Winamp uses FFmpeg 9.1, libopenmpt 0.8.11 and Game_Music_Emu 0.6.6, built by scripts/codecs.sh into"
  echo "Contents/Frameworks/libcodecs.dylib. That script names the source of each one and can rebuild the library."
  for file in openmpt-0.8.11/LICENSE gme-0.6.6/license.txt ffmpeg-9.1/COPYING.LGPLv2.1; do
    printf '\n\n%s\n\n' "$file"
    cat ".build/codecs/$file"
  done
} > "$res/Codecs-License.txt"
iconInfo="$app/Contents/IconInfo.plist"
xcrun actool Assets/AppIcon.icon --compile "$res" --platform macosx --target-device mac \
  --minimum-deployment-target 14.0 --app-icon AppIcon --output-partial-info-plist "$iconInfo" \
  --output-format human-readable-text --warnings --notices
/usr/libexec/PlistBuddy -c "Merge $iconInfo" "$app/Contents/Info.plist"
rm "$iconInfo"
pids=()
for arch in arm64 x86_64; do
  swiftc -swift-version 5 -enable-bare-slash-regex -target "$arch-apple-macos14.0" ${SWIFT_FLAGS:--Osize -wmo} Sources/*.swift \
    -import-objc-header Codecs/bridge.h -L .build/codecs -lcodecs -F .build/sparkle -framework Sparkle \
    -I .build/projectm/include -I .build/avs/include -L .build/projectm -lprojectm -L .build/avs -lavs \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks -Xlinker -dead_strip -o "$tmp/$arch" &
  pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done
lipo -create "$tmp/arm64" "$tmp/x86_64" -output "$app/Contents/MacOS/Winamp"
strip -x "$app/Contents/MacOS/Winamp"
inner=("$library" "${visuals[@]}" "$sparkle/Versions/B/XPCServices/Installer.xpc" "$sparkle/Versions/B/Autoupdate" "$sparkle/Versions/B/Updater.app" "$sparkle")
identity=$(security find-identity -v -p codesigning | grep -o 'Developer ID Application: .*(2DRA3464QW)' | head -1 || true)
if [ -n "$identity" ]; then
  codesign --force --options runtime --timestamp --sign "$identity" "${inner[@]}"
  cp Winamp.provisionprofile "$app/Contents/embedded.provisionprofile"
  codesign --force --options runtime --timestamp --entitlements Winamp.entitlements --sign "$identity" "$app"
else
  echo "No Developer ID certificate, so this build is ad hoc signed"
  # Without a team, macOS sees the app and its libraries as strangers and refuses to load them.
  plutil -create xml1 "$tmp/entitlements.plist"
  plutil -insert 'com\.apple\.security\.cs\.disable-library-validation' -bool true "$tmp/entitlements.plist"
  codesign --force --options runtime --sign - "${inner[@]}"
  codesign --force --options runtime --entitlements "$tmp/entitlements.plist" --sign - "$app"
fi
codesign --verify --deep --strict "$app"
