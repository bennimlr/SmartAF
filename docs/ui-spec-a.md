# SmartAF – Richtung A „Nur Heute“ (approved 29 Nov 2026)

Shared reference for the Mac app and the Schicht Habits Android redesign. Calm first: three destinations, few items,
a clear end. Knowledge shown is always human-made (original teasers/extracts); AI only sorts on the device.

## Tokens

| Token | Light | Dark |
|---|---|---|
| paper (background) | #FAF9F6 | #131312 |
| ink (text) | #1D1C1A | #E8E5DF |
| mute | #77726A | #8F8A82 |
| line (hairlines) | #E6E2DA | #2A2927 |
| accent | #2E56C9 (soft 8 %) | #86A2FF (soft 12 %) |
| amber (highlights, expiry, star) | #C98A0E | #EBB24A |

Serif: Source Serif 4 (Mac: New York as system serif). UI: Inter / SF. 1 px hairlines, no shadows, no filled buttons
except one dark „Starten“ (ink background, paper text, radius 7).
Darstellung: System · Hell · Dunkel (Einstellungen and View menu, ⌘⇧L cycles).

## Navigation

- Top bar, 3-part grid: left „SmartAF“ (serif 16 semibold) · centre segmented nav **Heute · News · Bibliothek**
  (active = accent-soft background + accent text, radius 7; News shows a small amber dot – no number – when unread
  news exist) · right chip „⌘K Suchen“.
- Shortcuts ⌘1 Heute, ⌘2 News, ⌘3 Bibliothek, ⌘K search/commands.
- No left sidebar, no Co-Pilot on Heute/News. The Co-Pilot inspector exists only inside the reader (toggle `]`).
- Everything else lives in **Bibliothek** and ⌘K: Themen, Meine Liste, Highlights, Karten/Wiederholen, Glossar,
  Rückblick, Audio-Briefing, Wissens-Graph, Alle Meldungen, Inbox, Quellen, Einstellungen.

## Heute (single column 560 px, top padding 18)

1. Date, uppercase German („SONNTAG, 29. NOVEMBER“), 12 px, letter-spacing .06em, mute.
2. Title „Heute“, serif 32 semibold.
3. Label **ZUERST** (11 px uppercase, .08em, mute) → hairline box (radius 10, padding 14/16):
   „12 Karten wiederholen“ (14 semibold) + „etwa 6 Minuten · aus Schicht Habits“ (12 mute), right the dark „Starten“.
   None due → calm line „Keine Karten fällig – gut gemacht.“
4. Label **HEUTE LESEN** → ONE article (Wikipedia discovery or a curated item): serif title 24 semibold, serif original
   extract 16 px / 1.55 mute, meta „Wikipedia · 12 Min · ★ 4,6“ (star amber).
5. Label **FALLS NOCH ZEIT IST** → exactly two rows with hairlines: title left 14 px, right mute 12 px
   „Kurzgesagt · Video · 9 Min“.
6. End line serif italic mute: „Nach diesen drei Dingen ist für heute Schluss.“

No button rows. Actions (Später, Gelernt, Ausblenden) via hover, context menu or shortcuts. Click opens the reader.

## News (single column 600 px)

- Header: date (uppercase, mute) + serif „News“ left; right „Stand 10:30 · etwa 5 Min“.
- Label **DAS WICHTIGSTE HEUTE** → at most 3 stories ranked by importance across your sources (outlets covering it,
  learning value, freshness), duplicates merged: source line 11.5 px mute „tagesschau · 08:12 · aktuell bis Dienstag“
  (expiry in amber), serif headline 19 px (lead story 24 px); the lead story also shows its original teaser (serif 15
  mute). Hairlines between stories.
- Label **HINTERGRUND** → 2 explanatory pieces on the same topics (podcast / explainer / long read, e.g.
  Deutschlandfunk, Our World in Data) as hairline rows.
- End line with accent ✓, serif italic: „Du bist auf dem Stand. Neue Meldungen kommen morgen früh.“
- News expire („aktuell bis …“), then drop out quietly. Kontrast opens inside the article (button / ⌘⇧K).
- The full queue (Top-Themen, Ressorts, time view) stays in Bibliothek as „Alle Meldungen“.

## Bibliothek (single column 600 px)

Calm sections with hairline rows (title left, count/meta right): **Lernen** (Wiederholen, Karten, Meine Liste,
Highlights, Glossar, Rückblick) · **Entdecken** (Inbox, Alle Meldungen, Audio-Briefing, Wissens-Graph) · **Themen**
(the 12 topic pages) · **Einstellungen** (Quellen, Abos & Logins, Einstellungen). Every page opened from here has a
„← Bibliothek“ back link.

## Phone mapping

Top segmented nav → bottom tabs Heute · News · Bibliothek (amber dot on News). Same columns full-width with 20 dp
padding; reader Co-Pilot → bottom sheet; „⌘K Suchen“ → search icon. Same tokens, type, labels and end lines.
