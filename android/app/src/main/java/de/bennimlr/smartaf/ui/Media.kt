package de.bennimlr.smartaf.ui

import android.annotation.SuppressLint
import android.content.Intent
import android.net.Uri
import android.webkit.WebChromeClient
import android.webkit.WebView
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.media3.common.Player
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import de.bennimlr.smartaf.*
import kotlinx.coroutines.delay
import org.json.JSONObject

/** Runs inside the YouTube player frame: reads the caption file the player downloads, reports the time, seeks on request */
private fun videoHook(lang: String) = """
(function(){
  if(location.hostname.indexOf('youtube')<0) return;
  var PREF=['$lang','de','en'];
  function send(m){ try{ smartafVideo.postMessage(JSON.stringify(m)); }catch(e){} }
  function check(u,t){ if(u && String(u).indexOf('timedtext')>=0 && t && t.length>20) send({type:'captions',body:t,lang:(String(u).match(/[?&]lang=([^&]+)/)||[])[1]||''}); }
  var of=window.fetch;
  if(of){ window.fetch=function(i,o){ var u=(typeof i==='string')?i:(i&&i.url); return of.apply(this,arguments).then(function(r){ try{ if(u&&String(u).indexOf('timedtext')>=0) r.clone().text().then(function(t){check(u,t);}); }catch(e){} return r; }); }; }
  var oo=XMLHttpRequest.prototype.open; XMLHttpRequest.prototype.open=function(m,u){ this.__smartafURL=u; return oo.apply(this,arguments); };
  var os=XMLHttpRequest.prototype.send; XMLHttpRequest.prototype.send=function(){ var x=this; x.addEventListener('load',function(){ try{ if(x.responseType===''||x.responseType==='text') check(x.__smartafURL,x.responseText); }catch(e){} }); return os.apply(this,arguments); };
  var hide=document.createElement('style'); hide.textContent='.ytp-caption-window-container{display:none !important}';
  var shown=false;
  function applyHide(){ if(!shown && !hide.isConnected) (document.head||document.documentElement).appendChild(hide); if(shown && hide.isConnected) hide.remove(); }
  document.addEventListener('click',function(e){ if(e.target.closest && e.target.closest('.ytp-subtitles-button')){ shown=!shown; applyHide(); } },true);
  function pick(tracks){ var codes=tracks.map(function(t){ return t.languageCode; }); for(var i=0;i<PREF.length;i++){ var j=codes.indexOf(PREF[i]); if(j>=0) return tracks[j]; } return tracks[0]; }
  function load(){
    var p=document.getElementById('movie_player');
    if(!p || !p.loadModule || !p.getOption) return false;
    try{ p.loadModule('captions'); }catch(e){}
    var tracks=[]; try{ tracks=p.getOption('captions','tracklist')||[]; }catch(e){}
    if(!tracks.length) return false;
    var t=pick(tracks); try{ p.setOption('captions','track',{languageCode:t.languageCode}); }catch(e){}
    applyHide(); return true;
  }
  var tries=0; var timer=setInterval(function(){ tries++; if(load()||tries>40){ clearInterval(timer); if(tries>40) send({type:'nocaptions'}); } },500);
  setInterval(function(){ var v=document.querySelector('video'); if(v) send({type:'time',t:v.currentTime,paused:v.paused,d:v.duration||0}); },1000);
  window.addEventListener('message',function(e){ var d=e.data; if(d && d.smartafSeek!==undefined){ var v=document.querySelector('video'); if(v){ v.currentTime=d.smartafSeek; v.play(); } } if(d && d.smartafPause){ var w=document.querySelector('video'); if(w) w.pause(); } });
})();
"""

