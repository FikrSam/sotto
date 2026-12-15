#!/usr/bin/env bash
# Copies the Mynaui solid icons Sotto uses into Resources/Icons/solid, under
# Sotto's own names (left), so the code never depends on the library's names.
# Usage: scripts/import-icons.sh /path/to/mynaui-icons
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="$1/icons-solid"
DEST="Resources/Icons/solid"
rm -rf Resources/Icons && mkdir -p "$DEST"
while read -r name file; do
  [ -z "$name" ] && continue
  python3 -I scripts/clean_svg.py "$SRC/$file.svg" "$DEST/$name.svg"
done <<'MAP'
history     clock-circle
pen         pen
book        book-open
microphone  microphone
settings    cog
checklist   list-check
sparkles    sparkles
chat        chat-dots
mail        mail
code        code-square
notes       file-text
info        info-circle
copy        copy
search      search
close       x-circle
external    arrow-up-right-square
lock        lock-keyhole
check       check-circle
laptop      monitor
bolt        lightning
cloud       cloud
waveform    activity
MAP
cp "$1/LICENSE" Resources/Icons/LICENSE
echo "Imported $(ls "$DEST" | wc -l | tr -d ' ') icons"
