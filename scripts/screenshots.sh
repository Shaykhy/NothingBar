#!/bin/zsh
# Rebuild the app and regenerate the README screenshots in docs/screenshots/.
# Uses sample data, so no earbuds or Bluetooth permission are needed.
set -euo pipefail
cd "$(dirname "$0")/.."
# Unsandboxed so it can write into the repo; it never uses Bluetooth.
SANDBOX=0 scripts/build.sh
build/NothingBar.app/Contents/MacOS/NothingBar --render-screenshots "$PWD/docs/screenshots"
echo "Rebuilding the normal (sandboxed) app…"
scripts/build.sh
