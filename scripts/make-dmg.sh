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
# Strip debug info: it holds full source paths (your home folder, username).
strip -S -x "$STAGE/Sotto.app/Contents/MacOS/Sotto" 2>/dev/null
codesign --force --deep --sign - "$STAGE/Sotto.app"
codesign --verify --strict "$STAGE/Sotto.app"

# Refuse to ship anything personal: home path, username, signing identity.
IDENTITY_NAME="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' 'NR==1 {print $2}')"
for needle in "$HOME" "/Users/$USER" "${IDENTITY_NAME:-}"; do
  [ -z "$needle" ] && continue
  if LC_ALL=C grep -r -a -q -F "$needle" "$STAGE/Sotto.app"; then
    echo "Refusing to build: the app contains \"$needle\"." >&2
    exit 1
  fi
done
ln -s /Applications "$STAGE/Applications"

mkdir -p dist
DMG="dist/Sotto-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -quiet -volname "Sotto" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
echo "Wrote $DMG ($(du -h "$DMG" | cut -f1))"
