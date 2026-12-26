#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

CONFIG="${CONFIG:-debug}"
swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

if [ "$CONFIG" = "release" ]; then
    APP="build/release/DuoSwitcher.app"
else
    APP="build/DuoSwitcher.app"
fi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN_DIR/DuoSwitcher" "$APP/Contents/MacOS/DuoSwitcher"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
cp -R Resources/Flags "$APP/Contents/Resources/"
if [ -f Resources/AppIcon.icns ]; then
    cp Resources/AppIcon.icns "$APP/Contents/Resources/"
fi

KEYCHAIN="$PWD/.signing/dev.keychain-db"
if [ ! -f "$KEYCHAIN" ]; then
    ./scripts/setup-signing.sh
fi
security unlock-keychain -p "duoswitcher-dev" "$KEYCHAIN"
HASH=$(security find-certificate -c "DuoSwitcher Dev" -Z "$KEYCHAIN" | awk '/SHA-1/{print $3}')
codesign --force --keychain "$KEYCHAIN" --sign "$HASH" "$APP"
echo "Done: $APP"
