const { chromium, devices } = require('playwright');
const fs = require('fs');
(async () => {
  const urls = fs.readFileSync(process.argv[2], 'utf8').split(/\s+/).filter(Boolean);
  const b = await chromium.launch();
  const ctx = await b.newContext({ ...devices['Pixel 7'], locale: 'de-AT' });
  for (const url of urls) {
    const p = await ctx.newPage();
    try {
      const r = url.endsWith(".pdf") ? null : await p.goto(url, { waitUntil: 'domcontentloaded', timeout: 40000 });
      await p.waitForTimeout(4000);
      if (url.endsWith(".pdf")) { const q = await ctx.request.get(url); console.log(`PDF ${q.status()} ${q.headers()["content-type"]} ${(await q.body()).length} | ${url}`); await p.close(); continue; }
      const ct = r ? (r.headers()['content-type'] || '') : '';
      if (ct.includes('pdf')) { console.log(`PDF ${r.status()} | ${url}`); await p.close(); continue; }
      const info = await p.evaluate(() => {
        const root = document.body;
        const c = root.cloneNode(true);
        c.querySelectorAll('nav,header,footer,script,style,form,aside').forEach(e => e.remove());
        const text = (c.innerText || c.textContent || '').replace(/\s+/g, ' ').trim();
        const yt = [...document.querySelectorAll('iframe[src*="youtube"], a[href*="youtube.com/watch"], a[href*="youtu.be"]')].map(e => e.src || e.href).slice(0, 3);
        const h1 = (document.querySelector('h1') || {}).innerText || '';
        return { title: document.title, h1, words: text.split(' ').length, start: text.slice(0, 200), yt };
      });
      console.log(`${info.words >= 250 ? 'OK' : 'THIN'} ${r ? r.status() : '?'} ${info.words}w | ${url} | final=${p.url() === url ? '=' : p.url()} | title=${info.title.slice(0, 70)} | h1=${info.h1.slice(0, 60)} | yt=${info.yt.join(',')} | start=${info.start}`);
    } catch (e) { console.log(`FAIL ${String(e).slice(0, 120)} | ${url}`); }
    await p.close();
  }
  await b.close();
})();
