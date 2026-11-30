import re, urllib.request, html
UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
def get(u):
    try: return urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": UA}), timeout=30).read().decode("utf-8", "replace")
    except Exception as e: return f"ERR {e}"
base = "https://ocw.mit.edu/courses/15-401-finance-theory-i-fall-2008/pages/video-lectures-and-slides/"
for s in ["present-value-relations","equities","fixed-income-securities","options","forward-and-futures-contracts","risk-and-return","portfolio-theory","efficient-markets"]:
    t = get(base + s + "/")
    res = sorted(set(re.findall(r'href="(/courses/15-401[^"]*/resources/[^"]+)"', t)))
    out = []
    for r in res:
        rt = get("https://ocw.mit.edu" + r)
        ids = sorted(set(re.findall(r'youtube(?:-nocookie)?\.com/(?:embed/|watch\?v=)([\w-]{11})', rt) + re.findall(r'data-video-id="([\w-]{11})"', rt) + re.findall(r'youtu\.be/([\w-]{11})', rt)))
        title = re.search(r"<title>(.*?)</title>", rt, re.S)
        out.append(f"{r.split('/resources/')[1]}={','.join(ids)} [{html.unescape(title.group(1).strip())[:50] if title else ''}]")
    print("OCW", s, " ; ".join(out))
t = get("https://www.bundesbank.de/de/service/schule-und-bildung/unterrichtsmaterialien/sekundarstufe-ii/geld-und-geldpolitik-online-901282")
print("BBK", sorted(set(re.findall(r'href="([^"]*(?:geld|kapitel|pdf)[^"]*)"', t, re.I)))[:40])
t = get("https://www.federalreserve.gov/aboutthefed/the-fed-explained.htm")
print("FED", sorted(set(re.findall(r'href="([^"]*(?:\.pdf|fed-explained)[^"]*)"', t, re.I)))[:20])
t = get("https://www.berkshirehathaway.com/letters/letters.html")
print("BRK", re.findall(r'href="([^"]*20\d\d[^"]*)"', t)[-6:])
