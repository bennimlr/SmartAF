# SmartAF

A native macOS app (SwiftUI) for learning something genuinely new every day – without AI-generated content.

- **Heute**: an important Wikipedia article you haven't seen yet (topic rotates daily), "Dein Tag" (about five
  new things across topics from your sources), "Wiederentdecken" (your highlights and unfinished things after 3, 10
  and 30 days), Wikipedia's article and picture of the day, "on this day", due cards, a daily limit ("Heute reicht's")
  and "Ich habe … Zeit" (5 / 15 / 30 / 60+ min).
- **Wiederholen**: your flashcards from **Schicht Habits**, with the same spaced repetition (simplified SM-2, grades
  Nochmal / Schwer / Gut / Leicht, categories interleaved) and all card types. Grades go straight back to Firestore.
  Works offline; answers are sent later.
- **Themen**: twelve topic pages (incl. "Nachrichten & Hintergrund") with *Entdecken*, *Videos*, *Artikel*,
  *Podcasts*, *Karten* and *Quellen*; filters Alle / Gratis / Abo, "Nur Lohnendes", duplicates shown once.
- **Börse & Wirtschaft** (tab "Börse"): a learning path of eight modules (Börse, Bilanz lesen, Kennzahlen, Bewertung,
  Makro, Anleihen/Rohstoffe/Währungen/Derivate, Risiko & Psychologie, Praxis in Österreich) built only from real pages
  (EZB, Bundesbank, Fed, IWF, Wiener Börse, Deutsche Börse, SEC/investor.gov, MIT, Yale, NYU Stern/Damodaran, Investopedia,
  BMF, WKO, FMA, Buffett's and Howard Marks' letters; Wikipedia only as a supplement), plus the newest business news (Yahoo Finanzen,
  Reuters via Google News, CNBC, Handelsblatt, tagesschau, Die Presse, Der Standard, EZB). Terms in a headline
  (Leitzins, KGV, Anleihe …) link to the module that explains them. Videos/podcasts: Finanzfluss, Damodaran, Ben Felix,
  Planet Money, Acquired … See `Sources/SmartAFCore/Markets.swift`.
- **Meine Liste** (Queue / In Arbeit / Erledigt / Archiv) and **Highlights** (search, jump back, "Als Karte",
  Markdown export for Obsidian).
- **In-app browser** with persistent logins (for your own subscriptions), reading mode (Mozilla Readability) and
  "Ablenkungen ausblenden"; **video window** with chapters and a searchable transcript; **podcast player** with chapters.
- **Einstellungen**: Allgemein, Quellen (all sources in one table, OPML), Abos & Logins, Schicht Habits.
- **Apple Intelligence** (optional, on this Mac, free): sorts items by topic and learning value, groups duplicates,
  suggests cloze gaps / a question for your cards – it never writes the content you learn from.

Plan and status: [docs/roadmap.md](docs/roadmap.md).

## Why the content is "not too basic, not too niche"

Discoveries come from Wikipedia's [Vital articles](https://en.wikipedia.org/wiki/Wikipedia:Vital_articles) – lists of the 10,000 (level 4) / 50,000 (level 5) topics Wikipedia's editors consider most important. That rules out trivia; articles you have seen never come back, which rules out the hundredth repetition. German articles are used when they exist.

Videos, articles and podcasts come only from human-made, reputable sources (Kurzgesagt, Veritasium, 3Blue1Brown,
Terra X, maiThink X, Quanta, Our World in Data, BBC, tagesschau, ZDF, ORF, Deutschlandfunk, BR radioWissen, In Our Time
…), all checked to deliver a working feed. Subscriptions (FT, Economist, NYT, Washington Post, SZ, SPIEGEL, ZEIT,
Standard) are off by default and only show RSS headlines and teasers; you read them with your own login. Manage
everything under *Einstellungen → Quellen* (feed URL, `@handle`, channel link or podcast search; OPML import/export).

## Install

```bash
./scripts/install.sh        # builds a release and installs ~/Applications/SmartAF.app
```

Needs macOS 14+ and the Xcode command line tools (`xcode-select --install`). Tests: `swift test`.

## Connect Schicht Habits

In Schicht Habits: **Profil → Daten → „SmartAF verbinden“** copies a connect code. Paste it in SmartAF → Einstellungen. The code is the Firebase refresh token of your login (treat it like a password; it is kept in the macOS keychain). Firestore security rules apply exactly as in the web app.

## Data model (portable, for a later Android app)

See [docs/data-model.md](docs/data-model.md). All learning logic is in `Sources/SmartAFCore` (no UI), a 1:1 port of Schicht Habits' `static/core.js` / `static/learn.js`.
