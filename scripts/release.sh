#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=release ./scripts/build-app.sh

APP="build/release/DuoSwitcher.app"
VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
ZIP="build/DuoSwitcher-$VERSION.zip"
DMG="build/DuoSwitcher-$VERSION.dmg"
VOLUME="DuoSwitcher $VERSION"

codesign --verify --strict "$APP"
rm -f "$ZIP" "$DMG"
ditto -c -k --norsrc --keepParent "$APP" "$ZIP"

if [ -e "/Volumes/$VOLUME" ]; then
    echo "Eject the disk '$VOLUME' first"
    exit 1
fi

WORK="$(mktemp -d)"
trap 'hdiutil detach "/Volumes/$VOLUME" -quiet 2>/dev/null || true; rm -rf "$WORK"' EXIT
mkdir -p "$WORK/disk/.background"
ditto "$APP" "$WORK/disk/DuoSwitcher.app"
ln -s /Applications "$WORK/disk/Applications"
cp tools/dmg/background.tiff "$WORK/disk/.background/"

hdiutil create -quiet -volname "$VOLUME" -srcfolder "$WORK/disk" -fs HFS+ -format UDRW "$WORK/draft.dmg"
hdiutil attach -quiet -readwrite -noverify -noautoopen "$WORK/draft.dmg"

osascript <<SCRIPT
tell application "Finder"
    tell disk "$VOLUME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set bounds of container window to {300, 200, 900, 608}
        set options to icon view options of container window
        set arrangement of options to not arranged
        set icon size of options to 112
        set text size of options to 13
        set background picture of options to file ".background:background.tiff"
        set position of item "DuoSwitcher.app" of container window to {155, 175}
        set position of item "Applications" of container window to {445, 175}
        update without registering applications
        delay 2
        close
    end tell
end tell
SCRIPT

sync
hdiutil detach -quiet "/Volumes/$VOLUME"
hdiutil convert -quiet "$WORK/draft.dmg" -format UDZO -imagekey zlib-level=9 -o "$DMG"

echo "Done: $ZIP and $DMG"
shasum -a 256 "$ZIP" "$DMG"