@OptIn(ExperimentalFoundationApi::class)
@SuppressLint("SetJavaScriptEnabled", "RequiresFeature")
@Composable
fun VideoScreen(item0: LearnItem, start: Double?, smartClip: Boolean = false) {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val v = AppModel.version
    val item = remember(v) { AppModel.progress.item(item0.id) ?: item0 }
    val feed = remember { AppModel.feedItem(item0.id) }
    val videoID = remember { YouTube.videoID(item0.url) }
    var transcript by remember { mutableStateOf(AppModel.loadText(item0.id, "transcript")?.let { Transcript.fromJson(it) } ?: emptyList()) }
    var noCaptions by remember { mutableStateOf(false) }
    var time by remember { mutableDoubleStateOf(start ?: item.progress) }
    // Smart-Clip from "In Videos suchen": stops by itself after about 90 seconds
    var clipEnd by remember { mutableStateOf(if (smartClip && start != null) start + 90 else null) }
    var clipDone by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var marking by remember { mutableStateOf<Pair<String, Double>?>(null) }
    var showDone by remember { mutableStateOf(false) }
    val supported = remember { WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT) && WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER) }
    val lang = feed?.language ?: "de"
    val listState = rememberLazyListState()

    val webView = remember {
        WebView(ctx).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.mediaPlaybackRequiresUserGesture = false
            webChromeClient = WebChromeClient()
            setBackgroundColor(android.graphics.Color.BLACK)
        }
    }
    DisposableEffect(Unit) {
        val origins = setOf("https://www.youtube-nocookie.com", "https://www.youtube.com")
        if (supported) {
            WebViewCompat.addWebMessageListener(webView, "smartafVideo", origins) { _, message, _, _, _ ->
                val j = runCatching { JSONObject(message.data ?: "") }.getOrNull() ?: return@addWebMessageListener
                when (j.optString("type")) {
                    "time" -> time = j.optDouble("t", time)
                    "captions" -> if (transcript.isEmpty()) {
                        val lines = Transcript.parse(j.optString("body"))
                        if (lines.isNotEmpty()) { transcript = lines; AppModel.saveText(item0.id, "transcript", Transcript.toJson(lines)) }
                    }
                    "nocaptions" -> noCaptions = true
                }
            }
            WebViewCompat.addDocumentStartJavaScript(webView, videoHook(lang), origins)
        }
        val startAt = (start ?: item.progress.takeIf { it > 10 })?.toInt()
        val src = "https://www.youtube-nocookie.com/embed/$videoID?cc_lang_pref=$lang&hl=$lang&rel=0&playsinline=1" + (startAt?.let { "&start=$it" } ?: "")
        val html = """<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style></head>
<body><iframe id="p" src="$src" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe>
<script>function smartafSeek(t){document.getElementById('p').contentWindow.postMessage({smartafSeek:t},'*');}function smartafPause(){document.getElementById('p').contentWindow.postMessage({smartafPause:1},'*');}</script></body></html>"""
        // keep everything inside the app: YouTube's own links ("Auf YouTube ansehen", end screens) never open the YouTube app
        webView.webViewClient = object : android.webkit.WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: android.webkit.WebResourceRequest): Boolean {
                val u = request.url.toString()
                if (!request.isForMainFrame) return false
                return !u.startsWith("https://de.bennimlr.smartaf/")
            }
        }
        // YouTube wants embeds in apps to say who they are (referrer = the app id), otherwise it shows error 152/153
        if (videoID != null) webView.loadDataWithBaseURL("https://de.bennimlr.smartaf/", html, "text/html", "utf-8", null)
        AppModel.change { it.markSeen(item0.id, AppModel.today) }
        onDispose {
            if (time > 10 && AppModel.progress.status(item0.id) != ItemStatus.DONE) AppModel.change { it.setProgress(item, time, AppModel.today) }
            webView.destroy()
        }
    }
    val current = remember(transcript, time) { transcript.indexOfLast { it.start <= time + 0.25 } }
    val shown = remember(transcript, query) { if (query.isBlank()) transcript.withIndex().toList() else transcript.withIndex().filter { it.value.text.contains(query, ignoreCase = true) } }
    LaunchedEffect(time >= (clipEnd ?: Double.MAX_VALUE)) {
        if (clipEnd != null && time >= clipEnd!!) { webView.evaluateJavascript("smartafPause()", null); clipEnd = null; clipDone = true }
    }
    LaunchedEffect(current) { if (query.isBlank() && current > 2) listState.animateScrollToItem(current - 2) }

    Column(Modifier.fillMaxSize().background(T.c.bg)) {
        TopBar(item.source, onBack = { nav.pop() }) {
            if (feed != null) IconButton(onClick = { nav.push(Screen.Kontrast(feed)) }) { Text("◐", style = T.sans(18), color = T.c.amber) }
            IconButton(onClick = { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(item0.url + (if (time > 5) (if (item0.url.contains("?")) "&" else "?") + "t=${time.toInt()}s" else "")))) }) {
                Icon(Icons.Filled.PlayArrow, "In YouTube öffnen", tint = T.c.mute)
            }
        }
        AndroidView({ webView }, Modifier.fillMaxWidth().aspectRatio(16f / 9f))
        Column(Modifier.padding(horizontal = 16.dp, vertical = 10.dp)) {
            Text(item.title, style = T.serif(18, FontWeight.SemiBold), color = T.c.fg, maxLines = 2)
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 6.dp)) {
                Text(Transcript.clock(time), style = T.mono(13), color = T.c.mute)
                if (clipEnd != null) Text("  · Clip, stoppt bei ${Transcript.clock(clipEnd!!)}", style = T.sans(12.5f), color = T.c.mute)
                if (clipDone) TextButton(onClick = { clipDone = false; webView.evaluateJavascript("smartafSeek(${time.toInt()})", null) }) { Text("Weiterschauen") }
                Spacer(Modifier.weight(1f))
                TextButton(onClick = { marking = "" to time }) { Text("Moment merken") }
                Button(onClick = { showDone = true }) { Text(if (AppModel.progress.status(item0.id) == ItemStatus.DONE) "Erledigt ✓" else "Fertig") }
            }
        }
        val chapters = feed?.chapters ?: emptyList()
        if (chapters.isNotEmpty()) Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 2.dp)) {
            for (c in chapters) Pill(Transcript.clock(c.seconds.toDouble()) + " " + c.title.take(28), false) { webView.evaluateJavascript("smartafSeek(${c.seconds})", null) }
        }
        Hairline()
        if (transcript.isNotEmpty()) {
            OutlinedTextField(query, { query = it }, placeholder = { Text("Im Transkript suchen") }, singleLine = true,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp))
            Text("Tippen springt hin · gedrückt halten markiert die Stelle", style = T.sans(11), color = T.c.faint, modifier = Modifier.padding(horizontal = 16.dp))
        }
        LazyColumn(Modifier.weight(1f), state = listState) {
            if (transcript.isEmpty()) item {
                Empty(when {
                    videoID == null -> "Kein YouTube-Video."
                    !supported -> "Transkripte brauchen eine neuere Android-System-WebView (im Play Store aktualisieren)."
                    noCaptions -> "Dieses Video hat keine Untertitel – also auch kein Transkript."
                    else -> "Starte das Video – das Transkript erscheint, sobald der Player die Untertitel lädt."
                })
            }
            itemsIndexed(shown, key = { _, l -> l.index }) { _, l ->
                val isCurrent = l.index == current
                Row(Modifier.fillMaxWidth().background(if (isCurrent) T.c.amberSoft else T.c.bg)
                    .combinedClickable(onClick = { webView.evaluateJavascript("smartafSeek(${l.value.start})", null) },
                        onLongClick = { marking = l.value.text to l.value.start })
                    .padding(horizontal = 16.dp, vertical = 6.dp)) {
                    Text(Transcript.clock(l.value.start), style = T.mono(12), color = T.c.faint, modifier = Modifier.width(56.dp).padding(top = 2.dp))
                    Text(l.value.text, style = T.serif(16), color = if (isCurrent) T.c.fg else T.c.fg.copy(alpha = 0.85f))
                }
            }
        }
    }
    marking?.let { (q, t) ->
        HighlightDialog(item, q, t, transcript.joinToString(" ") { it.text }, onDismiss = { marking = null }) { marking = null }
    }
    if (showDone) DoneDialog(item, feed, emptyList(), feed?.chapters ?: emptyList()) { showDone = false }
}

