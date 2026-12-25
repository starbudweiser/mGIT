#!/bin/zsh
# Construit « mGIT.app » (et le binaire compagnon mgit pour CLI + MCP), la signe et l'installe dans
# ~/Applications/Applications Personnelles.
# DEV=1 : édition de développement « mGIT Dev.app » (fr.stephan.mgit.dev, données remises à zéro), jamais installée.
set -euo pipefail
cd "$(dirname "$0")"

APP="mGIT.app"
if [ -n "${DEV:-}" ]; then
  APP="mGIT Dev.app"
  NO_INSTALL=1
  rm -rf "$HOME/Library/Application Support/mGIT Dev"
fi

DEST="$HOME/Applications/Applications Personnelles"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

cp "$BIN_DIR/mGIT" "$APP/Contents/MacOS/mGIT"
cp "$BIN_DIR/mgit-cli" "$APP/Contents/MacOS/mgit-cli"
chmod +x "$APP/Contents/MacOS/mGIT" "$APP/Contents/MacOS/mgit-cli"

if [ -f assets/AppIcon.icns ]; then
  cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi
[ -f assets/compile/Assets.car ] || ./assets/make_car.sh
cp assets/compile/Assets.car "$APP/Contents/Resources/"
cp -R Resources/fonts "$APP/Contents/Resources/fonts"
cp Resources/Info.plist "$APP/Contents/Info.plist"

if [ -n "${DEV:-}" ]; then
  /usr/libexec/PlistBuddy \
    -c "Set :CFBundleIdentifier fr.stephan.mgit.dev" \
    -c "Set :CFBundleName mGIT Dev" \
    "$APP/Contents/Info.plist"
fi

SIGN="/Volumes/OWC 6To/TAF/DEV/_TOOLS/sign_app.sh"
if [ -x "$SIGN" ]; then
  "$SIGN" "$APP"
else
  codesign --force --deep -s - "$APP"
fi

if [ -z "${NO_INSTALL:-}" ]; then
  mkdir -p "$DEST"
  pkill -x mGIT 2>/dev/null || true
  rm -rf "$DEST/$APP"
  cp -R "$APP" "$DEST/$APP"
  echo "Installée : $DEST/$APP"
fi

echo "OK : $APP"
