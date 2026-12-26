#!/bin/bash
# Stage only the public page and verified release in the ignored build folder.
set -euo pipefail
cd "$(dirname "$0")/.."
out=.build/website/winamp
archive=dist/winamp-mac.zip
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ditto -x -k "$archive" "$tmp"
app="$tmp/winamp-mac.app"
codesign --verify --strict "$app"
test "$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")" = 19
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = 1.0
lipo "$app/Contents/MacOS/winamp-mac" -verify_arch arm64 x86_64
mkdir -p "$out"
rsync -a --delete --exclude .DS_Store --exclude .vercel --exclude winamp-mac-1.0.zip site/ "$out/"
cp "$archive" "$out/winamp-mac-1.0.zip"
echo "$PWD/$out"