@Composable
fun PodcastScreen(item0: LearnItem, start: Double?) {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val v = AppModel.version
    val item = remember(v) { AppModel.progress.item(item0.id) ?: item0 }
    val feed = remember { AppModel.feedItem(item0.id) }
    // the episode's audio: from the feed, else the same episode found by title in any loaded feed, else a direct audio link
    val audioURL = remember { feed?.audioURL ?: AppModel.feeds.values.asSequence().flatten().firstOrNull { it.audioURL != null && it.title == item0.title }?.audioURL
        ?: item0.url.takeIf { FeedParser.isAudio(it, null) } }
    var controller by remember { mutableStateOf(Audio.controller) }
    var pos by remember { mutableDoubleStateOf(start ?: item.progress) }
    var dur by remember { mutableDoubleStateOf((feed?.duration ?: 0).toDouble()) }
    var playing by remember { mutableStateOf(false) }
    var speed by remember { mutableFloatStateOf(1f) }
    var marking by remember { mutableStateOf(false) }
    var showDone by remember { mutableStateOf(false) }
    var dragging by remember { mutableStateOf<Float?>(null) }

    LaunchedEffect(Unit) {
        Audio.connect(ctx) { c ->
            if (audioURL != null) {
                Audio.load(c, item, audioURL, start ?: item.progress)
                if (start != null) c.seekTo((start * 1000).toLong())
            }
            controller = c
            speed = c.playbackParameters.speed
        }
        AppModel.change { it.markSeen(item0.id, AppModel.today) }
    }
    LaunchedEffect(controller) {
        val c = controller ?: return@LaunchedEffect
        while (true) {
            if (Audio.currentId == item0.id) {
                pos = c.currentPosition / 1000.0
                if (c.duration > 0) dur = c.duration / 1000.0
                playing = c.isPlaying
            }
            delay(500)
        }
    }
    DisposableEffect(Unit) {
        onDispose { if (pos > 10 && AppModel.progress.status(item0.id) != ItemStatus.DONE) AppModel.change { it.setProgress(item, pos, AppModel.today) } }
    }

    Column(Modifier.fillMaxSize().background(T.c.bg)) {
        TopBar(item.source, onBack = { nav.pop() })
        Column(Modifier.weight(1f).padding(horizontal = 22.dp)) {
            Text(item.title, style = T.serif(24, FontWeight.SemiBold), color = T.c.fg, modifier = Modifier.padding(top = 18.dp))
            feed?.summary?.takeIf { it.isNotBlank() }?.let { Text(it, style = T.serif(16), color = T.c.mute, maxLines = 6, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis, modifier = Modifier.padding(top = 10.dp)) }
            if (audioURL == null) Text("Die Audiodatei dieser Folge ist noch nicht geladen. Zieh auf „Heute“ die Feeds neu (oder schalte die Quelle unter Einstellungen → Quellen ein), dann läuft sie hier.",
                style = T.sans(13), color = T.c.amber, modifier = Modifier.padding(top = 10.dp))
            Spacer(Modifier.height(24.dp))
            Slider(value = dragging ?: (if (dur > 0) (pos / dur).toFloat().coerceIn(0f, 1f) else 0f),
                onValueChange = { dragging = it },
                onValueChangeFinished = { dragging?.let { f -> controller?.seekTo((f * dur * 1000).toLong()) }; dragging = null },
                colors = SliderDefaults.colors(thumbColor = T.c.accent, activeTrackColor = T.c.accent, inactiveTrackColor = T.c.line))
            Row {
                Text(Transcript.clock(pos), style = T.mono(12), color = T.c.mute)
                Spacer(Modifier.weight(1f))
                Text(if (dur > 0) "−" + Transcript.clock(dur - pos) else "", style = T.mono(12), color = T.c.mute)
            }
            Row(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = { controller?.seekBack() }) { Text("−15 s", style = T.sans(16)) }
                Box(Modifier.size(68.dp).clip(RoundedCornerShape(34.dp)).background(T.c.accent), contentAlignment = Alignment.Center) {
                    IconButton(onClick = {
                        val c = controller ?: return@IconButton
                        if (audioURL == null) return@IconButton
                        if (Audio.currentId != item0.id) Audio.load(c, item, audioURL, pos)
                        if (c.isPlaying) c.pause() else { if (c.playbackState == Player.STATE_ENDED) c.seekTo(0); c.play() }
                    }) {
                        if (playing) Text("❚❚", style = T.sans(20, FontWeight.Bold), color = T.c.bg)
                        else Icon(Icons.Filled.PlayArrow, "Abspielen", tint = T.c.bg, modifier = Modifier.size(36.dp))
                    }
                }
                TextButton(onClick = { controller?.seekForward() }) { Text("+30 s", style = T.sans(16)) }
            }
            Row(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.Center) {
                for (s in listOf(1f, 1.25f, 1.5f, 2f)) Pill(if (s == 1f) "1×" else "${s}×", speed == s) { speed = s; controller?.setPlaybackSpeed(s) }
            }
            val chapters = feed?.chapters ?: emptyList()
            if (chapters.isNotEmpty()) {
                Section("Kapitel")
                LazyColumn(Modifier.weight(1f)) {
                    itemsIndexed(chapters) { _, c ->
                        Row(Modifier.fillMaxWidth().clickable { controller?.seekTo(c.seconds * 1000L) }.padding(vertical = 6.dp)) {
                            Text(Transcript.clock(c.seconds.toDouble()), style = T.mono(12), color = T.c.faint, modifier = Modifier.width(60.dp))
                            Text(c.title, style = T.serif(15), color = T.c.fg)
                        }
                    }
                }
            }
        }
        Hairline()
        Row(Modifier.fillMaxWidth().background(T.c.side).padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClick = { marking = true }) { Text("Moment merken") }
            Spacer(Modifier.weight(1f))
            Button(onClick = { showDone = true }) { Text(if (AppModel.progress.status(item0.id) == ItemStatus.DONE) "Erledigt ✓" else "Fertig") }
        }
    }
    if (marking) HighlightDialog(item, "", pos, "", onDismiss = { marking = false }) { marking = false }
    if (showDone) DoneDialog(item, feed, emptyList(), feed?.chapters ?: emptyList()) { showDone = false }
}
