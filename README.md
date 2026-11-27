# SmartAF

A native macOS app (SwiftUI) for learning something genuinely new every day – without AI-generated content.

- **Heute**: one important Wikipedia article you haven't seen yet (the topic rotates daily), Wikipedia's article and picture of the day, "on this day" events, the newest video from a hand-picked channel, and how many cards are due.
- **Wiederholen**: your flashcards from **Schicht Habits**, with the same spaced repetition (simplified SM-2, grades Nochmal / Schwer / Gut / Leicht, 10 new cards a day, categories interleaved) and all card types (Fakt, Artikel, Warum, Lückentext, Reihenfolge, Bild). Grades go straight back to Firestore, so the web app sees them (incl. XP and statistics). Works offline; answers are sent later.
- **Themen**: eleven topic pages (Geschichte, Menschen, Geographie, Politik/Wirtschaft, Naturwissenschaft, Körper & Psyche, Technik, Mathe, Kultur, Philosophie, Sprache & Alltag), each with *Entdecken*, *Videos*, *Artikel*, your *Karten* and *Quellen*.

## Why the content is "not too basic, not too niche"

Discoveries come from Wikipedia's [Vital articles](https://en.wikipedia.org/wiki/Wikipedia:Vital_articles) – lists of the 10,000 (level 4) / 50,000 (level 5) topics Wikipedia's editors consider most important. That rules out trivia; articles you have seen never come back, which rules out the hundredth repetition. German articles are used when they exist.

Videos and articles come only from human-made, well-known educational sources (Kurzgesagt, Veritasium, 3Blue1Brown, Terra X, maiLab, Quanta Magazine, Our World in Data, Smithsonian, Aeon …). Add or remove sources per topic under *Quellen* (YouTube `@handle` or any RSS/Atom feed).

## Install

```bash
./scripts/install.sh        # builds a release and installs ~/Applications/SmartAF.app
```

Needs macOS 14+ and the Xcode command line tools (`xcode-select --install`). Tests: `swift test`.

## Connect Schicht Habits

In Schicht Habits: **Profil → Daten → „SmartAF verbinden“** copies a connect code. Paste it in SmartAF → Einstellungen. The code is the Firebase refresh token of your login (treat it like a password; it is kept in the macOS keychain). Firestore security rules apply exactly as in the web app.

## Data model (portable, for a later Android app)

See [docs/data-model.md](docs/data-model.md). All learning logic is in `Sources/SmartAFCore` (no UI), a 1:1 port of Schicht Habits' `static/core.js` / `static/learn.js`.
