#!/usr/bin/env bash
# Copies the Solar icons Sotto uses into Resources/Icons, cleaned for macOS
# (plain black fills, duotone opacity as an attribute).
# Usage: scripts/import-icons.sh /path/to/solar-icons-repo
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="$1/packages/rails/lib/solar_icons/icons"
ICONS=(sunrise history pen-new-round book-bookmark settings checklist-minimalistic
       stars chat-round-dots letter code-square notes info-circle copy magnifier
       close-circle square-arrow-right-up lock-keyhole-minimalistic check-circle
       microphone-3 laptop-minimalistic bolt cloud soundwave cloud-download)
# One style everywhere: Bold Duotone.
for style in bold-duotone; do
  mkdir -p "Resources/Icons/$style"
  for icon in "${ICONS[@]}"; do
    python3 -I scripts/clean_svg.py "$SRC/$style/$icon.svg" "Resources/Icons/$style/$icon.svg"
  done
done
echo "Imported ${#ICONS[@]} icons"
