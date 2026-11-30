#!/bin/bash
# Regenerates Resources/AppIcon.icns from tools/make_icon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
swift tools/make_icon.swift "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o Resources/AppIcon.icns
cp "$TMP/AppIcon.iconset/icon_512x512@2x.png" Resources/AppIcon-preview.png
rm -rf "$TMP"
echo "Wrote Resources/AppIcon.icns"
