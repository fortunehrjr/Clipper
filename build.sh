#!/bin/zsh
# Builds Clipper.app from source. Usage: ./build.sh [--install]
set -euo pipefail
cd "$(dirname "$0")"

SDK=$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX15*.sdk 2>/dev/null | sort -V | tail -1)
[[ -z "$SDK" ]] && SDK=$(xcrun --show-sdk-path)
APP=build/Clipper.app

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if [[ ! -f Resources/AppIcon.icns ]]; then
  ./Tools/make_icon.sh
fi

# Universal binary: runs natively on Apple silicon and Intel Macs.
mkdir -p build/obj
for arch in arm64 x86_64; do
  xcrun swiftc -O -wmo -swift-version 5 -parse-as-library \
    -sdk "$SDK" -target $arch-apple-macos14.0 \
    Sources/*.swift -o build/obj/Clipper-$arch
done
lipo -create build/obj/Clipper-arm64 build/obj/Clipper-x86_64 -output "$APP/Contents/MacOS/Clipper"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Identifier-based requirement keeps the Accessibility grant valid across rebuilds.
codesign --force --sign - --identifier app.clipper.Clipper -r '=designated => identifier "app.clipper.Clipper"' "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x Clipper 2>/dev/null || true
  rm -rf /Applications/Clipper.app
  cp -R "$APP" /Applications/
  echo "Installed to /Applications/Clipper.app"
fi
