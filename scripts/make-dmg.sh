#!/usr/bin/env bash
# Builds a shareable dist/Sotto-<version>.dmg: universal (Apple silicon + Intel),
# with a drag-to-Applications link.
#
# Not notarized. The copy in the DMG is ad-hoc signed, so it carries no
# personal certificate (your Apple Development identity includes your email).
# First launch on another Mac needs System Settings → Privacy & Security →
# Open Anyway; see README.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
UNIVERSAL=1 scripts/build.sh release

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R build/Sotto.app "$STAGE/Sotto.app"
codesign --force --deep --sign - "$STAGE/Sotto.app"
codesign --verify --strict "$STAGE/Sotto.app"
ln -s /Applications "$STAGE/Applications"

mkdir -p dist
DMG="dist/Sotto-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -quiet -volname "Sotto" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
echo "Wrote $DMG ($(du -h "$DMG" | cut -f1))"
