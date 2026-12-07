# SmartAF

Native Mac-App (SwiftUI) für News aus seriösen Quellen und tägliches sinnvolles Lernen.
Keine KI-Inhalte: Alles stammt von Medien, Unis, Britannica, bpb und ähnlichen Quellen.
Apple Intelligence sortiert höchstens im Hintergrund.

## Auf dem Mac starten

Voraussetzung: Xcode 16 oder neuer, macOS 15 oder neuer.

```sh
brew install xcodegen      # einmalig
xcodegen generate          # erzeugt SmartAF.xcodeproj aus project.yml
open SmartAF.xcodeproj     # dann in Xcode ⌘R
```

Oder ohne Xcode: Im Tab „Actions“ auf GitHub beim letzten Lauf `SmartAF-macos` herunterladen,
entpacken, die App mit Rechtsklick → Öffnen starten (sie ist nicht von Apple signiert).

## Aufbau

- `project.yml`: Projektbeschreibung für XcodeGen (das Xcode-Projekt wird nicht eingecheckt)
- `SmartAF/`: App-Code (App, Design, Views)
- `SmartAFTests/`: Tests
- `data/`: Quellenliste mit Ausrichtung und Vertrauenswert (`outlets.json`), Feeds (`feeds.json`), Lernkatalog und weitere Listen.
  Die Wortlisten `geo.json` (Länder) und `themen.json` (Begriffe, Monitor-Ebenen, Stoppwörter) gelten für Mac und Android;
  `testfaelle.json` enthält Beispiele, die beide Apps gleich einordnen müssen. Neue Listen kommen nach `data/`, nicht in den Code.
- `scripts/screenshots.sh`: startet die App je Tab und macht Screenshots (läuft in der CI)

## Plan

Gebaut in 8 Schritten, je ein PR:
1. Aufräumen und Grundgerüst
2. Quellen und schnelles Laden
3. News-Ansicht
4. Lesen in der App
5. Markieren, Notizen, Speichern
6. Lernen
7. Lernpakete einfügen
8. Apple Intelligence im Hintergrund
