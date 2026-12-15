#!/usr/bin/env bash
# Renders the app icon from scripts/make-icon.swift into Resources/AppIcon.icns.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
swift scripts/make-icon.swift "$TMP/Sotto.iconset"
iconutil -c icns "$TMP/Sotto.iconset" -o Resources/AppIcon.icns
cp "$TMP/Sotto.iconset/icon_512x512@2x.png" assets/AppIcon-1024.png
rm -rf "$TMP"
echo "Wrote Resources/AppIcon.icns"
