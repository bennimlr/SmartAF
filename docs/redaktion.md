# Redaktion (news in the cloud)

The phone used to load and sort every news feed itself, which was slow and crashed, and its rules drifted from the
Mac's. The Redaktion does this work once, in the cloud, with the **same SmartAFCore code the Mac uses**
(`Sources/Redaktion`, built by `.github/workflows/redaktion.yml` on GitHub's Linux runners, hourly at :07).

1. Signs in with the Schicht Habits connect code (repository secret `SMARTAF_CONNECT`) and reads
   `tracker/smartaf`, so your own news sources and switched-on subscriptions are used, exactly as on the Mac.
2. Loads every news source (`SourceCatalog.sources(for: "news", progress)`), keeps the last 48 hours, no Shorts.
3. Merges the same story from several outlets (`StoryClusters.build`, as the Mac's News page) and ranks it as the
   Mac does: outlets × 2 + 2.5 − freshness penalty (the cloud has no Apple Intelligence, so no AI signal / noise filter).
4. Region, Land and Thema with the Mac's rules (`NewsFacets` in NewsSite.swift, without on-device labels), trust (1–5)
   and leaning per outlet from `data/outlets.json`, a photo (feed image, else og:image for the first 150 stories).
5. Writes the edition to Firestore `users/{uid}/tracker/news` (field `data` = JSON, `updated`, `app`). Firestore
   allows 1 MiB per document; the least important stories are dropped if needed (a normal edition is ~250 KB).

The Mac app is not changed by this. Without the secret (and on every push) it is a dry run with the default sources:
the log lists the top stories and nothing is uploaded.

## Edition JSON

```json
{ "version": 1, "updated": "2026-11-29T22:40:00Z", "hours": 48, "sources": 10,
  "stories": [ { "id": "https://…", "title": "…", "teaser": "original teaser, ≤ 280 chars", "url": "https://…",
                 "source": "ORF News", "published": "2026-11-29T21:10:00Z", "image": "https://…",
                 "outlets": [ { "name": "ORF News", "title": "…", "url": "https://…", "country": "AT",
                                "trust": 3.9, "leaning": "Mitte", "paid": null } ],
                 "count": 3, "region": "Österreich", "country": "AT", "topic": "Politik",
                 "ressort": "Österreich & Deutschland", "relevant": true, "importance": 8.1 } ] }
```

- Stories are sorted by `importance` (most important first).
- `relevant` = shown by default: at least 2 independent outlets, or Austria (always); Sport only when filtered.
  The rest belongs under "Weitere Meldungen" – hidden nowhere.
- Regions: Österreich, Deutschland, Europa, USA, Welt. Themen: Politik, Wirtschaft, Wissenschaft, Gesundheit,
  Kultur, Panorama, Sport.

## Setup (once)

GitHub → repository → Settings → Secrets and variables → Actions → New repository secret `SMARTAF_CONNECT` with the
code from Schicht Habits (Profil → Daten → „SmartAF verbinden“). The code is a login token: keep it secret.

Cost: hourly runs of about 1–2 minutes stay inside GitHub's free minutes for private repositories.
