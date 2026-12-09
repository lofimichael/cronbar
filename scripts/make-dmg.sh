#!/usr/bin/env bash
# Creates CronBar.dmg (drag-to-Applications) from CronBar.app — Shottr-style one-file download.
# Usage: scripts/make-dmg.sh [app-path] [dmg-path]
set -euo pipefail
cd "$(dirname "$0")/.."

APP="${1:-$PWD/CronBar.app}"
DMG="${2:-$PWD/CronBar.dmg}"
VERSION="${VERSION:-0.1.0}"

[ -d "$APP" ] || { echo "error: $APP not found — run scripts/build-app.sh first" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

echo "▸ creating $DMG"
rm -f "$DMG"
hdiutil create -volname "CronBar" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
echo "✓ $DMG ($(du -h "$DMG" | cut -f1))"
echo "  Attach to a GitHub Release:  gh release create v$VERSION \"$DMG\" --title \"CronBar v$VERSION\""
