#!/usr/bin/env bash
# Renders Resources/CronBar.icns from scripts/make-icon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Resources

ICONSET="$(swift scripts/make-icon.swift | tail -1)"
echo "rendered base at $ICONSET"
SRC="$ICONSET/icon_512x512@2x.png"  # 1024x1024

for spec in "16 icon_16x16.png" "32 icon_16x16@2x.png" "32 icon_32x32.png" "64 icon_32x32@2x.png" "128 icon_128x128.png" "256 icon_128x128@2x.png" "256 icon_256x256.png" "512 icon_256x256@2x.png" "512 icon_512x512.png"; do
  set -- $spec
  sips -z "$1" "$1" "$SRC" --out "$ICONSET/$2" >/dev/null
done

iconutil -c icns "$ICONSET" -o Resources/CronBar.icns
rm -rf "$ICONSET"
echo "✓ Resources/CronBar.icns ($(du -h Resources/CronBar.icns | cut -f1))"
