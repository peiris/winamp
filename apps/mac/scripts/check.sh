#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf .build/skins
# Optimized, because redrawing old skins is far too slow without it. Preconditions stay on.
OUTPUT_DIR=.build SWIFT_FLAGS="-O -D CHECKS" scripts/build.sh
xcrun assetutil --info .build/Winamp.app/Contents/Resources/Assets.car > .build/icon-renditions.json
app="$PWD/.build/Winamp.app/Contents/MacOS/Winamp"
mkdir -p .build/drawn/.build
rm -rf .build/drawn/.build/skins
(cd .build/drawn && "$app" --test --skins) &
drawn=$!
"$app" --test "$@"
wait "$drawn"
