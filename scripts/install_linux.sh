#!/usr/bin/env bash
# install_linux.sh - install the Chancel Linux desktop build + icons.
#
#   ./scripts/install_linux.sh                 # build (if needed) + user install to ~/.local
#   ./scripts/install_linux.sh --system         # install to /opt/chancel + /usr/share (needs sudo)
#   ./scripts/install_linux.sh --no-build       # install existing build/ bundle only
#
# Installs: app bundle, hicolor icons (generated from assets/app_icon.png),
# and the com.genesis.chancel.desktop launcher so the dock/taskbar
# shows the proper icon (StartupWMClass matches the GTK application ID).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
APP_ID="com.genesis.chancel"
ICON_SRC="$PROJECT_ROOT/assets/app_icon.png"
BUNDLE="$PROJECT_ROOT/build/linux/x64/release/bundle"

# The bundle lives in its own prefix. Never install into the application
# support directory: that is where the app keeps its database, caches and
# extensions, and replacing it would silently wipe user data.
PREFIX="$HOME/.local/lib/chancel"
APPS_DIR="$HOME/.local/share/applications"
ICONS_DIR="$HOME/.local/share/icons"
SYSTEM=0
BUILD=1

for arg in "$@"; do
  case "$arg" in
    --system) SYSTEM=1 ;;
    --no-build) BUILD=0 ;;
    *) echo "Unknown arg: $arg" >&2; exit 1 ;;
  esac
done

if [ "$SYSTEM" -eq 1 ]; then
  PREFIX="/opt/chancel"
  APPS_DIR="/usr/share/applications"
  ICONS_DIR="/usr/share/icons"
fi

if [ "$BUILD" -eq 1 ]; then
  echo "==> fetching data assets..."
  python3 "$SCRIPT_DIR/fetch_data_assets.py"
  echo "==> flutter pub get..."
  (cd "$PROJECT_ROOT" && flutter pub get)
  echo "==> flutter build linux --release..."
  (cd "$PROJECT_ROOT" && flutter build linux --release)
fi

[ -x "$BUNDLE/chancel" ] || { echo "No bundle at $BUNDLE — build first." >&2; exit 1; }
[ -f "$ICON_SRC" ] || { echo "Icon source missing: $ICON_SRC" >&2; exit 1; }

echo "==> installing bundle to $PREFIX ..."
if [ "$SYSTEM" -eq 1 ]; then sudo rm -rf "$PREFIX"; sudo mkdir -p "$PREFIX";
else rm -rf "$PREFIX"; mkdir -p "$PREFIX"; fi
cp -r "$BUNDLE"/. "$PREFIX"/
chmod +x "$PREFIX/chancel"

echo "==> generating hicolor icons..."
for size in 16 24 32 48 64 128 256 512; do
  dest="$ICONS_DIR/hicolor/${size}x${size}/apps/$APP_ID.png"
  if [ "$SYSTEM" -eq 1 ]; then sudo mkdir -p "$(dirname "$dest")"; else mkdir -p "$(dirname "$dest")"; fi
  S="$size" SRC="$ICON_SRC" DEST="$dest" python3 -c \
    "import os; from PIL import Image; s=int(os.environ['S']); \
     Image.open(os.environ['SRC']).convert('RGBA').resize((s,s), Image.LANCZOS).save(os.environ['DEST'])"
  if [ "$SYSTEM" -eq 1 ]; then sudo chmod 644 "$dest"; fi
done

echo "==> installing .desktop launcher..."
desktop_tmp="$(mktemp)"
sed "s|__EXEC__|$PREFIX/chancel %U|" "$PROJECT_ROOT/linux/$APP_ID.desktop.in" > "$desktop_tmp"
chmod 644 "$desktop_tmp"
if [ "$SYSTEM" -eq 1 ]; then sudo cp "$desktop_tmp" "$APPS_DIR/$APP_ID.desktop";
else cp "$desktop_tmp" "$APPS_DIR/$APP_ID.desktop"; fi
rm "$desktop_tmp"

command -v update-desktop-database >/dev/null && { update-desktop-database "$APPS_DIR" 2>/dev/null || true; }
command -v gtk-update-icon-cache >/dev/null && { gtk-update-icon-cache -f -t "$ICONS_DIR/hicolor" 2>/dev/null || true; }

echo "Done. Launch 'Chancel' from your app grid/dock."
