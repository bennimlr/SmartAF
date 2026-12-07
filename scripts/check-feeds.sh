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
echo
echo "Lernquellen:"
python3 - <<'PY'
import json, urllib.request, re, concurrent.futures as cf
d = json.load(open('data/learning.json'))
urls = [(r['id'], r['url']) for c in d['categories'] for r in c['resources']]
urls += [(r['id'] + '#feed', r['feed']) for c in d['categories'] for r in c['resources'] if r.get('feed')]
urls += [(o['id'], o['feed']) for o in d['onThisDay']]
feed_ids = {o['id'] for o in d['onThisDay']}
import glob
for f in glob.glob('data/pakete/*.json'):
    p = json.load(open(f))
    for i, r in enumerate([r for s in p['steps'] for r in s['resources']] + p.get('more', [])):
        urls.append((p['id'] + '-' + str(i), r['url']))
        if r.get('feed'): urls.append((p['id'] + '-' + str(i) + '#feed', r['feed']))
def check(x):
    i, u = x
    try:
        req = urllib.request.Request(u, headers={'User-Agent': 'Mozilla/5.0 (Macintosh) SmartAF/1.0'})
        with urllib.request.urlopen(req, timeout=12) as r:
            body = r.read(400000).decode('utf-8', 'ignore')
            items = len(re.findall(r'<(item|entry)[\s>]', body)) if i.endswith('#feed') or i in feed_ids else -1
            return i, r.status, items
    except Exception as e:
        return i, str(e)[:70], 0
with cf.ThreadPoolExecutor(16) as ex:
    res = list(ex.map(check, urls))
# 403 = Seite sperrt Skripte (z. B. Britannica), im App-Browser geht sie
for r in sorted(res): print('OK  ' if r[1] == 200 and r[2] != 0 else ('BOT ' if '403' in str(r[1]) else 'FAIL'), *r)
PY
echo
echo "Börsenkurse (Yahoo Finance):"
python3 - <<'PY'
import json, urllib.request, urllib.parse
d = json.load(open('data/markets.json'))
for it in d['items']:
    u = 'https://query1.finance.yahoo.com/v8/finance/chart/' + urllib.parse.quote(it['symbol'], safe='-.') + '?range=5d&interval=1h'
    try:
        req = urllib.request.Request(u, headers={'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) SmartAF/1.0'})
        with urllib.request.urlopen(req, timeout=12) as r:
            j = json.load(r)['chart']['result'][0]
            closes = [c for c in j['indicators']['quote'][0]['close'] if c is not None]
            print('OK  ', it['name'], j['meta'].get('regularMarketPrice'), len(closes), 'Punkte')
    except Exception as e:
        print('FAIL', it['name'], str(e)[:80])
PY
echo
echo "Persönlichkeiten (Wikidata):"
python3 - <<'PY'
import json, re, urllib.request, urllib.parse
src = open('SmartAF/People/People.swift').read()
leaders_q = re.search(r'static let leadersQuery = """\n(.*?)"""', src, re.S).group(1)
hist_tpl = re.search(r'static func historyQuery.*?return """\n(.*?)"""', src, re.S).group(1)
names = [n for g in json.load(open('data/persoenlichkeiten.json'))['groups'] for n in g['names']]
def lit(n): return '"' + n.replace('"', '\\"') + '"@en'
entries = [(n.split('|')[0].strip(), n.split('|')[1].strip() if '|' in n else None) for n in names]
by_label = ' '.join(lit(n) for n, q in entries if not q)
by_id = ' '.join('(' + lit(n) + ' wd:' + q + ')' for n, q in entries if q)
hist_q = hist_tpl.replace('\\(byLabel)', by_label).replace('\\(byID)', by_id)
names = [n for n, q in entries]
fixed = {n: q for n, q in entries if q}
def run(q):
    u = 'https://query.wikidata.org/sparql?' + urllib.parse.urlencode({'query': q, 'format': 'json'})
    req = urllib.request.Request(u, headers={'User-Agent': 'SmartAF/1.0 (private Lern-App fuer macOS)', 'Accept': 'application/sparql-results+json'})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)['results']['bindings']
