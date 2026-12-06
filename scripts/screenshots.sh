#!/bin/zsh
# Rebuild the app and regenerate the README screenshots in docs/screenshots/.
# Uses sample data, so no earbuds or Bluetooth permission are needed.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh
build/NothingBar.app/Contents/MacOS/NothingBar --render-screenshots docs/screenshots
