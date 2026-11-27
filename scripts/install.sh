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
# Sign with your Apple Development certificate if there is one: the signature then stays the same across builds,
# so the keychain remembers "Immer erlauben". Otherwise ad-hoc (the keychain may ask again after each build).
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Apple Development: [^"]*"' | tr -d '"' || true)}"
if [ -n "$IDENTITY" ] && codesign --force --deep --sign "$IDENTITY" "$APP" 2>/dev/null; then
  echo "Signed with $IDENTITY"
else
  codesign --force --deep --sign - "$APP"
fi
echo "Installed $APP"
if [ "${NO_OPEN:-}" != "1" ]; then open "$APP"; fi
