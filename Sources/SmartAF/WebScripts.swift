import Foundation

/// The scripts injected into pages
enum Scripts {
    /// Readability on the open page; also returns the article as paragraph blocks for the native reader
    static let readability = "(function(){" + ReadabilityJS.source + """

    ;try{
      var a = new Readability(document.cloneNode(true)).parse();
      if (!a) return null;
      var d = document.createElement('div'); d.innerHTML = a.content || '';
      var sel = 'h1,h2,h3,h4,p,li,blockquote,pre,figcaption';
      var blocks = [];
      d.querySelectorAll(sel).forEach(function(el){
        if (el.querySelector(sel)) return;               // only the innermost blocks
        var k = el.tagName.toLowerCase();
        if (el.closest('blockquote')) k = 'blockquote';
        var x = (el.textContent || '').replace(/\\s+/g, ' ').trim();
        if (x) blocks.push({k: k, x: x});
      });
      var im = d.querySelector('img'); var og = document.querySelector('meta[property="og:image"]');
      var img = (im && (im.getAttribute('src') || '')) || (og && og.content) || '';
      try { if (img) img = new URL(img, location.href).href; } catch(e) { img = ''; }
      return JSON.stringify({title: a.title || '', html: a.content || '', text: a.textContent || '', byline: a.byline || '', blocks: blocks, image: img});
    } catch(e) { return null; }
    })()
    """

    static func jsonArray(_ list: [String]) -> String {
        (try? String(data: JSONSerialization.data(withJSONObject: list), encoding: .utf8)) ?? "[]"
    }

    /// In the reader page: reports the selection, and marks saved quotes
    static let readerSelection = """
    document.addEventListener('mouseup', function(){ setTimeout(function(){
      var s = String(window.getSelection() || '').trim();
      try { window.webkit.messageHandlers.reader.postMessage(s); } catch(e) {}
    }, 10); });
    document.addEventListener('keyup', function(){ var s = String(window.getSelection() || '').trim(); try { window.webkit.messageHandlers.reader.postMessage(s); } catch(e) {} });
    function smartafMark(quotes){
      var sel = window.getSelection();
      document.designMode = 'on';
      quotes.forEach(function(q){
        sel.removeAllRanges();
        var r = document.createRange(); r.setStart(document.body, 0); r.collapse(true); sel.addRange(r);
        if (window.find(q, false, false, false, false, false, false)) { document.execCommand('hiliteColor', false, 'rgba(255,214,0,.45)'); }
      });
      sel.removeAllRanges();
      document.designMode = 'off';
    }
    """

    static func json(_ map: [String: [String]]) -> String {
        (try? String(data: JSONSerialization.data(withJSONObject: map), encoding: .utf8)) ?? "{}"
    }

    /// Hides your selectors on their site at document start; re-adds the style if a single-page app removes it
    static func hiddenStyle(_ map: [String: [String]]) -> String {
        """
        (function(){
          var map = \(json(map));
          function site(){ return location.hostname.toLowerCase().replace(/^www\\./,''); }
          function css(){ return (map[site()]||[]).filter(function(s){return s.indexOf('{')<0&&s.indexOf('}')<0;}).map(function(s){return s+'{display:none !important;}';}).join('\\n'); }
          function apply(){
            var el=document.getElementById('smartaf-hidden');
            if(!el){ el=document.createElement('style'); el.id='smartaf-hidden'; (document.head||document.documentElement).appendChild(el); }
            var c=css(); if(el.textContent!==c) el.textContent=c;
          }
          window.__smartafSetHidden=function(m){ map=m||{}; apply(); };
          apply();
          var obs=new MutationObserver(function(){ if(!document.getElementById('smartaf-hidden')) apply(); });
          obs.observe(document.documentElement,{childList:true});
          document.addEventListener('DOMContentLoaded',function(){ apply(); if(document.head) obs.observe(document.head,{childList:true}); });
        })();
        """
    }

