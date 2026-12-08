package at.bennimlr.smartaf.reader

import android.content.Context
import android.view.View
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.core.Transcript
import at.bennimlr.smartaf.core.TranscriptLine
import at.bennimlr.smartaf.ui.Retained
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonPrimitive

/**
 * YouTube-Video in der App (youtube-nocookie) mit den Untertiteln des Videos als mitlaufendem Transkript.
 * Das Transkript ist die Untertitelspur, die der Player selbst lädt. Hat ein Video keine, gibt es keins.
 */
class VideoController(context: Context, val videoId: String, start: Int? = null) : Retained {
    data class Track(val code: String, val name: String, val auto: Boolean)

    val webView: WebView = WebSetup.make(context)
    var transcript by mutableStateOf<List<TranscriptLine>>(emptyList()); private set
    var time by mutableDoubleStateOf(0.0); private set
    var duration by mutableDoubleStateOf(0.0); private set
    var paused by mutableStateOf(true); private set
    /** Spuren (null = noch unbekannt, leer = keine) */
    var tracks by mutableStateOf<List<Track>?>(null); private set
    var trackLang by mutableStateOf(""); private set
    var title by mutableStateOf(""); private set
    /** Vollbild-Ansicht des Players, solange aktiv */
    var fullscreen by mutableStateOf<View?>(null); private set
    private var fullscreenCallback: WebChromeClient.CustomViewCallback? = null

