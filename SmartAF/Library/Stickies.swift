import Foundation

/// Haftnotizen direkt auf einer Seite (Lesemodus und Webseite). Die Zettel liegen im Dokument,
/// scrollen mit, lassen sich verschieben, bearbeiten und alle zusammen ein- und ausblenden.
enum Stickies {
    struct Item: Encodable {
        let id: String
        let text: String
        let y: Double
        let color: String
    }

    /// Aktuelle Position der Fenstermitte als Anteil der Seitenhöhe
    static let centerScript = "(function(){ var h=Math.max(document.documentElement.scrollHeight,1); return Math.min(0.98,(window.scrollY+window.innerHeight*0.35)/h); })()"

    static func renderScript(_ items: [Item], visible: Bool, focus: String? = nil) -> String {
        let json = (try? String(data: JSONEncoder().encode(items), encoding: .utf8)) ?? "[]"
        return "window.smartafStickies ? window.smartafStickies.render(\(json), \(visible), \(focus.map { "'\($0)'" } ?? "null")) : -1;"
    }

    static let script = """
    window.smartafStickies = window.smartafStickies || (function(){
      var css = document.createElement('style');
      css.textContent = '.smartaf-sticky{position:absolute;right:28px;width:230px;min-height:90px;z-index:2147483600;border-radius:6px;box-shadow:0 6px 18px rgba(0,0,0,.18),0 1px 3px rgba(0,0,0,.12);font:14px/1.4 -apple-system,system-ui,sans-serif;color:#2b2b2b;transform:rotate(-0.6deg)}'
        + '.smartaf-sticky header{height:22px;cursor:grab;display:flex;justify-content:flex-end;align-items:center;padding:0 6px;opacity:.55}'
        + '.smartaf-sticky header:active{cursor:grabbing}'
        + '.smartaf-sticky header button{border:0;background:none;font-size:14px;cursor:pointer;color:#333;padding:0 2px}'
        + '.smartaf-sticky div[contenteditable]{padding:0 12px 12px;outline:none;min-height:60px;white-space:pre-wrap}'
        + '.smartaf-sticky div[contenteditable]:empty:before{content:"Notiz …";opacity:.45}'
        + '.smartaf-hidden .smartaf-sticky{display:none}';
      (document.head||document.documentElement).appendChild(css);
      function post(m){ try{ window.webkit.messageHandlers.smartafSticky.postMessage(m); }catch(e){} }
      function docH(){ return Math.max(document.documentElement.scrollHeight,1); }
      var timers = {};
      function make(n){
        var el = document.createElement('div'); el.className='smartaf-sticky'; el.dataset.id=n.id;
        el.style.background='#'+n.color; el.style.top=(n.y*docH())+'px';
        var head = document.createElement('header');
        var del = document.createElement('button'); del.textContent='×'; del.title='Haftnotiz löschen';
        del.onclick=function(e){ e.stopPropagation(); el.remove(); post({id:n.id, del:true}); };
        head.appendChild(del);
        var body = document.createElement('div'); body.contentEditable='true'; body.textContent=n.text;
        body.addEventListener('input', function(){ clearTimeout(timers[n.id]); timers[n.id]=setTimeout(function(){ post({id:n.id, text:body.innerText}); }, 400); });
        head.addEventListener('mousedown', function(e){
          if(e.target===del) return;
          e.preventDefault();
          var startY=e.pageY, top=parseFloat(el.style.top)||0;
          function mv(ev){ el.style.top=Math.max(0, top+ev.pageY-startY)+'px'; }
          function up(){ document.removeEventListener('mousemove',mv,true); document.removeEventListener('mouseup',up,true);
            post({id:n.id, y:(parseFloat(el.style.top)||0)/docH()}); }
          document.addEventListener('mousemove',mv,true); document.addEventListener('mouseup',up,true);
        });
        el.appendChild(head); el.appendChild(body);
        return el;
      }
      return {
        render: function(list, visible, focus){
          document.querySelectorAll('.smartaf-sticky').forEach(function(e){ e.remove(); });
          var root = document.documentElement;   // absolut zum Dokumentanfang, scrollt mit
          list.forEach(function(n){ root.appendChild(make(n)); });
          document.documentElement.classList.toggle('smartaf-hidden', !visible);
          if (focus) { var f=document.querySelector('.smartaf-sticky[data-id="'+focus+'"] div[contenteditable]'); if (f) { f.focus(); } }
          return document.querySelectorAll('.smartaf-sticky').length;
        }
      };
    })();
    """
}
