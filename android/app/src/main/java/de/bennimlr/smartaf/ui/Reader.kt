package de.bennimlr.smartaf.ui

import android.annotation.SuppressLint
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import de.bennimlr.smartaf.*
import org.json.JSONArray
import org.json.JSONObject

private fun esc(s: String) = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")

private fun cssColor(c: androidx.compose.ui.graphics.Color): String {
    val r = (c.red * 255).toInt(); val g = (c.green * 255).toInt(); val b = (c.blue * 255).toInt()
    return "rgba($r,$g,$b,${"%.2f".format(java.util.Locale.US, c.alpha)})"
}

/** The article as paragraph blocks (from Readability), cached locally */
data class Article(val title: String, val byline: String, val blocks: List<Pair<String, String>>) {
    val text get() = blocks.filter { it.first != "img" }.joinToString("\n\n") { it.second }
    val words get() = FeedParser.words(text)

    fun toJson() = JSONObject().put("title", title).put("byline", byline)
        .put("blocks", JSONArray(blocks.map { JSONObject().put("k", it.first).put("x", it.second) })).toString()

    companion object {
        fun from(s: String?): Article? = try {
            val j = JSONObject(s ?: return null)
            val a = j.getJSONArray("blocks")
            Article(j.optString("title"), j.optString("byline"), (0 until a.length()).map { a.getJSONObject(it).optString("k", "p") to a.getJSONObject(it).optString("x") })
        } catch (_: Exception) { null }
    }
}

fun readerHtml(a: Article, item: LearnItem, p: Palette): String {
    val body = StringBuilder()
    // the feed's photo on top when the article itself brings none
    if (a.blocks.none { it.first == "img" }) AppModel.feedItem(item.id)?.imageURL?.let { body.append("<img class=\"hero\" src=\"").append(esc(it)).append("\">\n") }
    for ((k, x) in a.blocks) {
        if (k == "img") { body.append("<img src=\"").append(esc(x)).append("\" loading=\"lazy\" onerror=\"this.remove()\">\n"); continue }
        val tag = when (k) { "h1", "h2" -> "h2"; "h3", "h4" -> "h3"; "li" -> "li"; "blockquote" -> "blockquote"; "pre" -> "pre"; "figcaption" -> "figcaption"; else -> "p" }
        if (k == "h1" && x.trim() == a.title.trim()) continue
        body.append("<$tag>").append(esc(x)).append("</$tag>\n")
    }
    return """<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<style>
html{background:${cssColor(p.bg)};color:${cssColor(p.fg)}}
body{margin:0;padding:22px 22px 120px;font:19px/1.62 'Noto Serif',Georgia,serif;-webkit-text-size-adjust:100%}
main{max-width:65ch;margin:0 auto}
h1{font-size:28px;line-height:1.25;margin:8px 0 6px;font-weight:600}
h2{font-size:22px;line-height:1.3;margin:30px 0 8px}
h3{font-size:19px;margin:24px 0 6px}
.meta{font:13px/1.4 sans-serif;color:${cssColor(p.mute)};margin-bottom:26px}
p,li{margin:0 0 16px} li{margin-left:4px}
blockquote{margin:0 0 16px;padding-left:14px;border-left:3px solid ${cssColor(p.line)};color:${cssColor(p.mute)}}
figcaption{font:13px/1.4 sans-serif;color:${cssColor(p.mute)};margin:-6px 0 16px}
pre{white-space:pre-wrap;font-size:14px}
img{display:block;max-width:100%;height:auto;border-radius:6px;margin:6px auto 16px;background:${cssColor(p.side)}}
::selection{background:${cssColor(p.accentSoft.copy(alpha = 0.35f))}}
mark.sa{background:${cssColor(p.amberSoft)};color:inherit;border-radius:2px}
</style></head><body><main>
<h1>${esc(a.title.ifEmpty { item.title })}</h1>
<div class="meta">${esc(listOf(item.source, a.byline, "${maxOf(1, a.words / 200)} min").filter { it.isNotBlank() }.joinToString(" · "))}</div>
$body
</main>
<script>
var smartafTimer=null;
document.addEventListener('selectionchange',function(){ clearTimeout(smartafTimer); smartafTimer=setTimeout(function(){ SmartAF.onSelection(String(window.getSelection()||'').trim()); },250); });
var lastSent=-1;
window.addEventListener('scroll',function(){ var h=document.documentElement.scrollHeight-window.innerHeight; if(h<=0) return; var r=Math.min(1,Math.max(0,window.scrollY/h)); if(Math.abs(r-lastSent)>0.02){ lastSent=r; SmartAF.onScroll(r); } });
function smartafNorm(s){ return s.replace(/[ \s]+/g,' ').replace(/[„“”«»]/g,'"').replace(/[‚‘’]/g,"'").replace(/[–—]/g,'-').trim(); }
function smartafMark(quotes){
  var blocks=document.querySelectorAll('main p,main li,main blockquote,main h2,main h3,main figcaption');
  quotes.forEach(function(q){
    var nq=smartafNorm(q); if(!nq) return;
    for(var i=0;i<blocks.length;i++){
      var el=blocks[i]; var t=el.textContent; var nt=smartafNorm(t);
      var idx=nt.indexOf(nq.slice(0,Math.min(nq.length,60)));
      if(idx<0) continue;
      if(nt.indexOf(nq)>=0 && el.childNodes.length===1 && el.firstChild.nodeType===3){
        var raw=el.firstChild.nodeValue; var start=-1;
        for(var s=0;s<raw.length;s++){ if(smartafNorm(raw.slice(s)).indexOf(nq)===0){ start=s; break; } }
        if(start>=0){ var end=start; var acc=''; while(end<raw.length && smartafNorm(acc).length<nq.length){ acc+=raw[end]; end++; }
          var r=document.createRange(); r.setStart(el.firstChild,start); r.setEnd(el.firstChild,end);
          var m=document.createElement('mark'); m.className='sa'; try{ r.surroundContents(m); }catch(e){} }
      } else { el.innerHTML='<mark class="sa">'+el.innerHTML+'</mark>'; }
      break;
    }
  });
}
function smartafScrollTo(r){ var h=document.documentElement.scrollHeight-window.innerHeight; window.scrollTo(0,h*r); }
</script></body></html>"""
}

