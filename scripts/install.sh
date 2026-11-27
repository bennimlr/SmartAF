#!/bin/bash
# Builds SmartAF and installs it as a real app in ~/Applications (no Xcode project needed).
set -euo pipefail
cd "$(dirname "$0")/.."

APP="${INSTALL_DIR:-$HOME/Applications}/SmartAF.app"
swift build -c release --product SmartAF
BIN="$(swift build -c release --show-bin-path)/SmartAF"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/SmartAF"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"; fi
# ad-hoc signature so macOS starts it without complaints and the keychain remembers it
codesign --force --deep --sign - "$APP"
echo "Installed $APP"
if [ "${NO_OPEN:-}" != "1" ]; then open "$APP"; fi
