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

# "Börse & Wirtschaft": modules, readings, terms and lexicon from Markets.swift → assets/markets.json
ms = (root / "Sources/SmartAFCore/Markets.swift").read_text()
def readings(body):
    out = []
    for r in re.finditer(r'(wiki)\("([^"]+)", (\d+)\)|(web)\("([^"]+)", "([^"]+)", "([^"]+)", (\d+)\)', body):
        if r.group(1):
            t = r.group(2)
            out.append({"title": t, "source": "Wikipedia", "url": "https://de.wikipedia.org/wiki/" + t.replace(" ", "_"), "minutes": int(r.group(3))})
        else:
            out.append({"title": r.group(5), "source": r.group(6), "url": r.group(7), "minutes": int(r.group(8))})
    return out
modules = []
for m in re.finditer(r'Module\(id: "([^"]+)", number: (\d+), title: "([^"]+)",\s*blurb: "([^"]+)",\s*readings: \[(.*?)\]\),\n', ms, re.S):
    mid, num, title, blurb, body = m.groups()
    modules.append({"id": mid, "number": int(num), "title": title, "blurb": blurb, "readings": readings(body)})
terms = [{"name": n, "wiki": w, "module": mo, "aliases": re.findall(r'"([^"]+)"', al)}
         for n, w, mo, al in re.findall(r'Term\(name: "([^"]+)", wiki: "([^"]+)", module: "([^"]+)", aliases: \[([^\]]*)\]\)', ms)]
lex_body = ms[ms.index("public static let lexicon"):ms.index("public static let terms")]
lexicon = dict(re.findall(r'"([^"]+)": "(https://[^"]+)"', lex_body))
(root / "android/app/src/main/assets/markets.json").write_text(json.dumps({"modules": modules, "terms": terms, "lexicon": lexicon}, ensure_ascii=False, indent=1))
print(len(modules), "modules,", sum(len(m["readings"]) for m in modules), "readings,", len(terms), "terms,", len(lexicon), "lexicon entries")