/** Runs Readability on the loaded page and reports the article back */
private fun readabilityScript(lib: String) = "(function(){" + lib + """
;try{
  var a=new Readability(document.cloneNode(true)).parse();
  if(!a){ SmartAF.onArticle(''); return; }
  var d=document.createElement('div'); d.innerHTML=a.content||'';
  var sel='h1,h2,h3,h4,p,li,blockquote,pre,figcaption'; var blocks=[]; var seenImg={};
  d.querySelectorAll(sel+',img').forEach(function(el){
    var k=el.tagName.toLowerCase();
    if(k==='img'){
      // photos from the article: real src (also lazy-loaded ones), absolute, no icons or tracking pixels
      var src=el.getAttribute('data-src')||el.getAttribute('data-original')||el.getAttribute('src')||'';
      if(!src&&el.getAttribute('srcset')) src=el.getAttribute('srcset').split(',')[0].trim().split(' ')[0];
      if(!src||src.indexOf('data:')===0) return;
      try{ src=new URL(src,document.baseURI).href; }catch(e){ return; }
      var w=parseInt(el.getAttribute('width')||'0',10); if(w&&w<120) return;
      if(seenImg[src]) return; seenImg[src]=1;
      blocks.push({k:'img',x:src}); return;
    }
    if(el.querySelector(sel)) return;
    if(el.closest('blockquote')) k='blockquote';
    var x=(el.textContent||'').replace(/\s+/g,' ').trim(); if(x) blocks.push({k:k,x:x});
  });
  SmartAF.onArticle(JSON.stringify({title:a.title||'',byline:a.byline||'',blocks:blocks}));
}catch(e){ SmartAF.onArticle(''); }
})()"""

private fun hiddenCss(selectors: JSONObject, host: String?): String {
    val site = (host ?: "").lowercase().removePrefix("www.")
    val list = selectors.optJSONArray(site) ?: return ""
    return (0 until list.length()).map { list.optString(it) }.filter { !it.contains("{") && !it.contains("}") }
        .joinToString("\n") { "$it{display:none !important}" }
}

