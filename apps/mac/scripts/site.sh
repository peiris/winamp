#!/bin/bash
# Check the release, copy it into the website and sign the feed that installed copies read for updates.
set -euo pipefail
cd "$(dirname "$0")/.."
image=dist/Winamp.dmg
site=../web/public
build=$(plutil -extract CFBundleVersion raw Info.plist)
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
scripts/sparkle.sh
release=$(mktemp -d)
volume=$(mktemp -d)
trap 'hdiutil detach -quiet "$volume" || true; rmdir "$volume"; rm -rf "$release"' EXIT
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$volume" "$image"
app="$volume/Winamp.app"
codesign --verify --deep --strict "$app"
test "$(readlink "$volume/Applications")" = /Applications
test "$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")" = "$build"
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "$version"
lipo "$app/Contents/MacOS/Winamp" -verify_arch arm64 x86_64
cp "$image" "$release/winamp-$version.dmg"
.build/sparkle/bin/generate_appcast ${SPARKLE_KEY_FILE:+--ed-key-file "$SPARKLE_KEY_FILE"} --maximum-deltas 0 --download-url-prefix https://assets.winampformac.com/ \
  --link https://winampformac.com/ -o "$release/appcast.xml" "$release"
grep -q 'sparkle:edSignature=' "$release/appcast.xml"
cp "$release/winamp-$version.dmg" "$release/appcast.xml" "$site/"
cp "$image" "$site/winamp.dmg"
