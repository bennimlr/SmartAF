#!/usr/bin/env bash
# Startet die Android-App im Emulator, geht durch alle Tabs, macht Bildschirmfotos und prüft auf Abstürze.
set -u
APK="$1"; OUT="$2"; mkdir -p "$OUT"
PKG=at.bennimlr.smartaf
adb install -r "$APK"
adb logcat -c
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 30

# Fotos auch ins Log (base64), damit man sie ohne Artefakt-Download ansehen kann
shot() {
  adb exec-out screencap -p > "$OUT/$1.png"
  echo "SHOT_BEGIN $1"; base64 -w 0 "$OUT/$1.png"; echo; echo "SHOT_END $1"
}
# Tippt auf das Element mit dieser Beschreibung oder diesem Text
tap() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
  local xy
  xy=$(python3 - "$1" <<'PY'
import re, sys
name = sys.argv[1]
xml = open('/tmp/ui.xml', encoding='utf-8').read()
for m in re.finditer(r'<node [^>]*>', xml):
    n = m.group(0)
    if f'content-desc="{name}"' in n or f'text="{name}"' in n:
        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
        x1, y1, x2, y2 = map(int, b.groups())
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
PY
)
  if [ -z "$xy" ]; then echo "nicht gefunden: $1"; return 1; fi
  adb shell input tap $xy
}

shot 1-heute
adb shell input swipe 540 1800 540 600 400; sleep 2; shot 1b-heute-unten
tap News && sleep 10 && shot 2-news
adb shell input tap 540 1500; sleep 8; shot 2b-meldung
adb shell input keyevent KEYCODE_BACK; sleep 3
tap Lernen && sleep 8 && shot 3-lernen
adb shell input swipe 540 1800 540 600 400; sleep 2; shot 3b-lernen-unten
tap Monitor && sleep 45 && shot 4-monitor
adb shell input swipe 540 1900 540 900 400; sleep 3; shot 4b-monitor-unten
tap Bibliothek && sleep 6 && shot 5-bibliothek
tap Einstellungen && sleep 4 && shot 6-einstellungen
adb shell input keyevent KEYCODE_BACK; sleep 2

adb logcat -d > "$OUT/logcat.txt"
echo "--- Karte (MapLibre) ---"; grep -iE "mbgl|maplibre" "$OUT/logcat.txt" | grep -v " D " | head -40
if grep -q "FATAL EXCEPTION" "$OUT/logcat.txt"; then
  echo "ABSTURZ:"; grep -A40 "FATAL EXCEPTION" "$OUT/logcat.txt" | head -80
  exit 1
fi
adb shell pidof $PKG >/dev/null || { echo "App läuft nicht mehr"; exit 1; }
echo "Kein Absturz"
