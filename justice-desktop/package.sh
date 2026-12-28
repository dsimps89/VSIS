#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
D=$(mktemp -d)
mkdir -p out "$D/volume"
A="$D/volume/VSIS.app"
mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
cp src/Info.plist "$A/Contents/"
plutil -lint "$A/Contents/Info.plist"
cp VSIS.html "$A/Contents/Resources/"
for arch in arm64 x86_64; do
  xcrun swiftc -swift-version 5 -O -target "$arch-apple-macos14.0" src/VSIS.swift -o "$D/$arch"
done
xcrun lipo -create "$D/arm64" "$D/x86_64" -output "$A/Contents/MacOS/VSIS"
xcrun lipo "$A/Contents/MacOS/VSIS" -verify_arch arm64 x86_64
if [[ -n "${VSIS_SIGN_ID:-}" ]]; then
 : "${VSIS_NOTARY:?Set a notarytool keychain profile}"
 codesign --force --timestamp --options runtime --sign "$VSIS_SIGN_ID" "$A"
 ditto -c -k --keepParent "$A" "$D/App.zip"
 xcrun notarytool submit "$D/App.zip" --keychain-profile "$VSIS_NOTARY" --wait
 xcrun stapler staple "$A"
 spctl -a -t exec -vv "$A"
else
 codesign --force --sign - "$A"
fi
codesign --verify --strict --verbose=2 "$A"
ln -s /Applications "$D/volume/Applications"
cp "Quick Start.txt" "$D/volume/"
hdiutil create -ov -volname VSIS -srcfolder "$D/volume" -fs HFS+ -format UDZO out/VSIS.dmg
if [[ -n "${VSIS_SIGN_ID:-}" ]]; then
 codesign --sign "$VSIS_SIGN_ID" --timestamp out/VSIS.dmg
 xcrun notarytool submit out/VSIS.dmg --keychain-profile "$VSIS_NOTARY" --wait
 xcrun stapler staple out/VSIS.dmg
 xcrun stapler validate out/VSIS.dmg
fi
hdiutil verify out/VSIS.dmg
mkdir "$D/check"
hdiutil attach -nobrowse -readonly -mountpoint "$D/check" out/VSIS.dmg
test -x "$D/check/VSIS.app/Contents/MacOS/VSIS"
test -L "$D/check/Applications"
cmp "$D/check/VSIS.app/Contents/Resources/VSIS.html" VSIS.html
codesign --verify --strict "$D/check/VSIS.app"
xcrun swiftc -swift-version 5 src/Smoke.swift -o "$D/test-ui"
"$D/test-ui" "$D/check/VSIS.app/Contents/Resources/VSIS.html"
hdiutil detach "$D/check"
shasum -a 256 out/VSIS.dmg
