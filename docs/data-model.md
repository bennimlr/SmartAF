# Data model

Everything lives in the Schicht Habits Firebase project, under `users/{uid}/`, so any client (web, Mac, Android) shares it.

| Path | Written by SmartAF | Content |
|---|---|---|
| `cards/{id}` | `review`, `due` | Flashcards. Fields: `type` (fact, article, why, sequence, cloze, image), `title`, `text`, `url`, `category` (key or `c:Name`), `created` (yyyy-MM-dd), `items`, `image` (data URL), `masks` [{x,y,w,h,label}], `fields`, `review` {interval, ease, reps, lapses, due, last, count, first} |
| `inbox/{id}` | new items | Notes that become cards in Schicht Habits: `text`, `url`, `source` (yt/other), `created`, `createdAt` (ms) |
| `tracker/knowledge` | counters | `stats.{type}.{n,full,any,n30,full30,any30}`, `stats.retention.{bucket}.{n,ok}`, `stats.retentionCat.{category}.{n,ok}` |
| `tracker/state` | counter | `logs.{day}._reviews` (XP in Schicht Habits) |
| `tracker/smartaf` | everything | `data`: JSON string of `LearnProgress` (below), `app` |

## Scheduling

Simplified SM-2, grades 0–3 (see `SRS.nextReview`):

- again: lapses+1, reps=0, interval 1, ease −0.2 (min 1.3)
- hard: interval 2 (new) or max(2, round(interval·1.2)), ease −0.15
- good: 3 → 7 → round(interval·ease), reps+1
- easy: 5 or round(max(interval,3)·ease·1.3), ease +0.15, reps+1
- interval ≤ 365, `due = today + interval`. "Today" switches at `settings.dayStart` (default 4:00).

## LearnProgress (JSON)

```json
{
  "seen": { "wiki:Treaty of Westphalia": "2026-11-27" },
  "done": { "https://www.youtube.com/watch?v=…": "2026-11-27" },
  "perDay": { "2026-11-27": 3 },
  "addedSources": { "history": [{ "kind": "podcast", "value": "https://…/feed.xml", "name": "…", "language": "de" }] },
  "hiddenSources": ["feed:https://…"],
  "enabledSources": ["feed:https://www.ft.com/world?format=rss"],
  "topicOverrides": { "feed:https://feeds.bbci.co.uk/news/business/rss.xml": "news" },
  "hiddenSelectors": { "ft.com": ["#site-navigation", "div.o-ads"] },
  "resurface": { "h:uuid": { "stage": 1, "due": "2026-12-08" }, "i:https://…": { "stage": 3, "due": "2026-11-30" } },
  "highlights": { "uuid": { "id": "uuid", "itemId": "https://…", "itemTitle": "…", "source": "BBC News", "url": "https://…",
                  "format": "article", "quote": "verbatim text", "note": "in my own words", "timestamp": null,
                  "topicId": "science", "created": "2026-11-27", "updatedAt": 1795000000000, "deleted": false } },
  "items": { "https://…": { "id": "https://…", "title": "…", "source": "BBC News", "sourceKind": "feed",
             "format": "article", "url": "https://…", "durationMinutes": 6, "topicId": "science",
             "status": "queued", "addedAt": "2026-11-27", "progress": 0.4, "paid": false, "updatedAt": 1795000000000 } },
  "updatedAt": 1795000000000
}
```

Every field is optional when reading (older copies still load; unknown enum values fall back to a default).

Merging two copies: union of `seen`/`done` (earliest day wins), max of `perDay`, sources (`addedSources`,
`hiddenSources`, `enabledSources`, `topicOverrides`) and `hiddenSelectors` from the newer copy, `items` and `highlights` per id by the newer `updatedAt` (deleted highlights are tombstones),
`resurface` per key by the further stage (0–2 waiting for the 3/10/30-day return, 3 = finished).
`items` keeps at most 1500 entries; open ones (queued / inProgress) are never dropped, the oldest finished go first.

### ContentSource

`kind` youtube / feed / podcast (unknown → feed), `value` (handle or URL), `name`, `language`,
`paid` (subscription, only RSS headlines and teasers are shown), `optional` (built-in source that is off until
switched on). `paid` / `optional` are only written when true.

### LearnItem

One shape for everything you can learn from (`Sources/SmartAFCore/LearnItem.swift`):

| Field | Meaning |
|---|---|
| `id` | feed / video / episode link, or `wiki:<English title>` |
| `format` | article, video, podcast, wiki, pdf |
| `sourceKind` | youtube, feed, podcast, wikipedia |
| `durationMinutes` | video / podcast length, or reading time ≈ words / 200 (at least 1) |
| `status` | new → queued ("Später") → inProgress (opened) → done; or archived / dropped (hidden from lists) |
| `progress` | 0…1 scroll position for text, seconds for video / podcast |

Full text and transcripts are only cached locally, never synced.

## Local cache (`~/Library/Application Support/SmartAF`)

`cards.json`, `progress.json`, `pending.json` (grades waiting for Firestore), `settings.json`, `feeds.json`
(items per source id), `channels.json` (YouTube handle → channel id), `vital.json` (Wikipedia lists, never empty),
`fetchstatus.json` (last fetch per source: time, count, error), `durations.json` (YouTube lengths), `texts/`
(reader texts and transcripts), `curation.json` (on-device labels per item id: topic, value 0–3, offLevel, subject – used only for sorting).