try:
    rows = run(leaders_q)
    isos = {r['iso']['value'] for r in rows}
    print('OK   Amtsträger:', len(rows), 'Zeilen,', len(isos), 'Länder; AT:', sorted({r.get('label', r.get('labelEn', {})).get('value', '?') for r in rows if r['iso']['value'] == 'AT'}),
          'DE:', sorted({r.get('label', {}).get('value', '?') for r in rows if r['iso']['value'] == 'DE'}))
except Exception as e:
    print('FAIL Amtsträger', str(e)[:120])
import time; time.sleep(65)   # Wikidata drosselt zeitweise auf 1 Abfrage pro Minute
try:
    rows = run(hist_q)
    found = {r['name']['value'] for r in rows}
    print('OK   Geschichte:', len(found), 'von', len(names), 'gefunden; fehlt:', [n for n in names if n not in found])
    print('     per Q-Nummer:', sorted({(r['name']['value'], r.get('label', {}).get('value', '?'), r['sl']['value']) for r in rows if r['name']['value'] in fixed}))
except Exception as e:
    print('FAIL Geschichte', str(e)[:120])
PY
echo
echo "Kennzahlen (Weltbank, IWF):"
python3 - <<'PY'
import json, re, urllib.request
src = open('SmartAF/Views/CountryFacts.swift').read()
def get(u):
    req = urllib.request.Request(u, headers={'User-Agent': 'SmartAF/1.0 (private Lern-App fuer macOS)', 'Accept': 'application/json'})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)
for ind in re.findall(r'\.init\(id: "([A-Z.]+\.[A-Z0-9.]+)"', src):
    try:
        rows = get(f'https://api.worldbank.org/v2/country/all/indicator/{ind}?format=json&mrnev=1&per_page=500')[1]
        at = [r for r in rows if r['country']['id'] == 'AT']
        print('OK  ', ind, len(rows), 'Zeilen; AT:', at[0]['value'] if at else None, at[0]['date'] if at else None)
    except Exception as e:
        print('FAIL', ind, str(e)[:100])
for ind in re.findall(r'\.init\(id: "([A-Z_]+)"', src):
    try:
        v = get(f'https://www.imf.org/external/datamapper/api/v1/{ind}')['values'][ind]
        print('OK  ', ind, len(v), 'Länder; AUT:', {k: v['AUT'][k] for k in sorted(v.get('AUT', {}))[-3:]} if 'AUT' in v else None)
    except Exception as e:
        # Der IWF lehnt Abfragen aus dem CI-Skript ab (403); ob die App die Werte bekommt, zeigt der Screenshot monitor-land
        print('INFO', ind, str(e)[:100])
PY
echo
echo "Begriff des Tages (bpb, Bundesbank):"
python3 - <<'PY'
import json, re, html, unicodedata, urllib.request
d = json.load(open('data/begriffe.json'))
def get(u):
    req = urllib.request.Request(u, headers={'User-Agent': 'SmartAF/1.0 (private Lern-App fuer macOS)', 'Accept': 'text/html'})
    with urllib.request.urlopen(req, timeout=40) as r:
        return r.read().decode('utf-8', 'replace')
def norm(t):
    t = unicodedata.normalize('NFD', html.unescape(t)).encode('ascii', 'ignore').decode().lower().replace('-', ' ')
    return re.sub(r'\s+', ' ', t).strip()
def desc(page):
    m = re.search(r'<meta[^>]+(?:name|property)=["\'](?:og:)?description["\'][^>]*content=["\']([^"\']{40,})', page, re.I) or \
        re.search(r'<meta[^>]+content=["\']([^"\']{40,})["\'][^>]*(?:name|property)=["\'](?:og:)?description', page, re.I)
    return html.unescape(m.group(1))[:140] if m else None
src = {x['id']: x for x in d['sources']}
try:
    s = src['bpb']; page = get(s['index'])
    links = re.findall(r'<a[^>]+href="([^"]*' + re.escape(s['linkPrefix']) + r'\d+/[^"]+)"[^>]*>(.*?)</a>', page, re.S | re.I)
    index = {}
    for h, t in links:
        index.setdefault(norm(re.sub(r'<[^>]+>', ' ', t)), h)
    names = [e['term'] for e in d['terms'] if e['source'] == 'bpb']
    def res(n):
        n = norm(n)
        return index.get(n) or next((v for k, v in index.items() if k.startswith(n + ' (') or k.startswith(n + ',')), None)
    found = {n: res(n) for n in names}
    print('OK   bpb-Verzeichnis:', len(index), 'Einträge;', sum(1 for v in found.values() if v), 'von', len(names), 'Begriffen gefunden; fehlt:', [n for n, v in found.items() if not v])
    first = next(v for v in found.values() if v)
    print('     Einleitung bpb:', desc(get(first if first.startswith('http') else 'https://www.bpb.de' + first)))
