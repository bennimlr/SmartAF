package at.bennimlr.smartaf.reader

import android.content.Context
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive

/** JavaScript für die Webansichten: Lesemodus (Mozilla Readability), Ablenkungen ausblenden, Lesefortschritt. */
object Scripts {
    @Volatile private var readability: String? = null

    fun readability(context: Context): String = readability ?: runCatching {
        context.assets.open("reader/Readability.js").bufferedReader().use { it.readText() }
    }.getOrDefault("").also { readability = it }

    /** Text als JavaScript-Zeichenkette */
    fun js(s: String): String = Json.encodeToString(JsonPrimitive.serializer(), JsonPrimitive(s))

    /** Ergebnis von evaluateJavascript (JSON-Wert) als Text */
    fun result(raw: String?): String? {
        if (raw == null || raw == "null" || raw == "undefined") return null
        return runCatching { (Json.parseToJsonElement(raw) as? JsonPrimitive)?.content }.getOrNull()
    }

    fun extract(context: Context): String = readability(context) +
        "\n;(function(){ try { var a = new Readability(document.cloneNode(true)).parse(); " +
        "return a ? JSON.stringify({title:a.title||'', byline:a.byline||'', content:a.content||'', length:a.length||0}) : ''; } catch(e) { return ''; } })();"

    /** Setzt (oder ersetzt) das Stylesheet mit den ausgeblendeten Elementen dieser Website. */
    fun applyHidden(selectors: List<String>): String {
        val css = selectors.joinToString("\n") { "$it{display:none!important}" }
        return """
        (function(){
          var s=document.getElementById('smartaf-hide');
          if(!s){ s=document.createElement('style'); s.id='smartaf-hide'; (document.head||document.documentElement).appendChild(s); }
          s.textContent=${js(css)};
        })();
        """.trimIndent()
    }

    /** Auswahlmodus fürs Handy: Antippen blendet ein Element aus (kurz rot markiert). */
    const val PICK = """
    (function(){
      if(window.__smartafPick) return; window.__smartafPick=true;
      function ok(s){ return /^[A-Za-z][\w-]*$/.test(s) && !/\d{4,}/.test(s); }
      function sel(el){
        var parts=[];
        while(el && el.nodeType===1 && el!==document.body && el!==document.documentElement && parts.length<5){
          if(el.id && ok(el.id)){ parts.unshift('#'+el.id); break; }
          var p=el.tagName.toLowerCase();
          var cls=[].slice.call(el.classList).filter(ok).slice(0,2);
          if(cls.length) p+='.'+cls.join('.');
          var parent=el.parentElement;
          if(parent){ var same=[].filter.call(parent.children,function(c){return c.tagName===el.tagName;}); if(same.length>1) p+=':nth-of-type('+(same.indexOf(el)+1)+')'; }
          parts.unshift(p); el=parent;
        }
        return parts.join(' > ');
      }
      function click(e){
        e.preventDefault(); e.stopPropagation();
        var el=document.elementFromPoint(e.clientX,e.clientY);
        if(!el||el===document.body||el===document.documentElement) return;
        var s=sel(el);
        el.style.setProperty('outline','3px solid #d33','important');
        setTimeout(function(){ el.style.setProperty('display','none','important'); }, 180);
        try{ SmartAFReader.hide(s); }catch(x){}
      }
      window.__smartafStopPick=function(){ document.removeEventListener('click',click,true); window.__smartafPick=false; };
      document.addEventListener('click',click,true);
    })();
    """

    const val STOP_PICK = "window.__smartafStopPick && window.__smartafStopPick();"

    /** Meldet, wie weit gelesen wurde (0 … 1); kurze Texte zählen nach 15 Sekunden als gelesen. */
    const val PROGRESS = """
    (function(){
      if (window.__smartafProg) return; window.__smartafProg = 1;
      var last = 0, pending = false;
      function send(){
        var h = Math.max(document.documentElement.scrollHeight, 1);
        var f = Math.min(1, (window.scrollY + window.innerHeight) / h);
        if (f > last + 0.04 || (f >= 0.99 && last < 0.99)) { last = f; try { SmartAFReader.progress(f); } catch(e) {} }
      }
      window.addEventListener('scroll', function(){ if (pending) return; pending = true; setTimeout(function(){ pending = false; send(); }, 800); }, {passive: true});
      setTimeout(send, 15000);
    })();
    """
}

/** Seite im Lesemodus: Titel, Autor, Text in Serifenschrift; Farben wie die App (hell/dunkel). */
object ReaderTemplate {
    private fun escape(s: String) = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

    fun page(title: String, byline: String?, host: String, body: String, dark: Boolean): String {
        val vars = if (dark) "--bg:#131312; --fg:#E8E5DF; --mute:#8F8A82; --line:#2A2927; --accent:#86A2FF; --mark: rgba(235,178,74,.30);"
        else "--bg:#FAF9F6; --fg:#1D1C1A; --mute:#77726A; --line:#E6E2DA; --accent:#2E56C9; --mark: rgba(232,170,40,.32);"
        return """
        <!doctype html><html lang="de"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        :root { color-scheme: ${if (dark) "dark" else "light"}; $vars }
        html { background: var(--bg); }
        body { font: 18px/1.62 "Source Serif 4", "Noto Serif", Georgia, serif; color: var(--fg); max-width: 660px; margin: 20px auto 120px; padding: 0 20px; }
        .kicker { font: 600 12px sans-serif; letter-spacing: .08em; text-transform: uppercase; color: var(--mute); }
        h1.title { font-size: 28px; line-height: 1.18; margin: 8px 0 8px; }
        .byline { font: 14px sans-serif; color: var(--mute); margin-bottom: 22px; padding-bottom: 16px; border-bottom: 1px solid var(--line); }
        h1, h2, h3 { line-height: 1.25; } h2 { font-size: 22px; margin-top: 1.5em; } h3 { font-size: 19px; }
        a { color: var(--accent); text-decoration: none; }
        img, video, figure, iframe { max-width: 100%; height: auto; border-radius: 8px; } figure { margin: 1.2em 0; }
        figcaption { font: 13px/1.4 sans-serif; color: var(--mute); margin-top: 6px; }
        blockquote { margin: 1.2em 0; padding-left: 16px; border-left: 3px solid var(--line); color: var(--mute); font-style: italic; }
        pre, code { font: 14px monospace; } pre { overflow-x: auto; padding: 12px; border: 1px solid var(--line); border-radius: 8px; }
        table { border-collapse: collapse; font-size: 15px; display: block; overflow-x: auto; } td, th { border: 1px solid var(--line); padding: 6px 8px; }
        mark.smartaf { background: var(--mark); color: inherit; border-radius: 2px; }
        </style></head><body>
        <div class="kicker">${escape(host)}</div>
        <h1 class="title">${escape(title)}</h1>
        <div class="byline">${escape(byline ?: "")}</div>
        <article id="smartaf-article">$body</article>
        </body></html>
        """.trimIndent()
    }
}
