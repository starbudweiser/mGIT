#!/bin/zsh
# Construit, notarise et prépare l'archive de release GitHub pour mGIT.
set -euo pipefail
cd "$(dirname "$0")"

NO_INSTALL=1 ./build_app.sh

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
mkdir -p dist
ZIP="dist/mGIT-${VERSION}.zip"
rm -f "$ZIP"

NOTARIZE="/Volumes/OWC 6To/TAF/DEV/_TOOLS/notarize_app.sh"
if [ -x "$NOTARIZE" ]; then
  "$NOTARIZE" "mGIT.app"
fi

ditto -c -k --sequesterRsrc --keepParent "mGIT.app" "$ZIP"
echo "Archive prête : $ZIP"
