#!/bin/bash
# Stage only the public page and verified release in the ignored build folder.
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/website/winamp
image=dist/winamp-mac.dmg
volume=$(mktemp -d)
trap 'hdiutil detach -quiet "$volume" || true; rmdir "$volume"' EXIT
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$volume" "$image"
app="$volume/winamp-mac.app"
codesign --verify --strict "$app"
test "$(readlink "$volume/Applications")" = /Applications
test "$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")" = 21
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = 1.0
lipo "$app/Contents/MacOS/winamp-mac" -verify_arch arm64 x86_64
mkdir -p "$out"
rsync -a --delete --exclude .DS_Store --exclude .vercel --exclude winamp-mac-1.0.dmg site/ "$out/"
cp "$image" "$out/winamp-mac-1.0.dmg"
echo "$PWD/$out"
