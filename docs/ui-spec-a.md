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

## News (calm newspaper, column up to 980 px)

- Header: date (uppercase, mute) + serif „News“ left; right „Stand 10:30 · etwa 5 Min“ and a small tab pair
  **Das Wichtigste | Alle Meldungen** (active = accent-soft + accent text, radius 7).
- **Filter bar** of calm pills (hairline capsule; active = accent-soft, accent text): **Region** (Österreich,
  Deutschland, Europa, USA, Welt), **Land** (outlet countries), **Thema** (Politik, Wirtschaft, Wissenschaft,
  Gesundheit, Kultur, Sport) + „zurücksetzen“. Region/Land from the outlet catalog and the feed section, Thema from the
  section and the on-device labels. Remembered.
- **Das Wichtigste**: lead story with a big photo (16:9, radius 8, max 420 px high), source line, serif headline 27,
  original teaser (serif 15.5 mute); below a 2-column grid with the other (max 2) top stories as cards; then
  **Hintergrund** as 2 cards with a square thumbnail (84 px) left. End line „✓ Du bist auf dem Stand …“.
- **Alle Meldungen**: the same story cards in an adaptive grid (min 250 px), grouped by section (Welt, Europa, Österreich
  & Deutschland, Wirtschaft, Wissenschaft & Tech, Gesundheit, Kultur) with count, newest 6 + „alle n anzeigen“.
- **Story card**: photo on top (feed image → article og:image, fetched lazily and cached → else a calm source-coloured
  placeholder with the outlet name, never a broken box), source line, serif headline, 2-line original teaser; actions
  on hover / context menu.
- **Source line** (always visible): outlet · time · „n Quellen“ · **trust dots (1–5)** · **leaning marker + label**
  („Mitte-links“) · „Meinung“ for opinion pieces · Abo · „aktuell bis …“ (amber). Clicking the dots opens the
  explanation (where the score comes from). Same badge in the reader crumb.
- News expire, then drop out quietly. Kontrast opens inside the article (button / ⌘⇧K).

## Meine Liste

Column 640 px: serif „Meine Liste“, calm tab pills Queue · In Arbeit · Erledigt · Archiv (with counts) and a Thema
pill; hairline rows with serif title (16 semibold) and a meta line (source · format · length · topic · „Gelesen am …“);
actions on hover (Öffnen, Gelesen/Gelernt, Archivieren, Wieder auf die Liste) and in the context menu.
**Wording**: news items are „Gelesen“, learning content (Wikipedia, videos, podcasts, long reads) „Gelernt“.

## Bibliothek (single column 600 px)

Calm sections with hairline rows (title left, count/meta right): **Lernen** (Wiederholen, Karten, Meine Liste,
Highlights, Glossar, Rückblick) · **Entdecken** (Inbox, Alle Meldungen, Audio-Briefing, Wissens-Graph) · **Themen**
(the 12 topic pages) · **Einstellungen** (Quellen, Abos & Logins, Einstellungen). Every page opened from here has a
„← Bibliothek“ back link.

## Phone mapping

Top segmented nav → bottom tabs Heute · News · Bibliothek (amber dot on News). Same columns full-width with 20 dp
padding; reader Co-Pilot → bottom sheet; „⌘K Suchen“ → search icon. Same tokens, type, labels and end lines.
