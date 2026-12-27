#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf .build/skins
OUTPUT_DIR=.build SWIFT_FLAGS="-Onone -D CHECKS" scripts/build.sh
xcrun assetutil --info .build/winamp-mac.app/Contents/Resources/Assets.car > .build/icon-renditions.json
.build/winamp-mac.app/Contents/MacOS/winamp-mac --test "$@"
