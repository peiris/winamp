#!/bin/bash
# Sign dist/winamp.dmg, have Apple notarize it and attach the ticket.
set -euo pipefail
cd "$(dirname "$0")/.."
image=dist/winamp.dmg
codesign --force --timestamp --sign "Developer ID Application: Kasun Peiris (2DRA3464QW)" "$image"
xcrun notarytool submit "$image" --keychain-profile winamp --wait
xcrun stapler staple "$image"
spctl --assess --type open --context context:primary-signature --verbose "$image"
