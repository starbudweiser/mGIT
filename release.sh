#!/bin/zsh
# Construit, notarise et prépare l'archive de release GitHub pour mGIT.
set -euo pipefail
cd "$(dirname "$0")"

NO_INSTALL=1 ./build_app.sh

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
mkdir -p dist
ZIP="dist/mGIT-${VERSION}.zip"
rm -f "$ZIP"

# L'archive publiée est celle de la copie notarisée et agrafée, pas celle de l'appli locale.
DIST="$PWD/dist/notarized" "/Volumes/OWC 6To/TAF/DEV/_TOOLS/notarize_app.sh" "mGIT.app"
cp dist/notarized/mGIT.zip "$ZIP"
echo "Archive prête : $ZIP"
