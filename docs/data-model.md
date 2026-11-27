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
  "addedSources": { "history": [{ "kind": "youtube", "value": "handle", "name": "…", "language": "en" }] },
  "hiddenSources": ["feed:https://…"],
  "updatedAt": 1795000000000
}
```

Merging two copies: union of `seen`/`done` (earliest day wins), max of `perDay`, sources from the newer copy.
