import sys, re, html, urllib.request, io
UA = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36"
for url in open(sys.argv[1]).read().split():
    try:
        req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept-Language": "de,en;q=0.8"})
        r = urllib.request.urlopen(req, timeout=30)
        data = r.read(); final = r.geturl(); ct = r.headers.get("content-type", "")
        if "pdf" in ct or data[:4] == b"%PDF":
            print(f"OK-PDF {len(data)//1024}KB | {url}"); continue
        t = data.decode("utf-8", "replace")
        title = re.search(r"<title[^>]*>(.*?)</title>", t, re.S | re.I)
        title = html.unescape(title.group(1).strip()) if title else ""
        h1 = re.search(r"<h1[^>]*>(.*?)</h1>", t, re.S | re.I)
        h1 = re.sub(r"<[^>]+>", "", h1.group(1)).strip() if h1 else ""
        body = re.sub(r"(?is)<(script|style|nav|header|footer|noscript|svg|form)[^>]*>.*?</\1>", " ", t)
        ps = [re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", p))).strip() for p in re.findall(r"(?is)<p[^>]*>(.*?)</p>", body)]
        ps = [p for p in ps if len(p.split()) >= 8]
        words = sum(len(p.split()) for p in ps)
        flag = "OK" if words >= 250 else "THIN"
        print(f"{flag} {words}w | {url} | final={final if final!=url else '='} | title={title[:80]} | h1={h1[:80]} | first={ps[0][:160] if ps else ''}")
    except Exception as e:
        print(f"FAIL {e} | {url}")