    /// Pick mode: outline under the mouse, click hides (with a short fade) and reports a stable selector, Esc ends
    static let pick = """
    (function(){
      if(window.__smartafPick) return;
      var st=document.createElement('style'); st.id='smartaf-pick-style';
      st.textContent='.smartaf-pick-hover{outline:3px solid #ff9500 !important;outline-offset:-2px !important;cursor:crosshair !important;background-color:rgba(255,149,0,.12) !important}';
      document.documentElement.appendChild(st);
      var cur=null;
      function skip(el){ if(!el||el.nodeType!==1) return true; var t=el.tagName; return el===document.documentElement||el===document.body||t==='MAIN'||t==='ARTICLE'||el.id==='smartaf-hidden'; }
      function unique(s){ try{ return document.querySelectorAll(s).length===1; }catch(e){ return false; } }
      function esc(s){ return CSS.escape(s); }
      function selector(el){
        if(el.id && !/^\\d/.test(el.id) && unique('#'+esc(el.id))) return '#'+esc(el.id);
        var cls=[].slice.call(el.classList).filter(function(c){ return c!=='smartaf-pick-hover' && c.length<40 && !/\\d{3,}/.test(c); });
        if(cls.length){ var s=el.tagName.toLowerCase()+cls.map(function(c){return '.'+esc(c);}).join(''); if(unique(s)) return s; }
        var parts=[], node=el, anchored=false;
        while(node && node.nodeType===1 && node!==document.body && node!==document.documentElement){
          if(node!==el && node.id && !/^\\d/.test(node.id) && unique('#'+esc(node.id))){ parts.unshift('#'+esc(node.id)); anchored=true; break; }
          var p=node.tagName.toLowerCase(), parent=node.parentElement;
          if(parent){ var same=[].filter.call(parent.children,function(c){return c.tagName===node.tagName;}); if(same.length>1) p+=':nth-of-type('+(same.indexOf(node)+1)+')'; }
          parts.unshift(p); node=parent;
        }
        if(!anchored) parts.unshift('body');
        return parts.join(' > ');
      }
      function over(e){ var el=e.target; if(skip(el)) return; if(cur) cur.classList.remove('smartaf-pick-hover'); cur=el; el.classList.add('smartaf-pick-hover'); }
      function block(e){ e.preventDefault(); e.stopPropagation(); }
      function click(e){
        e.preventDefault(); e.stopPropagation(); if(e.stopImmediatePropagation) e.stopImmediatePropagation();
        var el=cur||e.target; if(skip(el)) return;
        el.classList.remove('smartaf-pick-hover');
        var s=selector(el);
        el.style.transition='opacity .25s'; el.style.opacity='0';
        setTimeout(function(){ el.style.setProperty('display','none','important'); },260);
        cur=null;
        window.webkit.messageHandlers.smartaf.postMessage({type:'hide',selector:s,host:location.hostname});
      }
      function key(e){ if(e.key==='Escape'){ stop(); window.webkit.messageHandlers.smartaf.postMessage({type:'pickEnded'}); } }
      function stop(){
        document.removeEventListener('mouseover',over,true); document.removeEventListener('click',click,true);
        document.removeEventListener('mousedown',block,true); document.removeEventListener('keydown',key,true);
        if(cur) cur.classList.remove('smartaf-pick-hover'); st.remove(); window.__smartafPick=null;
      }
      document.addEventListener('mouseover',over,true); document.addEventListener('click',click,true);
      document.addEventListener('mousedown',block,true); document.addEventListener('keydown',key,true);
      window.__smartafPick={stop:stop};
    })();
    """

    /// Runs inside the YouTube player frame: reads the caption file the player downloads, reports the playback time,
    /// and seeks when the app asks.
    /// Runs inside the YouTube player frame: reads the caption file the player downloads, reports the playback time,
    /// seeks when the app asks – and loads a caption track itself (preferred language, auto-captions allowed) with the
    /// on-video subtitles hidden, so the transcript appears without switching subtitles on.
    static func videoHook(lang: String) -> String {
        """
        (function(){
          if(location.hostname.indexOf('youtube')<0) return;
          var PREF = ['\(lang)', 'de', 'en'];
          function send(m){ try{ window.webkit.messageHandlers.smartafVideo.postMessage(m); }catch(e){} }
          function check(u,t){ if(u && String(u).indexOf('timedtext')>=0 && t && t.length>20) send({type:'captions',body:t,lang:(String(u).match(/[?&]lang=([^&]+)/)||[])[1]||''}); }
          var of=window.fetch;
          if(of){ window.fetch=function(i,o){ var u=(typeof i==='string')?i:(i&&i.url); return of.apply(this,arguments).then(function(r){ try{ if(u&&String(u).indexOf('timedtext')>=0) r.clone().text().then(function(t){check(u,t);}); }catch(e){} return r; }); }; }
          var oo=XMLHttpRequest.prototype.open; XMLHttpRequest.prototype.open=function(m,u){ this.__smartafURL=u; return oo.apply(this,arguments); };
          var os=XMLHttpRequest.prototype.send; XMLHttpRequest.prototype.send=function(){ var x=this; x.addEventListener('load',function(){ try{ if(x.responseType===''||x.responseType==='text') check(x.__smartafURL,x.responseText); }catch(e){} }); return os.apply(this,arguments); };

          // hide the on-video subtitles unless you switch them on yourself (CC button)
          var hide=document.createElement('style'); hide.textContent='.ytp-caption-window-container{display:none !important}';
          var shown=false;
          function applyHide(){ if(!shown && !hide.isConnected) (document.head||document.documentElement).appendChild(hide); if(shown && hide.isConnected) hide.remove(); }
          document.addEventListener('click',function(e){ if(e.target.closest && e.target.closest('.ytp-subtitles-button')){ shown=!shown; applyHide(); } },true);

          var tried=false, reported=false;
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
            applyHide();
            return true;
          }
          var tries=0;
          var timer=setInterval(function(){
            tries++;
            if(load()){ clearInterval(timer); }
            else if(tries>40){ clearInterval(timer); if(!reported) send({type:'tracks', list:[]}); }
          },500);

          setInterval(function(){ var v=document.querySelector('video'); if(v) send({type:'time',t:v.currentTime,paused:v.paused,d:v.duration||0}); },1000);
          window.addEventListener('message',function(e){
            var d=e.data; if(!d) return;
            if(d.smartafSeek!==undefined){ var v=document.querySelector('video'); if(v){ v.currentTime=d.smartafSeek; v.play(); } }
            if(d.smartafTrack){ load(d.smartafTrack); }
          });
        })();
        """
    }
}
