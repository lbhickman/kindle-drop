#!/bin/bash
# Builds "Kindle Drop.app" on your Mac from the source in this folder.
# Run it with:  bash build.sh
set -euo pipefail

cd "$(dirname "$0")"
APP_NAME="Kindle Drop"
EXE="KindleDrop"
BUILD="build"
APP="$BUILD/$APP_NAME.app"
MIN_MACOS="12.0"

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo
  echo "Apple's Command Line Tools aren't installed yet."
  echo "Run this, click Install in the window that opens, then run 'bash build.sh' again:"
  echo
  echo "    xcode-select --install"
  echo
  exit 1
fi

echo "Building $APP_NAME..."
rm -rf "$BUILD"
mkdir -p "$BUILD"
SDK="$(xcrun --sdk macosx --show-sdk-path)"

# One copy for Apple silicon and one for Intel, joined into a single app.
for ARCH in arm64 x86_64; do
  xcrun swiftc -O -swift-version 5 -parse-as-library \
    -sdk "$SDK" -target "$ARCH-apple-macos$MIN_MACOS" \
    Sources/*.swift -o "$BUILD/$EXE-$ARCH"
done
xcrun lipo -create "$BUILD/$EXE-arm64" "$BUILD/$EXE-x86_64" -output "$BUILD/$EXE"
xcrun strip -x "$BUILD/$EXE"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILD/$EXE" "$APP/Contents/MacOS/$EXE"
cp Info.plist "$APP/Contents/Info.plist"

# App icon, made from the one 1024-pixel picture.
ICONSET="$BUILD/AppIcon.iconset"
mkdir -p "$ICONSET"
for SIZE in 16 32 128 256 512; do
  sips -z $SIZE $SIZE icon/AppIcon-1024.png --out "$ICONSET/icon_${SIZE}x${SIZE}.png" >/dev/null
  DOUBLE=$((SIZE * 2))
  sips -z $DOUBLE $DOUBLE icon/AppIcon-1024.png --out "$ICONSET/icon_${SIZE}x${SIZE}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# A local signature so macOS will run it (not an Apple-issued one).
codesign --force --sign - "$APP"

rm -rf "$BUILD/$EXE" "$BUILD/$EXE-arm64" "$BUILD/$EXE-x86_64" "$ICONSET"

echo
echo "Built: $(pwd)/$APP  ($(du -sh "$APP" | cut -f1))"
echo
# No question when run by GitHub's build (or anything else without a keyboard).
if [ ! -t 0 ]; then
  exit 0
fi
read -r -p "Copy it to your Applications folder now? [y/N] " ANSWER
if [[ "$ANSWER" =~ ^[Yy] ]]; then
  if pgrep -x "$EXE" >/dev/null; then
    echo "Quitting the open copy first..."
    osascript -e "quit app \"$APP_NAME\"" || true
    sleep 1
  fi
  rm -rf "/Applications/$APP_NAME.app"
  ditto "$APP" "/Applications/$APP_NAME.app"
  echo "Done. Opening $APP_NAME..."
  open "/Applications/$APP_NAME.app"
else
  echo "OK. You can drag it from the build folder into Applications yourself."
  open "$BUILD"
fi