private enum class Mode { LOADING, READER, ORIGINAL }

@SuppressLint("SetJavaScriptEnabled")
@Composable
fun ReaderScreen(item0: LearnItem) {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val palette = T.c
    val v = AppModel.version
    val item = remember(v) { AppModel.progress.item(item0.id) ?: item0 }
    val feed = remember { AppModel.feedItem(item0.id) }
    var mode by remember { mutableStateOf(Mode.LOADING) }
    var article by remember { mutableStateOf(Article.from(AppModel.loadText(item0.id, "article"))) }
    var selection by remember { mutableStateOf("") }
    var highlighting by remember { mutableStateOf<String?>(null) }
    var showDone by remember { mutableStateOf(false) }
    var scroll by remember { mutableDoubleStateOf(item.progress) }
    val main = remember { Handler(Looper.getMainLooper()) }
    val readability = remember { ctx.assets.open("readability.js").bufferedReader().use { it.readText() } }
    val quotes = remember(v) { AppModel.progress.highlights().filter { it.itemId == item0.id && it.quote.isNotEmpty() }.map { it.quote } }

    val webView = remember {
        WebView(ctx).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.userAgentString = settings.userAgentString.replace("; wv", "")
            setBackgroundColor(android.graphics.Color.TRANSPARENT)
        }
    }
    // the page is opened first (with your logins for subscriptions), then shown as clean text
    var extracted by remember { mutableStateOf(false) }
    fun showReader(a: Article) {
        mode = Mode.READER
        webView.loadDataWithBaseURL(item0.url, readerHtml(a, item, palette), "text/html", "utf-8", null)
    }
    fun showOriginal() {
        mode = Mode.ORIGINAL
        extracted = true
        webView.loadUrl(item0.url)
    }

    DisposableEffect(Unit) {
        webView.addJavascriptInterface(object {
            @JavascriptInterface fun onArticle(json: String) {
                main.post {
                    if (extracted) return@post
                    extracted = true
                    val a = Article.from(json)
                    if (a != null && a.words >= 120) {
                        AppModel.saveText(item0.id, "article", a.toJson())
                        article = a
                        showReader(a)
                    } else { mode = Mode.ORIGINAL; webView.alpha = 1f }
                }
            }
            @JavascriptInterface fun onSelection(text: String) { main.post { selection = text } }
            @JavascriptInterface fun onScroll(r: Double) { main.post { scroll = r } }
        }, "SmartAF")
        webView.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (mode == Mode.READER && request.isForMainFrame && request.hasGesture()) {
                    val u = request.url.toString()
                    // a YouTube video or an audio file linked in the article plays in the app, not elsewhere
                    if (YouTube.isVideoLink(u) || FeedParser.isAudio(u, null)) {
                        val video = YouTube.isVideoLink(u)
                        main.post { nav.open(LearnItem(u, if (video) "Video aus „${item0.title}“" else "Audio aus „${item0.title}“", if (video) "YouTube" else item0.source,
                            if (video) "youtube" else "podcast", if (video) "video" else "podcast", u, null, item0.topicId, ItemStatus.NEW, AppModel.today, 0.0, false, 0.0)) }
                        return true
                    }
                    ctx.startActivity(Intent(Intent.ACTION_VIEW, request.url)); return true
                }
                return false
            }
            override fun onPageStarted(view: WebView, url: String?, favicon: Bitmap?) {
                if (mode == Mode.ORIGINAL) {
                    val css = hiddenCss(AppModel.progress.hiddenSelectors(), Uri.parse(url ?: "").host)
                    if (css.isNotEmpty()) view.evaluateJavascript("(function(){var s=document.createElement('style');s.textContent=${JSONObject.quote(css)};(document.head||document.documentElement).appendChild(s);})()", null)
                }
            }
            override fun onPageFinished(view: WebView, url: String?) {
                when (mode) {
                    Mode.LOADING -> main.postDelayed({ if (!extracted) view.evaluateJavascript(readabilityScript(readability), null) }, 900)
                    Mode.READER -> {
                        if (quotes.isNotEmpty()) view.evaluateJavascript("smartafMark(${JSONArray(quotes)})", null)
                        if (item.progress in 0.02..0.98) view.postDelayed({ view.evaluateJavascript("smartafScrollTo(${item.progress})", null) }, 300)
                    }
                    Mode.ORIGINAL -> {
                        val css = hiddenCss(AppModel.progress.hiddenSelectors(), Uri.parse(url ?: "").host)
                        if (css.isNotEmpty()) view.evaluateJavascript("(function(){var s=document.createElement('style');s.textContent=${JSONObject.quote(css)};(document.head||document.documentElement).appendChild(s);})()", null)
                    }
                }
            }
        }
        val cached = article
        if (cached != null) showReader(cached)
        else {
            webView.alpha = 0f
            webView.loadUrl(item0.url)
            // pages that never finish loading: try anyway, then show the page itself
            main.postDelayed({ if (!extracted) webView.evaluateJavascript(readabilityScript(readability), null) }, 12000)
            main.postDelayed({ if (!extracted) { extracted = true; mode = Mode.ORIGINAL; webView.alpha = 1f } }, 20000)
        }
        AppModel.change { it.markSeen(item0.id, AppModel.today) }
        onDispose {
            main.removeCallbacksAndMessages(null)
            val st = AppModel.progress.status(item0.id)
            if (scroll > 0.02 && st != ItemStatus.DONE) AppModel.change { it.setProgress(item, scroll, AppModel.today) }
            webView.destroy()
        }
    }
    LaunchedEffect(mode) { if (mode != Mode.LOADING) webView.alpha = 1f }

    Column(Modifier.fillMaxSize().background(T.c.bg)) {
        TopBar(item.source, onBack = { nav.pop() }) {
            TrustBadge(item.source, item.title, item.url, feed?.summary ?: "", item.topicId)
            if (feed != null) IconButton(onClick = { nav.push(Screen.Kontrast(feed)) }) { Text("◐", style = T.sans(18), color = T.c.amber) }
            TextButton(onClick = { if (mode == Mode.READER) showOriginal() else article?.let { showReader(it) } }) {
                Text(if (mode == Mode.READER) "Original" else "Lesemodus", style = T.sans(13))
            }
            IconButton(onClick = {
                ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, item0.url), null))
            }) { Icon(Icons.Filled.Share, "Teilen", tint = T.c.mute) }
        }
        Box(Modifier.weight(1f)) {
            AndroidView({ webView }, Modifier.fillMaxSize())
            if (mode == Mode.LOADING) Column(Modifier.fillMaxSize().background(T.c.bg).padding(28.dp)) {
                Text(item.title, style = T.serif(24, FontWeight.SemiBold), color = T.c.fg)
                Text("Lade den Text …", style = T.sans(14), color = T.c.mute, modifier = Modifier.padding(top = 12.dp))
                LinearProgressIndicator(Modifier.fillMaxWidth().padding(top = 12.dp), color = T.c.accent, trackColor = T.c.line)
                TextButton(onClick = { showOriginal() }, modifier = Modifier.padding(top = 12.dp)) { Text("Seite direkt zeigen") }
            }
        }
        Hairline()
        // news turned into learning: once read, one Wikipedia article as background (real source, nothing generated)
        val readNews = AppModel.isNewsLike(item0) && AppModel.progress.status(item0.id) == ItemStatus.DONE
        // business news: the "Börse & Wirtschaft" module that explains it (specialist sources, not Wikipedia)
        val term = remember(item0.id) { Markets.termsIn(item0.title, 1).firstOrNull() }
        val module = term?.let { Markets.module(it.module) }
        if (readNews && term != null && module != null) {
            val next = module.readings.firstOrNull { !AppModel.isReadingDone(it.id) } ?: module.readings.first()
            Row(Modifier.fillMaxWidth().background(T.c.amberSoft).clickable { nav.open(AppModel.readingItem(next)) }
                .padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Hintergrund dazu: ${term.name}", style = T.sans(11.5f, FontWeight.SemiBold), color = T.c.amber)
                    Text(next.title, style = T.serif(15, FontWeight.SemiBold), color = T.c.fg, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text("${next.source} · Modul ${module.number}", style = T.sans(11.5f), color = T.c.mute, maxLines = 1)
                }
                Text("Lernen →", style = T.sans(13, FontWeight.Medium), color = T.c.accent)
            }
        } else if (readNews) {
            val background by produceState<Pair<String, String>?>(null, item0.id) {
                val lang = if (Kontrast.country(item.source) in setOf("AT", "DE", "CH")) "de" else "en"
                value = runCatching { Kontrast.wikipedia(Kontrast.entities(item.title).ifEmpty { Contrast.keywords(item.title).toList() }, lang).firstOrNull() }.getOrNull()
            }
            background?.let { (title, url) ->
                Row(Modifier.fillMaxWidth().background(T.c.amberSoft).clickable {
                    nav.open(LearnItem("wiki:$title", title, "Wikipedia", "wikipedia", "wiki", url, null, null, ItemStatus.NEW, AppModel.today, 0.0, false, 0.0))
                }.padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Hintergrund dazu", style = T.sans(11.5f, FontWeight.SemiBold), color = T.c.amber)
                        Text(title + " · Wikipedia", style = T.serif(15, FontWeight.SemiBold), color = T.c.fg, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Text("Lernen →", style = T.sans(13, FontWeight.Medium), color = T.c.accent)
                }
            }
        }
        // floating selection bar / actions
        Row(Modifier.fillMaxWidth().background(T.c.side).padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            if (selection.isNotEmpty() && mode == Mode.READER) {
                Text("„${selection.take(60)}${if (selection.length > 60) "…" else ""}“", style = T.serif(13).copy(fontStyle = FontStyle.Italic), color = T.c.mute,
                    maxLines = 1, modifier = Modifier.weight(1f).padding(start = 8.dp))
                TextButton(onClick = { highlighting = selection }) { Text("+ Notiz") }
                Button(onClick = {
                    val q = selection
                    val p = Highlights.markProblem(q, article?.text ?: "")
                    if (p != null) android.widget.Toast.makeText(ctx, p, android.widget.Toast.LENGTH_LONG).show()
                    else {
                        AppModel.change { it.addHighlight(item, q, "", null, AppModel.today) }
                        selection = ""
                        webView.evaluateJavascript("smartafMark(${JSONArray(listOf(q))});window.getSelection().removeAllRanges();", null)
                    }
                }, colors = ButtonDefaults.buttonColors(containerColor = T.c.amber)) { Text("Markieren") }
            } else {
                val status = AppModel.progress.status(item0.id)
                TextButton(onClick = { AppModel.change { it.setStatus(item, if (status == ItemStatus.QUEUED) ItemStatus.IN_PROGRESS else ItemStatus.QUEUED, AppModel.today) } }) {
                    Text(if (status == ItemStatus.QUEUED) "✓ Auf der Liste" else "Später")
                }
                Spacer(Modifier.weight(1f))
                Text(if (mode == Mode.READER) "${(scroll * 100).toInt()} %" else "", style = T.mono(12), color = T.c.faint)
                Spacer(Modifier.width(12.dp))
                // news is read, not learned: no summary check, it just leaves the page
                val isNews = remember(item0.id) { AppModel.isNewsLike(item0) }
                if (isNews) Button(onClick = { AppModel.markNewsRead(item) }) { Text(if (status == ItemStatus.DONE) "Gelesen ✓" else "Gelesen") }
                else Button(onClick = { showDone = true }) { Text(if (status == ItemStatus.DONE) "Erledigt ✓" else "Fertig") }
            }
        }
    }

    highlighting?.let { q ->
        HighlightDialog(item, q, null, article?.text ?: "", onDismiss = { highlighting = null }) {
            highlighting = null
            webView.evaluateJavascript("smartafMark(${JSONArray(listOf(q))});window.getSelection().removeAllRanges();", null)
        }
    }
    if (showDone) DoneDialog(item, feed, article?.blocks?.filter { it.first == "p" }?.map { it.second } ?: emptyList(), emptyList()) { showDone = false }
}