except Exception as e:
    print('FAIL bpb', str(e)[:120])
try:
    bb = [e for e in d['terms'] if e['source'] == 'bundesbank']
    ok = 0
    for e in bb:
        try:
            get(e['url']); ok += 1
        except Exception as ex:
            print('FAIL', e['term'], str(ex)[:80])
    print('OK   Bundesbank:', ok, 'von', len(bb), 'erreichbar; Einleitung:', desc(get(bb[0]['url'])))
except Exception as e:
    print('FAIL Bundesbank', str(e)[:120])
PY
echo
echo "Zum Anhören (Sendungen und Vorträge):"
python3 - <<'PY'
import json, re, urllib.request, concurrent.futures as cf
shows = json.load(open('data/hoeren.json'))['shows']
def check(s):
    try:
        req = urllib.request.Request(s['feed'], headers={'User-Agent': 'Mozilla/5.0 (Macintosh) SmartAF/1.0'})
        with urllib.request.urlopen(req, timeout=15) as r:
            body = r.read().decode('utf-8', 'ignore')
            return s['id'], r.status, len(re.findall(r'<item[\s>]', body)), len(re.findall(r'<enclosure', body))
    except Exception as e:
        return s['id'], str(e)[:70], 0, 0
with cf.ThreadPoolExecutor(12) as ex:
    res = list(ex.map(check, shows))
for r in res: print('OK  ' if r[2] and r[3] else 'FAIL', *r)
PY
echo
echo "Österreich-Fokus (Parlament Open Data):"
python3 - <<'PY'
import json, urllib.request, datetime
def post(ds, body):
    req = urllib.request.Request('https://www.parlament.gv.at/Filter/api/filter/data/%d?js=eval&showAll=true' % ds, data=json.dumps(body).encode(), headers={'Content-Type': 'application/json', 'User-Agent': 'SmartAF/1.0'})
    with urllib.request.urlopen(req, timeout=25) as r:
        return json.load(r)
for name, ds, body, cols in [('Parlamentskorrespondenz', 110, {'JAHR': [str(datetime.date.today().year)]}, (0, 3, 6)), ('Beschluesse NR', 101, {'NRBR': ['NR'], 'GP_CODE': ['XXVIII'], 'VHG': ['BNR']}, (4, 14, 6))]:
    try:
        rows = post(ds, body).get('rows', [])
        print('OK  ' if rows else 'FAIL', name, len(rows), 'Zeilen')
        for r in rows[:3]: print('     ', [r[i] if i < len(r) else None for i in cols])
    except Exception as e:
        print('FAIL', name, str(e)[:120])
PY
echo
echo "Dokus (MediathekViewWeb):"
python3 - <<'PY'
import re, urllib.request, urllib.parse
q = ' '.join('!' + c for c in ['ard', 'zdf', 'orf', 'arte.de', '3sat', 'phoenix']) + ' Klimawandel >25'
u = 'https://mediathekviewweb.de/feed?' + urllib.parse.urlencode({'query': q})
try:
    req = urllib.request.Request(u, headers={'User-Agent': 'SmartAF/1.0 (private Lern-App fuer macOS)'})
    with urllib.request.urlopen(req, timeout=30) as r:
        body = r.read().decode('utf-8', 'ignore')
    items = re.findall(r'<item>.*?</item>', body, re.S)
    chans = sorted({m for i in items for m in re.findall(r'<dc:creator><!\[CDATA\[(.*?)\]\]>', i)})
    print('OK  ' if items else 'FAIL', len(items), 'Treffer; Sender:', chans, '; websiteUrl:', sum('<websiteUrl>' in i for i in items))
except Exception as e:
    print('FAIL', str(e)[:100])
