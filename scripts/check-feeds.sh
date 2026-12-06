#!/bin/bash
# Prüft jeden Feed aus data/feeds.json: HTTP-Status und Anzahl Einträge. Bricht nie ab.
python3 - <<'PY'
import json, urllib.request, re, concurrent.futures as cf
feeds = json.load(open('data/feeds.json'))['feeds']
def check(f):
    try:
        req = urllib.request.Request(f['url'], headers={'User-Agent': 'Mozilla/5.0 (Macintosh) SmartAF/1.0'})
        with urllib.request.urlopen(req, timeout=10) as r:
            body = r.read().decode('utf-8', 'ignore')
            return f['id'], r.status, len(re.findall(r'<(item|entry)[\s>]', body))
    except Exception as e:
        return f['id'], str(e)[:60], 0
with cf.ThreadPoolExecutor(24) as ex:
    res = list(ex.map(check, feeds))
bad = [r for r in res if r[2] == 0]
for r in sorted(res): print(('OK  ' if r[2] else 'FAIL'), *r)
print(f"\n{len(res)-len(bad)}/{len(res)} Feeds liefern Einträge")
PY
exit 0