/** Save a passage (verbatim, checked) or a moment (timestamp) with your own words */
@Composable
fun HighlightDialog(item: LearnItem, quote: String, timestamp: Double?, sourceText: String, onDismiss: () -> Unit, onSaved: () -> Unit) {
    var note by remember { mutableStateOf("") }
    var problem by remember { mutableStateOf<String?>(null) }
    AlertDialog(onDismissRequest = onDismiss,
        title = { Text(if (quote.isEmpty()) "Moment merken" else "Markieren", style = T.serif(20, FontWeight.SemiBold)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                if (quote.isNotEmpty()) Row {
                    Box(Modifier.width(3.dp).heightIn(min = 20.dp).background(T.c.amber))
                    Text("„$quote“", style = T.serif(15).copy(fontStyle = FontStyle.Italic), color = T.c.fg, modifier = Modifier.padding(start = 10.dp))
                }
                timestamp?.let { Text("bei ${Transcript.clock(it)}", style = T.mono(13), color = T.c.amber, modifier = Modifier.padding(top = 6.dp)) }
                OutlinedTextField(note, { note = it; problem = null }, label = { Text("Warum relevant? In eigenen Worten") }, minLines = 3,
                    modifier = Modifier.fillMaxWidth().padding(top = 10.dp))
                problem?.let { Text(it, color = MaterialTheme.colorScheme.error, style = T.sans(13), modifier = Modifier.padding(top = 4.dp)) }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                val p = Highlights.problem(quote, note, timestamp, sourceText)
                if (p != null) problem = p
                else { AppModel.change { it.addHighlight(item, quote, note, timestamp, AppModel.today) }; onSaved() }
            }) { Text("Sichern") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Abbrechen") } })
}

/** End of an item: your summary in at most 3 sentences against key points from the source (Feynman), and stars for the source */
@Composable
fun DoneDialog(item: LearnItem, feed: FeedItem?, paragraphs: List<String>, chapters: List<Chapter>, onDismiss: () -> Unit) {
    val v = AppModel.version
    var stars by remember { mutableIntStateOf(AppModel.progress.rating(item.id)) }
    var summary by remember { mutableStateOf("") }
    var checked by remember { mutableStateOf(false) }
    val highlights = remember(v) { AppModel.progress.highlights().filter { it.itemId == item.id }.map { it.quote.ifEmpty { it.note } } }
    val points = remember(v) { Feynman.keyPoints(paragraphs, highlights, chapters.ifEmpty { feed?.chapters ?: emptyList() }) }
    AlertDialog(onDismissRequest = onDismiss,
        title = { Text("Was nimmst du mit?", style = T.serif(20, FontWeight.SemiBold)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                OutlinedTextField(summary, { summary = it; checked = false }, label = { Text("In höchstens 3 Sätzen, eigene Worte") }, minLines = 3,
                    modifier = Modifier.fillMaxWidth())
                if (points.isNotEmpty() && summary.isNotBlank()) {
                    TextButton(onClick = { checked = true }) { Text("Mit der Quelle vergleichen") }
                }
                if (checked) {
                    for ((text, origin) in points) {
                        val ok = Feynman.coverage(text, summary) >= 0.34
                        Row(Modifier.padding(vertical = 3.dp)) {
                            Text(if (ok) "✓" else "○", color = if (ok) T.c.good else T.c.faint, style = T.sans(14), modifier = Modifier.width(20.dp))
                            Column {
                                Text(text, style = T.serif(14), color = if (ok) T.c.fg else T.c.mute)
                                Text(origin, style = T.sans(11), color = T.c.faint)
                            }
                        }
                    }
                    if (Feynman.sentences(summary).size > 3) Text("Mehr als 3 Sätze – geht es kürzer?", style = T.sans(13), color = T.c.amber)
                }
                Text("Was hat dir ${item.source.ifEmpty { "die Quelle" }} gebracht?", style = T.sans(14), color = T.c.fg, modifier = Modifier.padding(top = 14.dp))
                Row {
                    for (i in 1..5) Text(if (i <= stars) "★" else "☆", style = T.sans(28), color = if (i <= stars) T.c.amber else T.c.faint,
                        modifier = Modifier.clickable { stars = i }.padding(horizontal = 4.dp))
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                AppModel.change {
                    if (stars > 0) it.rate(item, stars, AppModel.today)
                    it.setStatus(item, ItemStatus.DONE, AppModel.today)
                }
                onDismiss()
            }) { Text("Erledigt") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Noch nicht") } })
}
