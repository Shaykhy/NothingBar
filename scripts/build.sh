#!/bin/zsh
# Build NothingBar.app (universal: Apple silicon + Intel) into build/.
#
#   scripts/build.sh                 ad-hoc signed (fine for local use)
#   SIGN_IDENTITY="Developer ID Application: …" scripts/build.sh
#                                    signed with your own identity; macOS then keeps
#                                    the Bluetooth permission across rebuilds
#   scripts/build.sh --zip           also writes build/NothingBar-<version>.zip
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-1.0.0}"
BUNDLE_ID="${BUNDLE_ID:-io.github.nothingbar.NothingBar}"
MIN_MACOS="14.0"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
SANDBOX="${SANDBOX:-1}"   # 0 = no App Sandbox (only for scripts/screenshots.sh)
APP="build/NothingBar.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleName</key><string>NothingBar</string>
  <key>CFBundleDisplayName</key><string>NothingBar</string>
  <key>CFBundleExecutable</key><string>NothingBar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>${MIN_MACOS}</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
  <key>NSBluetoothAlwaysUsageDescription</key><string>NothingBar talks to your Nothing ear (1) to show battery levels and change noise control, EQ and other settings.</string>
</dict></plist>
PLIST

cp Resources/Art/*.svg Resources/Art/*.png "$APP/Contents/Resources/"

SOURCES=(Sources/NothingBar/*.swift)
for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -parse-as-library \
    -target "${ARCH}-apple-macos${MIN_MACOS}" \
    -framework IOBluetooth \
    "${SOURCES[@]}" -o "build/obj/NothingBar-${ARCH}"
done
lipo -create build/obj/NothingBar-arm64 build/obj/NothingBar-x86_64 -output "$APP/Contents/MacOS/NothingBar"

ENTITLEMENTS=()
[[ "$SANDBOX" == 1 ]] && ENTITLEMENTS=(--entitlements Resources/NothingBar.entitlements)
codesign --force --options runtime --timestamp=none "${ENTITLEMENTS[@]}" --sign "$SIGN_IDENTITY" "$APP"
echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/NothingBar"), signed: ${SIGN_IDENTITY})"

if [[ "${1:-}" == "--zip" ]]; then
  ZIP="build/NothingBar-${VERSION}.zip"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "Packaged $ZIP"
fi
