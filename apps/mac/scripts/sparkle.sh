#!/bin/bash
# Fetch the Sparkle framework and its release tools into .build/sparkle.
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.11.2
sum=5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528
work=.build/sparkle
[ "$(cat "$work/version" 2>/dev/null)" = "$version" ] && exit
rm -rf "$work"
mkdir -p "$work"
curl -fsSL -o "$work/sparkle.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz"
echo "$sum  $work/sparkle.tar.xz" | shasum -a 256 -c - > /dev/null
tar -xf "$work/sparkle.tar.xz" -C "$work"
rm "$work/sparkle.tar.xz"
echo "$version" > "$work/version"
