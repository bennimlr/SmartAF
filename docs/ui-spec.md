# SmartAF UI redesign – spec

Source: Benni's concept (27 Nov 2026) and the approved static mockup "SmartAF Redesign" (claude.ai artifact). This file has everything needed to build it.

## Style: editorial minimalism (Readwise Reader / Arc / Linear)
- Lots of white space, 1px hairline borders instead of heavy shadows, subtle micro-animations (checking off, switching cards).
- Monochrome base plus ONE accent for active elements, and amber ONLY for highlights and the contrast mode.
- Body/reading text: serif (Source Serif 4 / New York – use `.serif` design or bundle Source Serif 4, OFL). UI: system sans (SF / Inter). Mono for timestamps and shortcuts (SF Mono).
- Reading column max 65ch, 17px, line-height 1.62.

| Token | Light | Dark |
|---|---|---|
| bg (reading area) | #FAF9F6 | #121212 |
| side (left nav, title bar) | #F3F1EC | #171717 |
| line (hairlines) | #E4E1DA | #262626 |
| fg | #1D1C1A | #E8E5DF |
| mute | #76716A | #8D8981 |
| faint | #B3AEA5 | #55524D |
| accent | #2E56C9 (soft: 9 % alpha) | #7E9CFF (soft: 12 %) |
| amber | #C98A0E (highlight bg rgba(232,170,40,.28)) | #F0B43C (rgba(240,180,60,.26)) |
| good | #2D8A57 (soft 10 %) | #5CC08A (soft 12 %) |
| raise (cards) | #FFFFFF | #1B1B1B |

## Layout: 3-column workspace
- Left nav ~220px (collapse with `[`), centre ~65 % (focus area), right "Co-Pilot" inspector ~320px (collapse with `]`). When collapsed, show faint hints "[ Navigation" / "Co-Pilot ]" at the top corners.
- Left nav top to bottom: brand "SmartAF" + ⌘K chip; search field "Suchen oder URL einfügen ⌘K"; dark full-width button "◷ Ich habe 10 Minuten"; group "Smart-Views": Inbox (count), News (amber badge "2 laufen ab" for expiring news), Audio-Briefing (minutes), Wissens-Graph, Glossar (count); then the existing topic pages, Meine Liste, Highlights and Karten; group "Filter": pills `< 5 Min`, `Deep Dive`, `★ 4+` (high signal); mini player docked at the bottom (play button, title, "3 Highlights · 2:41 / 7:05", progress bar).
- Centre (queue): serif title (26px) + subtitle "5 von 12 passen zum Filter · zusammen 38 Min", right "Sortiert nach Signal". Rows: 30px source chip (YT / W / BBC …), title 14.5px semibold, one-sentence serif teaser (original teaser text, never AI-written), right column: signal score "★ 4,8" (amber star), "Quelle · 7 Min", format tag (Video/Artikel) or amber "läuft in 2 Tagen ab". Selected row = raised card with hairline.
- Right inspector (context of the selected/open item): "Aus deinem Archiv" (linked saved items/highlights: "Vor 3 Wochen gespeichert", title, serif quote), "Begriffe aus deinem Glossar" (term chips, "neu" marker), "Deine Highlights hier", "Kontrast-Modus" (amber dashed box "Gegenthese anzeigen – Quellen, die das anders sehen", ⌘⇧K).

## Screens
A. Hybrid reader
- Article: editorial reader (colours above), crumb "Wikipedia · 4 Min · noch 1 Min", serif headings, highlights as amber marks.
- Video: player pinned at the top (or PiP when scrolling), chapters listed in the left nav, title row, transcript search field (accent border, "4 Treffer · ↑↓") – lines without hits get dimmed to 30 %, hits underlined in accent; chips "▶ 90-Sek-Clip 1:52–3:22" jump to clips around the hits. Current line = accent-soft background. Amber tick marks on the scrub bar for highlights.
- Floating selection bar over selected text (article or transcript): dark pill with `● Highlight` (amber) | `Notiz` | `Begriff ins Wiki` | `Gegenargument prüfen`.

B. Feynman gatekeeper (end of every article/video, replaces "Gelernt")
- "Kernaussage in höchstens 3 Sätzen, ohne Fachbegriffe" text field with "x / 3 Sätze" counter; ⌘↵ checks.
- Compact diff: green ✓ rows for key points covered, amber ! rows "Ausgelassen: …" with where it is in the source. Key points are taken from the SOURCE itself (lead/first paragraphs sentences, Benni's own highlights, chapter titles), never generated text; matching on-device (NaturalLanguage embeddings / Apple FM only for matching).
- 1–5 stars "Wie viel hat dir die Quelle gebracht?" + "Quelle · bisher Ø 4,4 aus 23 Bewertungen" → feeds the signal score per source/channel.

C. 10-minute session (all chrome hidden, `esc` ends)
- 5-segment progress bar + "Karte 2 von 5 · Recall" + countdown "noch 7:42".
- Cards 1–3: due recall cards (Space reveals, 1–4 grades with interval preview), card 4: reflection prompt on an older highlight (Benni's own highlight + note, prompt is a fixed template), card 5: curated short read (< 4 min) or a 90-second clip. Preview of the next cards below.

D. Command palette ⌘K
- Big input; sections "In deinem Archiv" (semantic search over saved texts, transcripts and highlights: on-device NLEmbedding sentence vectors; results show source chip, title + section, serif snippet with the match marked, kind e.g. "Highlight"/"Absatz 2"/timestamp) and "Befehle" (Audio-Briefing starten ⌘⇧A, Kontrast-Ansicht öffnen ⌘⇧K, URL einfügen → save in background, plus navigation commands). Footer "↵ öffnen · ↑↓ auswählen · esc schließen".

## New concepts behind the UI
- Signal score: per item = source rating average (stars) blended with the Apple-Intelligence learning value; per source shown in Settings.
- Inbox: new items not yet triaged; News items get an expiry (e.g. 3 days) and drop out afterwards.
- Glossar: terms Benni adds via "Begriff ins Wiki" (term + his own definition + source link); recognised in texts and shown in the inspector.
- Kontrast-Modus: other sources on the same subject (same duplicate group / topic, different outlet), clearly as links – no generated counter-arguments.
- Audio-Briefing: reads Benni's recent highlights and notes aloud with AVSpeechSynthesizer (human text only).
- Wissens-Graph: items, highlights and glossary terms as nodes, links from shared terms/topics.
