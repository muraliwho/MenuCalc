#!/bin/bash
# Builds MenuCalc.app (universal: Apple Silicon + Intel), then a .dmg and a .zip in ./build
# Requires macOS with Xcode or the Command Line Tools (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${VERSION:-1.0.0}"
BUILD="build"
APP="$BUILD/MenuCalc.app"
SDK="$(xcrun --sdk macosx --show-sdk-path)"

rm -rf "$APP" "$BUILD/dmg" "$BUILD"/*.dmg "$BUILD"/*.zip "$BUILD/AppIcon.iconset"
mkdir -p "$BUILD"

echo "▸ Compiling MenuCalc $VERSION"
for ARCH in arm64 x86_64; do
  xcrun --sdk macosx swiftc -O -parse-as-library \
    -target "$ARCH-apple-macos13.0" -sdk "$SDK" \
    Sources/*.swift -o "$BUILD/MenuCalc-$ARCH"
done

echo "▸ Assembling $APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create -output "$APP/Contents/MacOS/MenuCalc" "$BUILD/MenuCalc-arm64" "$BUILD/MenuCalc-x86_64"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

ICONSET="$BUILD/AppIcon.iconset"
mkdir -p "$ICONSET"
for S in 16 32 128 256 512; do
  sips -z $S $S Resources/AppIcon.png --out "$ICONSET/icon_${S}x${S}.png" >/dev/null
  sips -z $((S*2)) $((S*2)) Resources/AppIcon.png --out "$ICONSET/icon_${S}x${S}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "▸ Signing (ad-hoc)"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --verbose "$APP"
lipo -info "$APP/Contents/MacOS/MenuCalc"

echo "▸ Packaging"
mkdir -p "$BUILD/dmg"
cp -R "$APP" "$BUILD/dmg/"
ln -s /Applications "$BUILD/dmg/Applications"
hdiutil create -volname "MenuCalc" -srcfolder "$BUILD/dmg" -ov -format UDZO "$BUILD/MenuCalc-$VERSION.dmg" >/dev/null
ditto -c -k --keepParent "$APP" "$BUILD/MenuCalc-$VERSION.zip"

echo "✓ Done:"
ls -lh "$BUILD"/MenuCalc-"$VERSION".*
