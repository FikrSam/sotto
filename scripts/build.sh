#!/usr/bin/env bash
# Builds build/Sotto.app. Usage: scripts/build.sh [release|debug] [--run]
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/Sotto.app"

swift build -c "$CONFIG"
BIN="$(swift build -c "$CONFIG" --show-bin-path)"

if [ ! -f Resources/AppIcon.icns ]; then
  scripts/make-icon.sh
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Sotto" "$APP/Contents/MacOS/Sotto"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/Icons "$APP/Contents/Resources/Icons"

# Sign with a stable identity when one exists, so macOS keeps the Microphone
# and Accessibility grants between rebuilds. Falls back to ad-hoc signing.
IDENTITY="${SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development|Developer ID Application/ {print $2; exit}')"
fi
codesign --force --sign "${IDENTITY:--}" "$APP" >/dev/null
echo "Built $APP (signed: ${IDENTITY:-ad-hoc})"

if [ "${2:-}" = "--run" ]; then
  pkill -x Sotto 2>/dev/null || true
  open "$APP"
fi
