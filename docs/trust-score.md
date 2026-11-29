# Vertrauenswert und politische Ausrichtung

Gilt für alle Inhalte (News, Artikel, YouTube, Podcasts) auf Mac und Android. Niedrige Werte werden nur markiert (amber), nie ausgeblendet. Kein KI-Text: alle Werte kommen aus der Liste `data/outlets.json` oder aus festen Regeln.

## Anzeige
- 1–5 Punkte neben der Quelle, daneben eine kleine Linie links ↔ rechts (nur bei eingestuften, politischen Medien).
- Antippen/Klicken öffnet die Begründung: jede Zeile mit ihrem Effekt (+0,4 / −0,3) und Links zu den Quellen.
- Blasse Punkte = wenig Daten (keine Umfrage, keine Presserat-Daten, < 3 eigene Bewertungen).

## Berechnung (`SmartAFCore/TrustScore.swift`, `android/.../Trust.kt`)
1. **Grundwert des Mediums**: 1 + 4 × Vertrauensanteil aus dem Reuters Digital News Report 2026 (vertrauen / (vertrauen + misstrauen)). Ohne Umfrage: 3.
   Österreichischer Presserat 2025: −0,15 je festgestelltem Verstoß, höchstens −1.
2. **Signale der Meldung**: 3+ Medien berichten dasselbe +0,4, zwei +0,2, nur diese Quelle −0,2 (nur bei News); Primärquelle verlinkt (Studie, Behörde, DOI …) +0,3 (nur im Leser, wenn der Text geladen ist); Meinungsbeitrag −0,3; Agenturmeldung +0,2.
3. **Deine Sterne** am Ende jedes Beitrags: Mischung mit Gewicht n/(n+4), höchstens 50 %.
Unter 2,5 gilt als niedrig.

## Ausrichtung
- −1 (links) … +1 (rechts). AT/DE-Medien: Einordnung aus den eurotopics-Medienprofilen (Projekt der Bundeszentrale für politische Bildung): Left-wing −0,67, Centre-left −0,33, Liberal 0, Christian +0,15, Liberal-conservative +0,25, Conservative +0,4, Right-wing +0,67. Wo eurotopics nichts angibt (Krone, Heute, oe24, ORF, tagesschau, Stern), bleibt es „noch nicht eingestuft“. Der Reuters-Bericht hat keine Ausrichtung pro Medium. US/UK-Medien: AllSides-Wert (−6…+6) ÷ 6; ohne Zahl die Kategorie-Mitte (Lean Left −0,33, Center 0, Right +0,67).
- Unpolitisch: Medien mit `political: false` und unbekannte Quellen außerhalb der Themen News/Gesellschaft.
- Sonst „noch nicht eingestuft“ – es wird kein Wert erfunden.

## Liste pflegen
`data/outlets.json` bearbeiten, dann `python3 scripts/gen-outlets.py` (schreibt `Sources/SmartAFCore/OutletData.swift` und `android/app/src/main/assets/outlets.json`).
Quellen: Reuters DNR 2026 (Datawrapper-Tabellen der Länderseiten AT/DE/UK/US), Presserat AT Fallstatistik 2025, AllSides (Stand Nov 2026). Der Deutsche Presserat veröffentlicht keine Rügen pro Medium in seinen Bilanzen, daher fehlen sie für DE.
