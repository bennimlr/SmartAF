# SmartAF für Android

Native Android-App (Kotlin, Jetpack Compose, Material 3). Gleiche Inhalte und Regeln wie die Mac-App:
nur seriöse Quellen, keine KI-Texte. Die Quellenlisten, der Lernkatalog und die Wortlisten kommen
direkt aus `../data/` und werden beim Bauen in die App gepackt.

- `core/`: Logik ohne Android (Quellen, Feeds lesen, Zusammenfassen, Länder, Lernpakete …), mit Tests.
  Läuft auch ohne Android-SDK: `gradle -PnurCore :core:test`
- `app/`: die App (Oberfläche, Laden, Lesen, Speichern)

Bauen mit Android-SDK: `./gradlew :app:assembleRelease` (APK unter `app/build/outputs/apk/release/`).
