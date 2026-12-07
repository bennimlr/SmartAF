#!/bin/bash
# Startet die App einmal pro Tab und speichert einen Screenshot.
# Aufruf: scripts/screenshots.sh <Pfad zur SmartAF.app> <Zielordner>
set -u
APP="$1"; OUT="$2"
mkdir -p "$OUT"
BIN="$APP/Contents/MacOS/SmartAF"
shot() {
  local name="$1"; shift
  "$BIN" "$@" >"$OUT/$name.log" 2>&1 &
  local pid=$!
  sleep "${WAIT:-6}"
  # Optional: einen Link an die laufende App schicken (z. B. smartaf://save, wie aus dem Teilen-Menü)
  if [ -n "${AFTER_OPEN:-}" ]; then open "$AFTER_OPEN"; sleep 2; fi
  # Fenster-ID der App suchen, sonst ganzen Bildschirm
  local wid
  wid=$(swift -e 'import CoreGraphics; let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]; for w in l where (w["kCGWindowOwnerName"] as? String) == "SmartAF" && (w["kCGWindowLayer"] as? Int) == 0 { print(w["kCGWindowNumber"]!); break }' 2>/dev/null)
  if [ -n "$wid" ]; then screencapture -x -o -l "$wid" "$OUT/$name.png"; else screencapture -x "$OUT/$name.png"; fi
  kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  # Verkleinerte Kopie ins Log schreiben, damit man die Bilder auch ohne Artefakt-Download sieht
  if [ -s "$OUT/$name.png" ]; then
    sips -s format jpeg -s formatOptions 55 -Z 1300 "$OUT/$name.png" --out "$OUT/$name.jpg" >/dev/null 2>&1
    echo "SHOT_BEGIN $name"; base64 -b 100 -i "$OUT/$name.jpg"; echo "SHOT_END $name"
  fi
  if [ -s "$OUT/$name.log" ]; then echo "--- $name.log"; tail -20 "$OUT/$name.log"; fi
}
WAIT=20 shot news -tab news
# Zweiter Start: Meldungen müssen sofort aus dem Speicher da sein
WAIT=2 shot news-schnellstart -tab news
WAIT=14 shot monitor -tab monitor
WAIT=14 shot monitor-land -tab monitor -monitorCountry US -monitorLayer politik
WAIT=14 shot monitor-konflikt -tab monitor -monitorConflict sudan -monitorLayer alle
WAIT=14 shot wirtschaftskalender -tab monitor -scrollTo wirtschaft
WAIT=8 shot meldung -tab news -openTop YES
WAIT=20 shot anhoeren -tab news -openTop YES -scrollTo anhoeren
WAIT=16 shot dokus -tab news -openTop YES -scrollTo dokus
WAIT=14 shot faktenchecks -tab news -openTop YES -scrollTo faktenchecks
WAIT=14 shot zahlen -tab news -openTop YES -scrollTo zahlen
WAIT=8 shot verlauf -tab news -openTop YES -openHistory YES -scrollTo verlauf
WAIT=10 shot ausgeblendet -tab news -hideFirst YES -showHidden YES
WAIT=8 shot filter-politik -tab news -topic politik
WAIT=20 shot filter-zeitung -tab news -outlet derstandard
WAIT=10 shot quellen-einstellungen -tab news -sourcesSheet YES -sources.access ohnePremium
WAIT=8 shot nutzung -tab news -usageSheet YES -usageDemo YES
WAIT=20 shot news-nur-gratis -tab news -sources.access nurGratis
WAIT=40 shot filter-lesezeit -tab news -length lang
WAIT=12 shot lesemodus -openURL "https://en.wikipedia.org/wiki/Charlemagne"
WAIT=10 shot pdf -openURL "https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf"
WAIT=25 shot video -openURL "https://www.youtube.com/watch?v=arj7oStGLkU"
shot bibliothek-gespeichert -tab bibliothek -demoLibrary YES -librarySection Gespeichert
shot bibliothek-markierungen -tab bibliothek -librarySection Markierungen
shot bibliothek-notizen -tab bibliothek -librarySection Notizen
shot bibliothek-notizbuch -tab bibliothek -librarySection Notizbuch
shot bibliothek-pinnwand -tab bibliothek -librarySection Notizen -notesBoard YES
shot bibliothek-glossar -tab bibliothek -librarySection Glossar
shot bibliothek-zeitleiste -tab bibliothek -librarySection Zeitleiste -notesBoard NO
shot bibliothek-statistik -tab bibliothek -librarySection Statistik
shot bibliothek-quellen -tab bibliothek -librarySection Quellen -demoSources YES
WAIT=14 shot haftnotiz -openURL "https://en.wikipedia.org/wiki/Charlemagne"
shot schnellnotiz -tab lernen -quickNote YES
WAIT=20 shot personen-aktuell -tab lernen -learnCategory persoenlichkeiten -peopleMode aktuell
WAIT=12 shot personen-geschichte -tab lernen -learnCategory persoenlichkeiten -peopleMode geschichte
WAIT=14 shot heute -tab heute
WAIT=14 shot begriff -tab heute -scrollTo begriff
WAIT=14 shot oesterreich -tab heute -scrollTo oesterreich
shot lernen-kategorie -tab lernen -learnCategory geschichte
WAIT=10 shot podcast -openURL "https://www.geschichte.fm/feed/mp3/"
shot lernen -tab lernen
WAIT=10 shot wissenskarte -tab lernen -scrollTo wissenskarte
WAIT=10 shot wissenskarte-voll -tab lernen -demoKnowledge YES -scrollTo wissenskarte
shot paket-einfuegen -tab lernen -pastePack YES
shot paket -tab lernen -learnPack boerse -installDemoPack YES
WAIT=20 shot paket-anhoeren -tab lernen -learnPack boerse -scrollTo anhoeren
shot lernen-mit-paket -tab lernen
shot suche -tab news -palette YES
# Später lesen: Link wie aus der Safari-Teilen-Erweiterung an die laufende App
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" || true
AFTER_OPEN="smartaf://save?url=https%3A%2F%2Fwww.nzz.ch%2Finternational%2Fbeispiel-ld.1&title=Test%20aus%20Safari%3A%20NZZ%20International" shot spaeter-lesen -tab bibliothek -librarySection Gespeichert
echo "--- Teilen-Erweiterung in der App:"; ls -la "$APP/Contents/PlugIns" || echo "FEHLT"
ls -la "$OUT"
exit 0
