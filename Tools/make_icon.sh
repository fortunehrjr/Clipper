#!/bin/zsh
# Renders the icon and packs it into Resources/AppIcon.icns
set -euo pipefail
cd "$(dirname "$0")/.."
SDK=$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX15*.sdk 2>/dev/null | sort -V | tail -1)
mkdir -p build
xcrun swiftc -sdk "$SDK" -O Tools/make_icon.swift -o build/make_icon
build/make_icon build/icon_1024.png
SET=build/AppIcon.iconset
rm -rf $SET && mkdir -p $SET
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon_1024.png --out $SET/icon_${s}x${s}.png >/dev/null
  d=$((s*2)); sips -z $d $d build/icon_1024.png --out $SET/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns $SET -o Resources/AppIcon.icns
echo "Wrote Resources/AppIcon.icns"
