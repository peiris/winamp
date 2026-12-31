#!/bin/bash
# Sign dist/Winamp.dmg, have Apple notarize it and attach the ticket.
set -euo pipefail
cd "$(dirname "$0")/.."
image=dist/Winamp.dmg
codesign --force --timestamp --sign "Developer ID Application: Kasun Peiris (2DRA3464QW)" "$image"
xcrun notarytool submit "$image" --keychain-profile winamp ${NOTARY_KEYCHAIN:+--keychain "$NOTARY_KEYCHAIN"} --wait
xcrun stapler staple "$image"
spctl --assess --type open --context context:primary-signature --verbose "$image"
