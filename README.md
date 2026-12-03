# SmartAF

News und Lernen an einem Ort, für Mac und Android, aus **einer** Flutter-Codebasis.

- **News:** Schlagzeilen aus den RSS-Feeds seriöser Medien (ORF, Der Standard, NYT, FT, tagesschau, BBC, …),
  nach Bereich filterbar. Abo-Medien (FT, Economist, NYT, …) zeigen nur Schlagzeile und Teaser; gelesen wird im
  Browser mit deinem eigenen Login. Quellen: [`assets/news_sources.json`](assets/news_sources.json).
- **Lernen:** Kategorien (Geschichte, Politik, Wirtschaft, Wissenschaft, Kultur) mit **Lernpaketen**. Jeden Tag schlägt
  die App eine Lektion vor; eine Lektion ist eine Leitfrage plus Links zu seriösen Quellen (bpb, Britannica,
  Parlament, Universitäten, Institutionen; Wikipedia nur, wenn es nichts Gleichwertiges gibt).
- **Eigene Themen:** Lass dir von Claude ein Lernpaket schreiben und füge es unter *Lernen → Paket hinzufügen* ein.
  Vorlage und Format: [docs/lernpaket.md](docs/lernpaket.md).

In der App steckt keine KI und es wird kein Inhalt generiert. Pakete ordnen nur Quellen; der Inhalt kommt von den
verlinkten Seiten.

Fortschritt und eigene Pakete werden lokal auf dem Gerät gespeichert (vorerst kein Sync).

## Bauen

Flutter 3.50 (stable):

```bash
flutter pub get
flutter test
flutter run -d macos        # Mac
flutter run -d <android-id> # Android
```

Jeder Pull Request baut über GitHub Actions eine Android-APK und eine Mac-App; beide liegen als Artefakte am Lauf
(*Actions → Build → Artifacts*).

## Aufbau

```
lib/models/       Lernpaket- und News-Datenmodell
lib/services/     Feed-Parser, News laden, Pakete & Fortschritt, Tageslektion
lib/ui/           News, Lernen (Kategorien, Paket, Lektion), Paket-Import
assets/           News-Quellen, Kategorien, eingebaute Lernpakete
data/outlets.json Vertrauens- und Ausrichtungsdaten der Medien (aus v1, für später)
```

Die alte Version (Swift für Mac, Kotlin für Android) liegt in der Git-Historie vor diesem Umbau.
