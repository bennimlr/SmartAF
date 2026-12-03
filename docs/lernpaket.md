# Lernpakete

Ein Lernpaket ist eine kleine JSON-Datei: ein Thema, eine Reihe von Lektionen und pro Lektion Links zu seriösen
Quellen. Die App zeigt die Lektionen und öffnet die Quellen; sie erzeugt selbst keinen Inhalt.

## So bekommst du ein neues Paket

1. Kopiere die Vorlage unten zu Claude und ersetze `<THEMA>`.
2. Kopiere Claudes Antwort (nur den JSON-Block).
3. In der App: *Lernen → Paket hinzufügen*, einfügen, *Prüfen*, *Paket hinzufügen*.

Ein Paket mit derselben `id` ersetzt das alte; dein Fortschritt bleibt erhalten.

## Vorlage für Claude

```text
Erstelle ein SmartAF-Lernpaket zum Thema: <THEMA>

Regeln:
- Antworte nur mit einem JSON-Block im Format unten (format "smartaf-lernpaket", version 1).
- 5 bis 12 Lektionen. "ordered": true, wenn die Lektionen aufeinander aufbauen, sonst false.
- Jede Lektion: kurzer Titel, eine Leitfrage ("question") und 1 bis 3 Quellen.
- Quellen nur von seriösen Seiten: Fachinstitutionen, Behörden, Notenbanken, Universitäten, bpb, Britannica,
  Qualitätsmedien. Wikipedia nur, wenn es nichts Gleichwertiges gibt. Bevorzugt Deutsch, sonst Englisch.
- Nur https-Links zu Seiten, die es wirklich gibt. Prüfe jeden Link.
- Schreib keine eigenen Erklärungen oder Fakten in das Paket. Titel und Leitfragen ordnen nur.
- "category": eine von geschichte, politik, wirtschaft, wissenschaft, kultur, oder ein neues Wort für eine neue
  Kategorie.
- "news": passende RSS-Feeds seriöser Medien zum Thema (optional) und 3 bis 8 Stichwörter, mit denen die App
  aktuelle Schlagzeilen zum Thema findet.
```

## Format

```json
{
  "format": "smartaf-lernpaket",
  "version": 1,
  "id": "kurzer-eindeutiger-name",
  "title": "Titel des Pakets",
  "category": "wirtschaft",
  "description": "Ein Satz, worum es geht.",
  "ordered": true,
  "lessons": [
    {
      "id": "lektion-1",
      "title": "Titel der Lektion",
      "question": "Leitfrage, die die Lektion beantwortet?",
      "sources": [
        { "publisher": "OeNB", "title": "Titel der Seite", "url": "https://…", "language": "de" }
      ]
    }
  ],
  "news": {
    "feeds": [ { "name": "Name des Feeds", "url": "https://…" } ],
    "keywords": [ "Stichwort", "…" ]
  }
}
```

Die App prüft beim Einfügen: richtiges Format, mindestens eine Lektion, jede Lektion mit mindestens einer Quelle,
nur https-Links, keine doppelten Lektions-Ids. Fehler werden auf Deutsch angezeigt.

Eingebaute Pakete liegen in [`assets/packs/`](../assets/packs/).
