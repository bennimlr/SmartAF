# SmartAF für Android

Die Android-Version von SmartAF (Kotlin + Jetpack Compose), synchron mit der Mac-App.

## Sync

Beide Apps lesen und schreiben dasselbe Dokument `users/{uid}/tracker/smartaf` (Feld `data`, siehe
[docs/data-model.md](../docs/data-model.md)) im Schicht-Habits-Firebase. Verbunden wird mit demselben Code wie auf dem
Mac (Schicht Habits → Profil → „SmartAF verbinden“). Zusammengeführt wird genau wie in `LearnProgress.merged`:
`seen`/`done` vereinigt, `perDay` Maximum, Quellen von der neueren Kopie, Einträge/Highlights/Bewertungen/Glossar pro Id
nach `updatedAt`, `resurface` nach Stufe. Felder, die die Android-App nicht kennt, bleiben unverändert erhalten.

Synchronisiert wird beim Öffnen der App und ein paar Sekunden nach jeder Änderung.

## Was drin ist

- **Heute**: Wiederentdecken (3/10/30 Tage), Weitermachen, Neues aus deinen Quellen mit Zeitfilter
- **Themen**: die 12 Themen mit allen eingebauten Quellen (aus `Topics.swift` exportiert: `scripts/android-topics.py`)
- **Meine Liste**: Später, Erledigt, Archiv
- **Highlights**: Suche, Notiz bearbeiten, löschen, als Karte in die Schicht-Habits-Inbox
- **Reader**: Readability-Lesemodus, Markieren mit Pflicht-Notiz (wörtlich geprüft), Kontrast-Modus, Feynman-Karte und Sterne
- **Videos**: YouTube-Player mit Transkript (antippen springt hin, gedrückt halten markiert)
- **Podcasts**: Wiedergabe im Hintergrund, Kapitel, Geschwindigkeit, Momente merken
- **Quellen**: ein-/ausschalten, eigene hinzufügen (RSS, @YouTube, Podcast), Abo-Quellen mit deinem eigenen Login
- Links aus anderen Apps teilen → landen auf „Später“

Keine KI, nichts generiert: sortiert wird nach Aktualität, Mischung der Quellen und deinen Sternen pro Quelle.

## Bauen

Der Workflow `.github/workflows/android.yml` baut bei jedem Push in `android/` ein unsigniertes Release-APK.
Der Signierschlüssel liegt nicht im Repo; signiert wird danach mit demselben Schlüssel, damit Updates über die
vorige Version installieren. Mit `SMARTAF_KEYSTORE` / `SMARTAF_KEYSTORE_PASSWORD` in der Umgebung signiert Gradle selbst.
