#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=release ./scripts/build-app.sh

pkill -f "DuoSwitcher.app/Contents/MacOS/DuoSwitcher" || true
sleep 1
rm -rf /Applications/DuoSwitcher.app
ditto build/release/DuoSwitcher.app /Applications/DuoSwitcher.app
open /Applications/DuoSwitcher.app
echo "Installed: /Applications/DuoSwitcher.app"
