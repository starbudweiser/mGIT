#!/bin/zsh
# Compile AppIcon.icon (format Apple) en compile/Assets.car : le fond garde sa couleur quand macOS affiche les icônes en sombre.
# Le fond est un calque de l'image, et non le remplissage de l'icône, que macOS remplace par du noir.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p compile
xcrun actool "$PWD/AppIcon.icon" --compile "$PWD/compile" --platform macosx --minimum-deployment-target 15.0 --app-icon AppIcon \
  --output-partial-info-plist "$(mktemp)" >/dev/null
[ -f compile/Assets.car ]