    init {
        webView.addJavascriptInterface(Bridge(), "SmartAFVideo")
        webView.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView, url: String?) {
                view.evaluateJavascript(hook("de"), null)
            }
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                // Klick auf das YouTube-Logo o. Ä.: nicht aus dem Player wegnavigieren
                return request.url.host?.contains("youtube") != true || !request.url.path.orEmpty().startsWith("/embed")
            }
        }
        webView.webChromeClient = object : WebChromeClient() {
            override fun onShowCustomView(view: View, callback: CustomViewCallback) {
                fullscreen = view; fullscreenCallback = callback
            }
            override fun onHideCustomView() {
                fullscreen = null; fullscreenCallback = null
            }
        }
        val src = "https://www.youtube-nocookie.com/embed/$videoId?cc_lang_pref=de&hl=de&rel=0&playsinline=1" + (start?.let { "&start=$it" } ?: "")
        // YouTube verlangt einen Verweis auf die einbettende Seite
        webView.loadUrl(src, mapOf("Referer" to "https://smartaf.app/"))
    }

    fun exitFullscreen() { fullscreenCallback?.onCustomViewHidden(); fullscreen = null }

    private inner class Bridge {
        @JavascriptInterface fun post(json: String) {
            val o = runCatching { Json.parseToJsonElement(json) as? JsonObject }.getOrNull() ?: return
            webView.post { receive(o) }
        }
    }

    private fun receive(o: JsonObject) {
        when (o["type"]?.jsonPrimitive?.contentOrNull) {
            "time" -> {
                o["t"]?.jsonPrimitive?.doubleOrNull?.let { time = it }
                o["paused"]?.jsonPrimitive?.booleanOrNull?.let { paused = it }
                o["d"]?.jsonPrimitive?.doubleOrNull?.takeIf { it.isFinite() && it > 0 }?.let { duration = it }
                o["title"]?.jsonPrimitive?.contentOrNull?.takeIf { it.isNotBlank() }?.let { title = it.trim() }
            }
            "captions" -> {
                val body = o["body"]?.jsonPrimitive?.contentOrNull ?: return
                val lang = o["lang"]?.jsonPrimitive?.contentOrNull ?: ""
                if (transcript.isNotEmpty() && (lang.isEmpty() || lang == trackLang)) return
                val lines = Transcript.parse(body)
                if (lines.isNotEmpty()) {
                    transcript = lines
                    if (lang.isNotEmpty()) trackLang = lang
                }
            }
            "tracks" -> tracks = (o["list"] as? JsonArray)?.mapNotNull { e ->
                val t = e as? JsonObject ?: return@mapNotNull null
                Track(
                    t["code"]?.jsonPrimitive?.contentOrNull ?: "", t["name"]?.jsonPrimitive?.contentOrNull ?: "",
                    t["auto"]?.jsonPrimitive?.booleanOrNull ?: false,
                )
            } ?: emptyList()
        }
    }

    fun seek(seconds: Double) {
        webView.evaluateJavascript("(function(){var v=document.querySelector('video'); if(v){ v.currentTime=$seconds; v.play(); }})()", null)
        time = seconds
    }

    fun selectTrack(code: String) {
        trackLang = code
        transcript = emptyList()
        webView.evaluateJavascript("window.__smartafTrack && window.__smartafTrack(${Scripts.js(code)})", null)
    }

    override fun close() {
        exitFullscreen()
        webView.removeJavascriptInterface("SmartAFVideo")
        WebSetup.destroyLater(webView)
    }

    /** Läuft im Player: fängt die Untertitel ab, die er lädt, und meldet Zeit, Titel und Spuren. (Wie am Mac.) */
    private fun hook(lang: String) = """
    (function(){
      if(window.__smartafHook) return; window.__smartafHook=1;
      var PREF = ['$lang', 'de', 'en'];
      function send(m){ try{ SmartAFVideo.post(JSON.stringify(m)); }catch(e){} }
      function check(u,t){ if(u && String(u).indexOf('timedtext')>=0 && t && t.length>20) send({type:'captions',body:t,lang:(String(u).match(/[?&]lang=([^&]+)/)||[])[1]||''}); }
      var of=window.fetch;
      if(of){ window.fetch=function(i,o){ var u=(typeof i==='string')?i:(i&&i.url); return of.apply(this,arguments).then(function(r){ try{ if(u&&String(u).indexOf('timedtext')>=0) r.clone().text().then(function(t){check(u,t);}); }catch(e){} return r; }); }; }
      var oo=XMLHttpRequest.prototype.open; XMLHttpRequest.prototype.open=function(m,u){ this.__smartafURL=u; return oo.apply(this,arguments); };
      var os=XMLHttpRequest.prototype.send; XMLHttpRequest.prototype.send=function(){ var x=this; x.addEventListener('load',function(){ try{ if(x.responseType===''||x.responseType==='text') check(x.__smartafURL,x.responseText); }catch(e){} }); return os.apply(this,arguments); };
      var hide=document.createElement('style'); hide.textContent='.ytp-caption-window-container{display:none !important}';
      (document.head||document.documentElement).appendChild(hide);
      var reported=false;
      function pick(tracks, wanted){
        var codes=tracks.map(function(t){ return t.languageCode; });
        var order = wanted ? [wanted] : PREF;
        for (var i=0;i<order.length;i++){ var j=codes.indexOf(order[i]); if(j>=0) return tracks[j]; }
        return tracks[0];
      }
      function load(wanted){
        var p=document.getElementById('movie_player');
        if(!p || !p.loadModule || !p.getOption) return false;
        try { p.loadModule('captions'); } catch(e) {}
        var tracks=[]; try { tracks=p.getOption('captions','tracklist')||[]; } catch(e) {}
        if(!tracks.length) return false;
        if(!reported){ reported=true; send({type:'tracks', list:tracks.map(function(t){ return {code:t.languageCode, name:(t.displayName||t.languageName||t.languageCode), auto:(t.kind==='asr')}; })}); }
        var t=pick(tracks, wanted);
        try { p.setOption('captions','track',{languageCode:t.languageCode}); } catch(e) {}
        return true;
      }
      window.__smartafTrack=function(c){ load(c); };
      var tries=0, saidNone=false;
      var timer=setInterval(function(){
        tries++;
        if(load()){ clearInterval(timer); return; }
        var v=document.querySelector('video');
        if(!saidNone && !reported && v && v.currentTime>8){ saidNone=true; send({type:'tracks', list:[]}); }
        if(tries>3600) clearInterval(timer);
      },500);
      setInterval(function(){ var v=document.querySelector('video'); var tt=(document.querySelector('.ytp-title-link')||{}).textContent||''; if(v) send({type:'time',t:v.currentTime,paused:v.paused,d:v.duration||0,title:tt}); },1000);
    })();
    """.trimIndent()
}
