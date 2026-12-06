# Lernpaket-Format

Ein Lernpaket ist ein JSON-Text, den du in SmartAF unter **Lernen → Paket einfügen** einfügst.
Es enthält nur Links zu seriösen Quellen, keine selbst geschriebenen Texte.

```json
{
  "format": "smartaf-paket",
  "version": 1,
  "id": "boerse",
  "title": "Börse",
  "symbol": "chart.line.uptrend.xyaxis",
  "color": "2D7A57",
  "steps": [
    {
      "title": "Was ist eine Aktie?",
      "resources": [
        { "title": "Stocks and bonds", "source": "Khan Academy", "kind": "kurs",
          "url": "https://www.khanacademy.org/…", "lang": "en" }
      ]
    }
  ],
  "more": [ … weitere Quellen ohne Reihenfolge … ],
  "feeds": [
    { "name": "tagesschau – Finanzen", "url": "https://www.tagesschau.de/…", "language": "de" }
  ]
}
```

- `id`: kurz, nur Kleinbuchstaben und Bindestriche. Gleiche ID ersetzt ein vorhandenes Paket.
- `kind`: `artikel`, `video`, `podcast`, `doku`, `kurs` oder `website`.
- Podcasts mit `"feed": "<RSS-Adresse>"` werden in der App mit Folgenliste und Player geöffnet.
- `feeds`: RSS-Feeds; ihre Meldungen erscheinen in den News und unter „News zum Thema“.
- Nur `https`-Adressen. Wikipedia nur, wenn es nichts Besseres gibt (die App warnt).

Beispiel: [`data/pakete/boerse.json`](../data/pakete/boerse.json). Vorlage für Claude: [`paket-prompt.md`](paket-prompt.md).
