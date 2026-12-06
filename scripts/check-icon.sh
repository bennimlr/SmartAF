#!/bin/bash
# Prüft, ob das App-Icon wirklich in der gebauten App steckt, und zeigt es so, wie der Finder es sieht.
# Aufruf: scripts/check-icon.sh <Pfad zur SmartAF.app> <Zielordner>
set -u
APP="$(cd "$1" && pwd)"; OUT="$2"; mkdir -p "$OUT"
echo "Info.plist (Icon):"
/usr/libexec/PlistBuddy -c "Print :CFBundleIconFile" "$APP/Contents/Info.plist" || true
/usr/libexec/PlistBuddy -c "Print :CFBundleIconName" "$APP/Contents/Info.plist" || true
echo "Resources:"; ls -la "$APP/Contents/Resources" | grep -i -E "icns|Assets.car" || true
fail=0
[ -f "$APP/Contents/Resources/AppIcon.icns" ] || { echo "FEHLER: AppIcon.icns fehlt"; fail=1; }
/usr/libexec/PlistBuddy -c "Print :CFBundleIconName" "$APP/Contents/Info.plist" >/dev/null 2>&1 || { echo "FEHLER: CFBundleIconName fehlt"; fail=1; }
# NSWorkspace braucht einen absoluten Pfad, sonst kommt das leere Dokument-Symbol
# Icon so rendern, wie macOS es für Finder/Dock liefert
swift - "$APP" "$OUT/app-icon.png" <<'SWIFT'
import AppKit
let a = CommandLine.arguments
let img = NSWorkspace.shared.icon(forFile: a[1])
img.size = NSSize(width: 256, height: 256)
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
SWIFT
if [ -s "$OUT/app-icon.png" ]; then
  sips -s format jpeg -s formatOptions 80 "$OUT/app-icon.png" --out "$OUT/app-icon.jpg" >/dev/null 2>&1
  echo "SHOT_BEGIN app-icon"; base64 -b 100 -i "$OUT/app-icon.jpg"; echo "SHOT_END app-icon"
fi
# Zusätzlich die icns-Datei selbst zeigen
sips -s format jpeg -Z 256 "$APP/Contents/Resources/AppIcon.icns" --out "$OUT/app-icns.jpg" >/dev/null 2>&1 && {
  echo "SHOT_BEGIN app-icns"; base64 -b 100 -i "$OUT/app-icns.jpg"; echo "SHOT_END app-icns"; }
exit $fail
