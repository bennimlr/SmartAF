import SwiftUI
import AppKit
import WebKit
import Observation
import SwiftData

/// YouTube-Video in der App (youtube-nocookie) mit den Untertiteln des Videos als mitlaufendes Transkript.
/// Das Transkript ist die Untertitelspur, die der Player selbst lädt. Hat ein Video keine, gibt es keins.
@MainActor @Observable
final class VideoController: NSObject, WKScriptMessageHandler {
    let webView: WKWebView
    var transcript: [TranscriptLine] = []
    var time: Double = 0
    var duration: Double = 0
    var paused = true
    /// Spuren des Videos (nil = noch unbekannt, [] = keine)
    var tracks: [Track]?
    var trackLang = ""
    var title = ""

    struct Track: Hashable { let code: String; let name: String; let auto: Bool }

    override init() {
        let config = WebSession.configuration()
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = true
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        config.userContentController.add(WeakScriptHandler(self), name: "smartafVideo")
    }

    func load(videoID: String, lang: String = "de", start: Int? = nil) {
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        ucc.addUserScript(WKUserScript(source: Self.hook(lang: lang), injectionTime: .atDocumentStart, forMainFrameOnly: false))
        let src = "https://www.youtube-nocookie.com/embed/\(videoID)?cc_lang_pref=\(lang)&hl=\(lang)&rel=0&playsinline=1" + (UserDefaults.standard.bool(forKey: "autoplayVideo") ? "&autoplay=1&mute=1" : "") + (start.map { "&start=\($0)" } ?? "")
        let html = """
        <!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style></head>
        <body><iframe id="p" src="\(src)" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe>
        <script>function smartafPost(m){document.getElementById('p').contentWindow.postMessage(m,'*');}</script></body></html>
        """
        webView.loadHTMLString(html, baseURL: URL(string: "https://smartaf.local/"))
    }

    func seek(_ seconds: Double) {
        webView.evaluateJavaScript("smartafPost({smartafSeek:\(seconds)})")
        time = seconds
    }

    func selectTrack(_ code: String) {
        trackLang = code
        transcript = []
        webView.evaluateJavaScript("smartafPost({smartafTrack:'\(code)'})")
    }

