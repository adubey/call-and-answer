#!/bin/bash
# Builds "Call and Answer.app" in this folder. Needs only the Xcode command line tools.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP="Call and Answer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp data/songs.txt "$APP/Contents/Resources/songs.txt"
cp "$(swift build -c release --show-bin-path)/CallAndAnswer" "$APP/Contents/MacOS/CallAndAnswer"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Call and Answer</string>
  <key>CFBundleIdentifier</key><string>local.callandanswer</string>
  <key>CFBundleExecutable</key><string>CallAndAnswer</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign -s - --force "$APP" >/dev/null 2>&1 || true
echo "Built: $PWD/$APP"
