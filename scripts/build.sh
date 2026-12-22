#!/usr/bin/env bash
# Builds build/Sotto.app. Usage: [UNIVERSAL=1] scripts/build.sh [release|debug] [--run]
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/Sotto.app"

# UNIVERSAL=1 builds for Apple silicon and Intel in one app.
ARCHS=()
if [ "${UNIVERSAL:-}" = "1" ]; then ARCHS=(--arch arm64 --arch x86_64); fi
# SwiftPM stamps the app as built with the macOS 14 SDK, which makes newer
# systems draw the old window style (small traffic lights, tighter corners).
# Stamp the SDK really used; the app still runs on macOS 14.
MIN="$(/usr/libexec/PlistBuddy -c 'Print LSMinimumSystemVersion' Resources/Info.plist)"
SDK=(-Xlinker -platform_version -Xlinker macos -Xlinker "$MIN" -Xlinker "$(xcrun --sdk macosx --show-sdk-version)")
swift build -c "$CONFIG" ${ARCHS[@]+"${ARCHS[@]}"} "${SDK[@]}"
BIN="$(swift build -c "$CONFIG" ${ARCHS[@]+"${ARCHS[@]}"} --show-bin-path)"


rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Sotto" "$APP/Contents/MacOS/Sotto"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Layered app icon (Icon Composer format): light, dark, clear and tinted
# appearances via Assets.car, plus a flat .icns for older macOS.
xcrun actool Resources/Sotto.icon --compile "$APP/Contents/Resources" --platform macosx \
  --minimum-deployment-target 14.0 --app-icon Sotto \
  --output-partial-info-plist "$(mktemp -d)/icon.plist" >/dev/null
cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"
cp -R Resources/Sounds "$APP/Contents/Resources/Sounds"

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
