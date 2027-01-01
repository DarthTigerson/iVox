#!/bin/zsh
# Builds build/iVox.app from the SwiftPM `iVox` product (Command Line Tools only, no Xcode.app).
# Usage: scripts/make-app.sh [debug|release]   (default release)
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:-release}"

swift build -c "$CONFIG" --product iVox
BIN="$(swift build -c "$CONFIG" --product iVox --show-bin-path)/iVox"

APP=build/iVox.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/iVox"
cp packaging/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# SwiftPM resource bundle (iPod pictures). The app looks for it in Contents/Resources (see DeviceArt.swift).
RES_BUNDLE="$(dirname "$BIN")/iVox_iVox.bundle"
if [[ -d "$RES_BUNDLE" ]]; then
    cp -R "$RES_BUNDLE" "$APP/Contents/Resources/"
else
    echo "warning: $RES_BUNDLE not found; the app will draw the iPod instead" >&2
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>app.ivox.iVox</string>
    <key>CFBundleName</key><string>iVox</string>
    <key>CFBundleDisplayName</key><string>iVox</string>
    <key>CFBundleExecutable</key><string>iVox</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.1</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.music</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

# A stable identity keeps macOS "Always Allow" for iVox's Keychain items across rebuilds
# (ad-hoc signatures change every build). Create it once with scripts/setup-signing.sh.
if security find-certificate -c "iVox Dev" >/dev/null 2>&1; then
  codesign -s "iVox Dev" --force --deep "$APP"
else
  echo "note: no 'iVox Dev' identity (run scripts/setup-signing.sh); ad-hoc signing, Keychain will re-prompt after rebuilds"
  codesign -s - --force --deep "$APP"
fi
echo "Built $APP"
