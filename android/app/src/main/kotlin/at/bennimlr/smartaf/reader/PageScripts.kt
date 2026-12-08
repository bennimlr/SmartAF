package at.bennimlr.smartaf.reader

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** Markierungen und Haftnotizen in der Seite (wie am Mac `ReaderWebView.markScript` und `Stickies.script`). */
object PageScripts {
    /** Auswahl als <mark> einfärben; gespeicherte Zitate beim Öffnen wieder finden und markieren */
    const val MARK = """
    window.smartaf = window.smartaf || (function(){
      function textNodes(range){
        var root = range.commonAncestorContainer;
        if (root.nodeType === 3) return [root];
        var out = [], w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null);
        while (w.nextNode()) { if (range.intersectsNode(w.currentNode) && w.currentNode.nodeValue.trim().length) out.push(w.currentNode); }
        return out;
      }
      function wrap(range){
        textNodes(range).forEach(function(n){
          var s = (n === range.startContainer) ? range.startOffset : 0;
          var e = (n === range.endContainer) ? range.endOffset : n.nodeValue.length;
          if (e <= s) return;
          var r = document.createRange(); r.setStart(n, s); r.setEnd(n, e);
          var m = document.createElement('mark'); m.className = 'smartaf';
          try { r.surroundContents(m); } catch(err) {}
        });
      }
      return {
        markSelection: function(){
          var s = window.getSelection(); if (!s || s.rangeCount === 0 || s.isCollapsed) return '';
          var text = s.toString(); wrap(s.getRangeAt(0)); s.removeAllRanges(); return text;
        },
        mark: function(quote){
          var y = window.scrollY;
          var parts = quote.split(/\n+/).map(function(p){ return p.trim(); }).filter(function(p){ return p.length > 0; });
          parts.forEach(function(p){
            window.getSelection().removeAllRanges();
            if (window.find && window.find(p, false, false, false, false, false, false)) { wrap(window.getSelection().getRangeAt(0)); }
          });
          window.getSelection().removeAllRanges(); window.scrollTo(0, y);
        }
      };
    })(); 0;
    """

    /** Aktuelle Position etwas oberhalb der Bildschirmmitte als Anteil der Seitenhöhe */
    const val CENTER = "(function(){ var h=Math.max(document.documentElement.scrollHeight,1); return String(Math.min(0.98,(window.scrollY+window.innerHeight*0.35)/h)); })()"

    data class Sticky(val id: String, val text: String, val y: Double, val color: String)

    fun render(items: List<Sticky>, visible: Boolean, focus: String?): String {
        val json = JsonArray(items.map { buildJsonObject { put("id", it.id); put("text", it.text); put("y", it.y); put("color", it.color) } })
        val f = focus?.let { JsonPrimitive(it).toString() } ?: "null"
        return "window.smartafStickies ? window.smartafStickies.render($json, $visible, $f) : -1;"
    }

    /** Zettel liegen im Dokument, scrollen mit, lassen sich am Kopf ziehen, bearbeiten und löschen. */
    const val STICKIES = """
    window.smartafStickies = window.smartafStickies || (function(){
      var css = document.createElement('style');
      css.textContent = '.smartaf-sticky{position:absolute;right:10px;width:200px;min-height:80px;z-index:2147483600;border-radius:6px;box-shadow:0 6px 18px rgba(0,0,0,.18),0 1px 3px rgba(0,0,0,.12);font:15px/1.4 sans-serif;color:#2b2b2b;transform:rotate(-0.6deg)}'
        + '.smartaf-sticky header{height:28px;display:flex;justify-content:flex-end;align-items:center;padding:0 6px;opacity:.6;touch-action:none}'
        + '.smartaf-sticky header button{border:0;background:none;font-size:20px;color:#333;padding:0 4px}'
        + '.smartaf-sticky div[contenteditable]{padding:0 12px 12px;outline:none;min-height:50px;white-space:pre-wrap}'
        + '.smartaf-sticky div[contenteditable]:empty:before{content:"Notiz …";opacity:.45}'
        + '.smartaf-hidden .smartaf-sticky{display:none}';
      (document.head||document.documentElement).appendChild(css);
      function post(m){ try{ SmartAFReader.sticky(JSON.stringify(m)); }catch(e){} }
      function docH(){ return Math.max(document.documentElement.scrollHeight,1); }
      var timers = {};
      function make(n){
        var el = document.createElement('div'); el.className='smartaf-sticky'; el.dataset.id=n.id;
        el.style.background='#'+n.color; el.style.top=(n.y*docH())+'px';
        var head = document.createElement('header');
        var del = document.createElement('button'); del.textContent='×';
        del.onclick=function(e){ e.stopPropagation(); el.remove(); post({id:n.id, del:true}); };
        head.appendChild(del);
        var body = document.createElement('div'); body.contentEditable='true'; body.textContent=n.text;
        body.addEventListener('input', function(){ clearTimeout(timers[n.id]); timers[n.id]=setTimeout(function(){ post({id:n.id, text:body.innerText}); }, 400); });
        head.addEventListener('pointerdown', function(e){
          if(e.target===del) return;
          e.preventDefault(); head.setPointerCapture(e.pointerId);
          var startY=e.pageY, top=parseFloat(el.style.top)||0;
          function mv(ev){ el.style.top=Math.max(0, top+ev.pageY-startY)+'px'; }
          function up(){ head.removeEventListener('pointermove',mv); head.removeEventListener('pointerup',up);
            post({id:n.id, y:(parseFloat(el.style.top)||0)/docH()}); }
          head.addEventListener('pointermove',mv); head.addEventListener('pointerup',up);
        });
        el.appendChild(head); el.appendChild(body);
        return el;
      }
      return {
        render: function(list, visible, focus){
          document.querySelectorAll('.smartaf-sticky').forEach(function(e){ e.remove(); });
          list.forEach(function(n){ document.documentElement.appendChild(make(n)); });
          document.documentElement.classList.toggle('smartaf-hidden', !visible);
          if (focus) { var f=document.querySelector('.smartaf-sticky[data-id="'+focus+'"] div[contenteditable]'); if (f) { f.focus(); f.scrollIntoView({block:'center'}); } }
          return document.querySelectorAll('.smartaf-sticky').length;
        }
      };
    })(); 0;
    """
}
