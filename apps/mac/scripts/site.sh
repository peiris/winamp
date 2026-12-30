#!/bin/bash
# Check the release and copy it into the website.
set -euo pipefail
cd "$(dirname "$0")/.."
image=dist/Winamp.dmg
volume=$(mktemp -d)
trap 'hdiutil detach -quiet "$volume" || true; rmdir "$volume"' EXIT
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$volume" "$image"
app="$volume/Winamp.app"
codesign --verify --strict "$app"
test "$(readlink "$volume/Applications")" = /Applications
test "$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")" = 21
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = 1.0
lipo "$app/Contents/MacOS/Winamp" -verify_arch arm64 x86_64
cp "$image" ../web/public/winamp-1.0.dmg
