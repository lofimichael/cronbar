#!/usr/bin/env bash
# Builds CronBar.app (release, ad-hoc signed) from the SwiftPM executable.
# Usage: scripts/build-app.sh [output-dir]   (default: ./CronBar.app in repo root)
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:-$PWD/CronBar.app}"
CONFIG="${CONFIG:-release}"

echo "▸ swift build -c $CONFIG"
swift build -c "$CONFIG"
BIN=".build/$CONFIG/CronBar"
[ -f "$BIN" ] || { echo "error: $BIN not found (expected .build/$CONFIG/CronBar; SwiftPM may use a different scratch path — set SWIFT_SCRATCH?) " >&2; exit 1; }

echo "▸ assembling $OUT"
rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"
cp "$BIN" "$OUT/Contents/MacOS/CronBar"
if [ -f "Resources/CronBar.icns" ]; then
  cp "Resources/CronBar.icns" "$OUT/Contents/Resources/CronBar.icns"
fi

cat > "$OUT/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>CronBar</string>
  <key>CFBundleDisplayName</key><string>CronBar</string>
  <key>CFBundleIdentifier</key><string>com.lofimichael.cronbar</string>
  <key>CFBundleExecutable</key><string>CronBar</string>
  <key>CFBundleIconFile</key><string>CronBar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSSupportsDarkMode</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT — see LICENSE</string>
</dict>
</plist>
PLIST

echo "▸ ad-hoc codesigning"
codesign --force --deep -s - --identifier com.lofimichael.cronbar "$OUT"
echo "✓ Built $OUT"
echo "  Run:  open \"$OUT\""