    /// WebKit ruft das immer auf dem Hauptthread auf; WKScriptMessage ist dort isoliert.
    nonisolated func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { self.receive(message.body) }
    }

    private func receive(_ raw: Any) {
        guard let body = raw as? [String: Any], let type = body["type"] as? String else { return }
        let t = (body["t"] as? NSNumber)?.doubleValue
        let paused = body["paused"] as? Bool
        let d = (body["d"] as? NSNumber)?.doubleValue
        let captions = body["body"] as? String
        let capLang = body["lang"] as? String ?? ""
        let title = body["title"] as? String
        let list = (body["list"] as? [[String: Any]])?.map { Track(code: $0["code"] as? String ?? "", name: $0["name"] as? String ?? "", auto: $0["auto"] as? Bool ?? false) }
        switch type {
        case "time":
            if let t { self.time = t }
            if let paused { self.paused = paused }
            if let d, d.isFinite, d > 0 { self.duration = d }
            if let title, !title.isEmpty { self.title = title }
        case "captions":
            guard let captions, self.transcript.isEmpty || (!capLang.isEmpty && capLang != self.trackLang) else { return }
            let lines = Transcript.parse(Data(captions.utf8))
            if !lines.isEmpty {
                self.transcript = lines
                if !capLang.isEmpty { self.trackLang = capLang }
            }
        case "tracks":
            self.tracks = list ?? []
        default: break
        }
    }

    /// Läuft im YouTube-Frame: fängt die Untertitel ab, die der Player lädt, und meldet die Zeit.
    static func hook(lang: String) -> String {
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
          var hide=document.createElement('style'); hide.textContent='.ytp-caption-window-container{display:none !important}';
          var shown=false;
          function applyHide(){ if(!shown && !hide.isConnected) (document.head||document.documentElement).appendChild(hide); if(shown && hide.isConnected) hide.remove(); }
          document.addEventListener('click',function(e){ if(e.target.closest && e.target.closest('.ytp-subtitles-button')){ shown=!shown; applyHide(); } },true);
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
            applyHide();
            return true;
          }
          var tries=0;
          // Der eingebettete Player kennt seine Untertitel oft erst, wenn das Video läuft.
          // Also weiter versuchen und „keine“ erst melden, wenn es schon eine Weile gelaufen ist.
          var saidNone=false;
          var timer=setInterval(function(){
            tries++;
            if(load()){ clearInterval(timer); return; }
            var v=document.querySelector('video');
            if(!saidNone && !reported && v && v.currentTime>8){ saidNone=true; send({type:'tracks', list:[]}); }
            if(tries>3600) clearInterval(timer);
          },500);
          setInterval(function(){ var v=document.querySelector('video'); var tt=(document.querySelector('.ytp-title-link')||{}).textContent||''; if(v) send({type:'time',t:v.currentTime,paused:v.paused,d:v.duration||0,title:tt}); },1000);
          window.addEventListener('message',function(e){
            var d=e.data; if(!d) return;
            if(d.smartafSeek!==undefined){ var v=document.querySelector('video'); if(v){ v.currentTime=d.smartafSeek; v.play(); } }
            if(d.smartafTrack){ load(d.smartafTrack); }
          });
        })();
        """
    }
}

/// WKUserContentController hält seinen Handler stark; das hier verhindert einen Kreis.
final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { target = t }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { target?.userContentController(c, didReceive: m) }
}

/// Legt den Player genau einmal an (siehe ArticleReaderView)
struct VideoReaderView: View {
    let target: ReaderTarget
    @State private var video: VideoController?

    var body: some View {
        Group {
            if let video { VideoReaderContent(target: target, video: video) } else { Theme.bg }
        }
        .onAppear { if video == nil { video = VideoController() } }
    }
}

struct VideoReaderContent: View {
    let target: ReaderTarget
    let video: VideoController
    @Environment(\.modelContext) private var context
    @Query private var highlights: [Highlight]

    init(target: ReaderTarget, video: VideoController) {
        self.target = target
        self.video = video
        let s = target.url.absoluteString
        _highlights = Query(filter: #Predicate<Highlight> { $0.url == s })
    }

    var body: some View {
        VStack(spacing: 0) {
            ReaderToolbar(target: target) {
                if let tracks = video.tracks, tracks.count > 1 {
                    Menu("Sprache: \(video.trackLang.isEmpty ? "–" : video.trackLang)") {
                        ForEach(tracks, id: \.self) { t in Button(t.name + (t.auto ? " (automatisch)" : "")) { video.selectTrack(t.code) } }
                    }
                    .menuStyle(.borderlessButton).fixedSize()
                }
            }
            GeometryReader { geo in
                VStack(spacing: 0) {
                    WebViewHost(webView: video.webView)
                        .frame(height: min(geo.size.height * 0.58, geo.size.width * 9 / 16))
                        .frame(maxWidth: .infinity)
                        .background(.black)
                    TranscriptList(lines: video.transcript, time: video.time, title: video.title.isEmpty ? target.title : video.title,
                                   emptyText: video.tracks == nil ? "Das Transkript erscheint, sobald das Video läuft." : (video.tracks == [] ? "Dieses Video hat keine Untertitel." : "Untertitel werden geladen …"),
                                   label: nil, marked: Set(highlights.compactMap(\.timestamp)),
                                   onMark: { line in
                                       var t = target; if t.title.isEmpty { t.title = video.title }
                                       Library(context: context).highlight(t, quote: line.text, timestamp: line.start)
                                   }) { video.seek($0) }
                }
            }
        }
        .task(id: target.url) {
            // Dort weitermachen, wo du aufgehört hast
            let e = History.shared.entry(target.url)
            let start = e.flatMap { ($0.done || ($0.position ?? 0) < 10) ? nil : Int($0.position! - 3) }
            if let id = Transcript.youtubeID(target.url.absoluteString) { video.load(videoID: id, start: start) }
        }
        .onChange(of: Int(video.time)) { _, t in
            if video.duration > 0, t > 0 { History.shared.progress(target.url, kind: .video, fraction: video.time / video.duration, position: video.time) }
        }
    }
}

/// Mitlaufendes, durchsuchbares Transkript. Klick auf eine Zeile springt an die Stelle.
struct TranscriptList: View {
    let lines: [TranscriptLine]
    let time: Double
    let title: String
    let emptyText: String
    /// z. B. „Automatische Abschrift (Apple, auf diesem Mac)“
    let label: String?
    var marked: Set<Double> = []
    var onMark: ((TranscriptLine) -> Void)?
    let seek: (Double) -> Void
    @State private var query = ""
    @State private var follow = true

    var body: some View {
        let current = Transcript.current(lines, at: time)
        let shown = Transcript.search(lines, query)
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(Theme.serif(24, weight: .bold)).lineLimit(2)
            if let label { Text(label).font(Theme.sans(11.5, weight: .medium)).foregroundStyle(Theme.amber) }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.mute)
                TextField("Im Transkript suchen", text: $query).textFieldStyle(.plain)
                if !query.isEmpty { Text("\(shown.count) Treffer").font(Theme.sans(11.5)).foregroundStyle(Theme.mute) }
                Toggle("Mitlaufen", isOn: $follow).toggleStyle(.checkbox).font(Theme.sans(12))
            }
            .padding(8).hairline(8)
            if lines.isEmpty {
                Text(emptyText).font(Theme.sans(13)).foregroundStyle(Theme.mute).padding(.top, 8)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(shown) { line in
                                let isCurrent = lines.firstIndex(of: line) == current
                                Button { seek(line.start) } label: {
                                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                                        Text(Transcript.clock(line.start)).font(Theme.mono(11)).foregroundStyle(Theme.faint).frame(width: 52, alignment: .trailing)
                                        Text(line.text).font(Theme.serif(17)).foregroundStyle(isCurrent ? Theme.fg : Theme.fg.opacity(0.8))
                                            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .padding(.vertical, 5).padding(.horizontal, 6)
                                    .background(marked.contains(line.start) ? Theme.amberSoft : (isCurrent ? Theme.accentSoft : .clear), in: RoundedRectangle(cornerRadius: 6))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    if let onMark { Button("Markieren") { onMark(line) } }
                                    Button("Text kopieren") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(line.text, forType: .string) }
                                }
                                .id(line.id)
                            }
                        }
                    }
                    .onChange(of: current) { _, c in
                        guard follow, query.isEmpty, let c, lines.indices.contains(c) else { return }
                        withAnimation(Motion.fade) { proxy.scrollTo(lines[c].id, anchor: .center) }
                    }
                }
            }
        }
        .frame(maxWidth: Theme.readingWidth + 120)
        .padding(.horizontal, 28).padding(.top, 18)
        .frame(maxWidth: .infinity)
    }
}
