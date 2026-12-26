#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT_DIR=.build SWIFT_FLAGS="-Onone -D CHECKS" scripts/build.sh
xcrun assetutil --info .build/WinAmp-mac.app/Contents/Resources/Assets.car > .build/icon-renditions.json
.build/WinAmp-mac.app/Contents/MacOS/WinAmp-mac --test "$@"
