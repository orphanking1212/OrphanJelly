#!/usr/bin/env bash
# Adds OrphanJelly to the app menu and the desktop. Run it again after moving
# this folder. With --remove it takes the shortcuts away.
set -euo pipefail

ID=io.github.orphanking1212.OrphanJelly
HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
MENU="$DATA/applications/$ID.desktop"
ICON="$DATA/icons/hicolor/512x512/apps/$ID.png"
DESK="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
[ -n "$DESK" ] || DESK="$HOME/Desktop"

refresh() {
  update-desktop-database "$DATA/applications" >/dev/null 2>&1 || true
  gtk-update-icon-cache -t "$DATA/icons/hicolor" >/dev/null 2>&1 || true
}

if [ "${1:-}" = --remove ]; then
  rm -f "$MENU" "$ICON" "$DESK/$ID.desktop"
  refresh
  echo "The shortcuts are gone. Delete this folder to remove the app too."
  exit 0
fi

[ -f "$HERE/orphanjelly" ] || { echo "Keep this script next to the orphanjelly program."; exit 1; }
case "$HERE" in
  *%*) echo "Linux menus cannot open programs from a folder with % in its name. Rename it first."; exit 1 ;;
esac
chmod +x "$HERE/orphanjelly"

# The Exec line has quoting rules of its own.
EXEC="$HERE/orphanjelly"
EXEC="${EXEC//\\/\\\\\\\\}"
EXEC="${EXEC//\"/\\\\\"}"
EXEC="${EXEC//\`/\\\\\`}"
EXEC="${EXEC//\$/\\\\\$}"

mkdir -p "$(dirname "$MENU")" "$(dirname "$ICON")"
cp "$HERE/orphanjelly.png" "$ICON"
cat > "$MENU" <<EOF
[Desktop Entry]
Type=Application
Name=OrphanJelly
GenericName=Jellyfin client
Comment=Watch your Jellyfin library
Exec="$EXEC"
Icon=$ID
Terminal=false
Categories=AudioVideo;Video;Player;
Keywords=jellyfin;movies;series;tv;
StartupWMClass=$ID
EOF
chmod +x "$MENU"

# The home folder itself means there is no desktop folder.
if [ -d "$DESK" ] && [ "$DESK" != "$HOME" ]; then
  cp "$MENU" "$DESK/$ID.desktop"
  chmod +x "$DESK/$ID.desktop"
  gio set "$DESK/$ID.desktop" metadata::trusted true >/dev/null 2>&1 || true
fi
refresh
echo "OrphanJelly is in your app menu and on your desktop."
