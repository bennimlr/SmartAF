#!/usr/bin/env python3
"""Exports the built-in topics and sources from Sources/SmartAFCore/Topics.swift to the Android app's assets,
so both apps use the same list (run after changing Topics.swift)."""
import json, re, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
src = (root / "Sources/SmartAFCore/Topics.swift").read_text()
topics = []
for m in re.finditer(r'Topic\(id: "([^"]+)", emoji: "([^"]+)", name: "([^"]+)", blurb: "([^"]+)",.*?sources: \[(.*?)\]\)', src, re.S):
    tid, emoji, name, blurb, body = m.groups()
    sources = []
    for s in re.finditer(r'\.(yt|feed|pod|paid)\("([^"]+)", "([^"]+)"(?:, "([a-z]+)")?\)', body):
        kind, value, sname, lang = s.groups()
        e = {"kind": {"yt": "youtube", "feed": "feed", "pod": "podcast", "paid": "feed"}[kind], "value": value, "name": sname, "language": lang or "en"}
        if kind == "paid": e["paid"] = True; e["optional"] = True
        sources.append(e)
    topics.append({"id": tid, "emoji": emoji, "name": name, "blurb": blurb, "sources": sources})
ids = dict(re.findall(r'"([A-Za-z0-9_]+)": "(UC[0-9A-Za-z_-]{22})"', src))
out = root / "android/app/src/main/assets/topics.json"
out.write_text(json.dumps({"topics": topics, "channelIDs": ids}, ensure_ascii=False, indent=1))
print(len(topics), "topics,", sum(len(t["sources"]) for t in topics), "sources,", len(ids), "channel ids")
