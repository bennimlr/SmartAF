# Roadmap

Ground rules for every phase:

- Displayed knowledge stays human-made. An LLM step only uses Apple's on-device Foundation Models, is optional
  (setting) and the app works without it.
- Anything extracted is a **verbatim quote** that the app checks against the source text, with a link to the
  passage (`#:~:text=`) or the timestamp (`&t=123s`).
- Reader mode only cleans up pages that are already open in the in-app browser with your own login. No paywall is
  bypassed and no paywalled text is fetched any other way.
- Offline first: everything is cached in `~/Library/Application Support/SmartAF`, writes wait while offline.

## Done before the roadmap

- [x] More free sources, news page, subscriptions (FT, Economist, NYT …) with "Abo" badge and filter
- [x] In-app browser with persistent logins, "In Safari öffnen", "Gelernt ✓"
- [x] Podcasts: tab, player, iTunes search, "Auf Spotify öffnen"
- [x] Apple Intelligence curator: topic, learning value, duplicates, "Dein Tag"
- [x] Clean YouTube previews (no sponsor reads)

## Phase A – one item model and states

- [x] `LearnItem` in Core: id, title, source, sourceKind, format (article/video/podcast/wiki/pdf), url,
      durationMinutes (video/podcast length; reading time ≈ words / 200), topicId, status
      (new/queued/inProgress/done/archived/dropped), addedAt, progress; rawText/transcript only in the local cache
- [x] Mapping from Wikipedia, RSS, YouTube and podcasts
- [x] Synced via `tracker/smartaf`: `LearnProgress.items[id] = {status, progress, updatedAt, …}`, newest wins
- [x] "Meine Liste" page: Queue / In Arbeit / Erledigt / Archiv
- [x] Done / Archive / Drop (and "Später") buttons everywhere
- [x] Daily cap (default 5 new things a day) with a "Heute reicht's" state on Heute
- [x] Tests: mapping, merge, reading time, cap

## Phase B – time budget and topic filter

- [x] "Ich habe … Zeit" (5 / 15 / 30 / 60+ min) on Heute and in lists, filters by durationMinutes
- [x] Combined with a topic filter in "Meine Liste"
- [x] Lengths: podcast duration, YouTube length (lazily from the watch page, cached), reading time from full text
      in the feed, otherwise ≈ 5 min (≈ 15 min for long-read sources), shown as "≈"

## Phase C – reader mode, transcripts, distractions

- [x] Reader view in the in-app browser (Mozilla Readability.js bundled with its license, run on the loaded page),
      adjustable font size
- [x] YouTube: chapters from description timestamps, transcript from the public caption track if there is one,
      shown next to the youtube-nocookie embed; click a line to seek; searchable
- [x] Podcasts: chapters if the feed has them
- [x] "Ablenkungen ausblenden": pick mode (hover outline, click hides, Esc ends), stable CSS selector, saved per
      site (synced, max 100 per site), injected at document start and for SPA navigation;
      "Ausgeblendete zurückholen". Never automatic paywall / consent removal.
- Notes: the public caption URL from the watch page now returns nothing without a token from YouTube's own player, so
  the transcript is the caption file the embedded player itself downloads (read by a script in the player frame).
  Videos without captions have no transcript. `scripts/web-check.sh` checks reader, hiding, pick mode and the
  transcript in a headless WebKit.

## Source management (between C and D)

- [x] Einstellungen as tabs: Allgemein / Quellen / Abos & Logins / Schicht Habits; "Quellen verwalten" in the sidebar
- [x] One table of all sources: name, kind, topic (override, synced), free/paid, on/off with last fetch / count /
      error, language; search and filters (kind, topic, on/off, broken)
- [x] One add field (feed URL, @handle, channel URL, podcast search), remove own, switch off built-in,
      "Standard wiederherstellen", OPML import/export
- [x] Abos & Logins: per publisher one switch, "Einloggen" in the in-app browser, session check by cookie names
      only, "Abmelden" clears that site's data
- [x] Topic pages show a short list that links to the settings

## Phase D – highlights

- [x] Select text in reader / transcript → highlight with a required note "Warum relevant? / In eigenen Worten"
- [x] Video / podcast highlights keep the timestamp
- [x] Stored per item, synced (capped, size-limited); "Highlights" page with search and jump back
- Notes: quotes are checked against the cached reader text / transcript (whitespace, typographic quotes and dashes
  are not differences); podcast highlights without a transcript keep only the timestamp. Deleted highlights stay as
  small tombstones so the deletion syncs. Limits: 2000 highlights, quote 1200 / note 1500 characters.

## Phase E – into the review system

- [x] "Als Karte": creates a Schicht Habits card (`users/{uid}/cards/{id}`, type fact / cloze, own note + quote,
      source link with text fragment or timestamp, category from the topic)
- [x] Optional on-device suggestions (cloze gaps inside the verbatim quote, a question title) that must be accepted
      or edited one by one – nothing automatic
- [x] Markdown export of highlights (one .md per item, Obsidian-friendly) via save panel
- Notes: cards are written to `users/{uid}/cards/{id}` (queued in `pendingcards.json` while offline); category from
  the topic (history, geography, politics, science, health, tech, art, philosophy, everyday, else other). Suggested gap
  words are only kept if they are words of the quote; nothing is saved without "Karte anlegen".

## Phase F – resurfacing

- [x] Highlights and unfinished items come back on Heute after 3, 10 and 30 days as "Wiederentdecken",
      with Behalten / Archivieren
- Notes: state in `LearnProgress.resurface` ("h:<id>" / "i:<id>" → stage, due; merged by the further stage);
  at most 3 a day on Heute, shown even after "Heute reicht's".
