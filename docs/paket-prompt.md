# Vorlage: Claude ein Lernpaket schreiben lassen

Am einfachsten direkt in der App: **Lernen → Paket einfügen**, Thema eingeben, **Prompt kopieren**, in einen Chat mit Claude einfügen.
Die Antwort fügst du im selben Fenster ein. Der Text der App steht in `data/paket-prompt.txt`; hier zum Nachlesen:

---

Erstelle mir ein SmartAF-Lernpaket zum Thema **<THEMA>**.

Regeln:
1. Antworte nur mit einem JSON-Codeblock im Format unten, ohne weiteren Text.
2. Schreibe keine eigenen Erklärtexte. Das Paket enthält nur Titel und Links zu bestehenden Quellen.
3. Nur seriöse, möglichst kostenlose Quellen: Universitäten (z. B. Open Yale, MIT OpenCourseWare), Khan Academy,
   öffentlich-rechtliche Sender (ORF, ARD, ZDF, BR, WDR, Deutschlandfunk, BBC), Behörden und Zentralbanken,
   Bundeszentrale für politische Bildung, Encyclopaedia Britannica, Fachmagazine. Wikipedia nur, wenn es wirklich nichts anderes gibt.
4. Prüfe jeden Link per Websuche, dass er existiert und genau auf die Quelle zeigt. Nur `https`.
5. Baue 4 bis 7 Schritte vom Einstieg zur Vertiefung, je 1 bis 3 Quellen. Mische Arten (Artikel, Video, Podcast, Kurs, Doku).
6. Für Podcasts gib zusätzlich die RSS-Adresse in `"feed"` an.
7. Füge unter `"feeds"` 3 bis 6 RSS-Feeds seriöser Medien zum Thema hinzu, damit passende News erscheinen.

Format:

```json
{
  "format": "smartaf-paket",
  "version": 1,
  "id": "kurze-id",
  "title": "Titel",
  "symbol": "SF-Symbol-Name, z. B. chart.line.uptrend.xyaxis",
  "color": "Hex ohne #, z. B. 2D7A57",
  "steps": [ { "title": "…", "resources": [ { "title": "…", "source": "…", "kind": "artikel|video|podcast|doku|kurs|website", "url": "https://…", "lang": "de|en", "feed": "https://… (nur Podcasts)" } ] } ],
  "more": [ ],
  "feeds": [ { "name": "…", "url": "https://…", "language": "de|en" } ]
}
```