PY
echo
echo "Faktenchecks:"
python3 - <<'PY'
import json, re, urllib.request, concurrent.futures as cf
feeds = json.load(open('data/faktenchecks.json'))['feeds']
def check(f):
    try:
        req = urllib.request.Request(f['url'], headers={'User-Agent': 'Mozilla/5.0 (Macintosh) SmartAF/1.0'})
        with urllib.request.urlopen(req, timeout=20) as r:
            body = r.read().decode('utf-8', 'ignore')
            return f['id'], r.status, len(re.findall(r'<(item|entry)[\s>]', body))
    except Exception as e:
        return f['id'], str(e)[:70], 0
with cf.ThreadPoolExecutor(8) as ex:
    for r in ex.map(check, feeds): print('OK  ' if r[2] else 'FAIL', *r)
PY
echo
echo "Archivfund (NYT, ZEIT, ANNO):"
python3 - <<'PY'
import urllib.request, datetime
d = datetime.date.today()
def back(y): 
    try: return d.replace(year=d.year - y)
    except ValueError: return d.replace(year=d.year - y, day=28)
d25, d50, d100 = back(25), back(50), back(100)
w = d50.isocalendar()
urls = [d25.strftime('https://www.nytimes.com/sitemap/%Y/%m/%d/'), d50.strftime('https://www.nytimes.com/sitemap/%Y/%m/%d/'),
        'https://www.zeit.de/%d/%02d/index' % (w[0], w[1]), d100.strftime('https://anno.onb.ac.at/cgi-content/anno?aid=nfp&datum=%Y%m%d')]
for u in urls:
    try:
        req = urllib.request.Request(u, headers={'User-Agent': 'Mozilla/5.0 (Macintosh) SmartAF/1.0'})
        with urllib.request.urlopen(req, timeout=20) as r:
            b = r.read().decode('utf-8', 'ignore')
            print('OK  ', r.status, len(b), u)
    except Exception as e:
        print('INFO' if '403' in str(e) else 'FAIL', str(e)[:60], u)
PY
echo
echo "Erklär-Grafiken (Our World in Data):"
python3 - <<'PY'
import json, urllib.request, concurrent.futures as cf
charts = json.load(open('data/grafiken.json'))['charts']
def check(c):
    u = 'https://ourworldindata.org/grapher/' + c['slug'] + '.png?imPreset=og' + ('' if c['world'] else '&country=Austria~Germany~World')
    try:
        req = urllib.request.Request(u, headers={'User-Agent': 'SmartAF/1.0 (private Lern-App fuer macOS)'})
        with urllib.request.urlopen(req, timeout=60) as r:
            b = r.read()
            return c['slug'], r.status, len(b), b[:4] == b'\x89PNG'
    except Exception as e:
        return c['slug'], str(e)[:60], 0, False
with cf.ThreadPoolExecutor(6) as ex:
    for r in ex.map(check, {c['slug']: c for c in charts}.values()): print('OK  ' if r[3] else 'FAIL', *r[:3])
PY
echo
echo "Primärquellen (Auszug steht wörtlich auf der Originalseite?):"
python3 - <<'PY'
import json, re, html, unicodedata, urllib.request, concurrent.futures as cf
src = json.load(open('data/primaerquellen.json'))['sources']
def norm(t):
    t = unicodedata.normalize('NFKC', html.unescape(t)).lower()
    return re.sub(r'[^0-9a-zäöüßàâçéèêëîïôûùüÿñæœ]+', '', t)
def check(s):
    try:
        req = urllib.request.Request(s['url'], headers={'User-Agent': 'Mozilla/5.0 (Macintosh) SmartAF/1.0', 'Accept': 'text/html'})
        with urllib.request.urlopen(req, timeout=25) as r:
            page = r.read().decode('utf-8', 'ignore')
        text = re.sub(r'<(script|style)[^>]*>.*?</\1>', ' ', page, flags=re.S | re.I)
        text = re.sub(r'<[^>]+>', ' ', text)
        return s['id'], 'OK  ' if norm(s['excerpt']) in norm(text) else 'FAIL Auszug nicht gefunden'
    except Exception as e:
        return s['id'], 'INFO nicht erreichbar (Netz/Bot-Sperre im CI): ' + str(e)[:60]
with cf.ThreadPoolExecutor(8) as ex:
    for i, r in ex.map(check, src): print(r[:4], i, r[4:])
PY
exit 0
