import Foundation

/// „Ablenkungen ausblenden“ wie in Safari: Elemente auf einer Website anklicken, sie verschwinden
/// und bleiben auf dieser Website auch beim nächsten Besuch weg.
enum Distractions {
    private static let key = "hiddenElements"

    static func host(_ url: URL?) -> String {
        var h = url?.host()?.lowercased() ?? ""
        if h.hasPrefix("www.") { h.removeFirst(4) }
        return h
    }

    static func rules(for host: String, defaults: UserDefaults = .standard) -> [String] {
        (defaults.dictionary(forKey: key) as? [String: [String]])?[host] ?? []
    }

    static func add(_ selector: String, host: String, defaults: UserDefaults = .standard) {
        guard !host.isEmpty, !selector.isEmpty else { return }
        var all = defaults.dictionary(forKey: key) as? [String: [String]] ?? [:]
        var list = all[host] ?? []
        if !list.contains(selector) { list.append(selector) }
        all[host] = list
        defaults.set(all, forKey: key)
    }

    static func clear(host: String, defaults: UserDefaults = .standard) {
        var all = defaults.dictionary(forKey: key) as? [String: [String]] ?? [:]
        all[host] = nil
        defaults.set(all, forKey: key)
    }

    /// Setzt (oder ersetzt) das Stylesheet mit den ausgeblendeten Elementen dieser Website.
    static func applyScript(_ selectors: [String]) -> String {
        let css = selectors.map { "\($0){display:none!important}" }.joined(separator: "\n")
        let lit = ArticleController.jsString(css)
        return """
        (function(){
          var s=document.getElementById('smartaf-hide');
          if(!s){ s=document.createElement('style'); s.id='smartaf-hide'; (document.head||document.documentElement).appendChild(s); }
          s.textContent=\(lit);
        })();
        """
    }

    /// Auswahlmodus: Element unter der Maus rot hinterlegen, Klick blendet es aus, Esc beendet.
    static let pickScript = """
    (function(){
      if(window.__smartafPick) return; window.__smartafPick=true;
      var box=document.createElement('div');
      box.style.cssText='position:fixed;pointer-events:none;z-index:2147483647;background:rgba(220,60,60,.22);outline:2px solid #d33;border-radius:3px;transition:all .06s;left:0;top:0;width:0;height:0';
      document.documentElement.appendChild(box);
      var cur=null;
      function ok(s){ return /^[A-Za-z][\\w-]*$/.test(s) && !/\\d{4,}/.test(s); }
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
      function move(e){
        var el=document.elementFromPoint(e.clientX,e.clientY);
        if(!el||el===box||el===document.body||el===document.documentElement) return;
        cur=el; var r=el.getBoundingClientRect();
        box.style.left=r.left+'px'; box.style.top=r.top+'px'; box.style.width=r.width+'px'; box.style.height=r.height+'px';
      }
      function post(m){ try{ window.webkit.messageHandlers.smartafHide.postMessage(m); }catch(e){} }
      function click(e){
        e.preventDefault(); e.stopPropagation();
        if(!cur) return;
        var s=sel(cur); cur.style.setProperty('display','none','important'); cur=null;
        box.style.width='0px'; box.style.height='0px';
        post({selector:s});
      }
      function stop(){
        document.removeEventListener('mousemove',move,true);
        document.removeEventListener('click',click,true);
        document.removeEventListener('keydown',key,true);
        box.remove(); window.__smartafPick=false; post({done:true});
      }
      function key(e){ if(e.key==='Escape'){ e.preventDefault(); stop(); } }
      window.__smartafStopPick=stop;
      document.addEventListener('mousemove',move,true);
      document.addEventListener('click',click,true);
      document.addEventListener('keydown',key,true);
    })();
    """

    static let stopScript = "window.__smartafStopPick && window.__smartafStopPick();"
}
