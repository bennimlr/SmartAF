import SwiftUI
import SwiftData
import WebKit
import Observation

/// Lädt eine Webseite in der App und zeigt den Artikeltext im Lesemodus (Mozilla Readability).
/// Klappt das nicht, bleibt die Originalseite sichtbar. Nie ein externes Fenster.
@MainActor @Observable
final class ArticleController: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    enum Mode { case reader, web }
    enum State: Equatable { case loading, ready, failed(String) }

    let webView: ReaderWebView
    /// Text ist ausgewählt (für den Markieren-Knopf)
    private(set) var hasSelection = false
    /// Gespeicherte Markierungen, die nach dem Rendern wieder angezeigt werden
    var savedQuotes: () -> [String] = { [] }
    private(set) var mode: Mode = .reader
    private(set) var state: State = .loading
    private(set) var title = ""
    private(set) var byline: String?
    private(set) var readerAvailable = false
    /// Wenn die Seite in Wahrheit ein PDF ist
    var onPDF: ((URL) -> Void)?
    /// Link im Text angeklickt
    var onLink: ((URL) -> Void)?

    private var url: URL
    private var extracted: (title: String, html: String)?

    nonisolated static let readability: String = {
        guard let u = Bundle.main.url(forResource: "Readability", withExtension: "js"),
              let s = try? String(contentsOf: u, encoding: .utf8) else { return "" }
        return s
    }()

    init(url: URL) {
        self.url = url
        let config = WebSession.configuration()
        webView = ReaderWebView(frame: .zero, configuration: config)
        webView.customUserAgent = WebSession.userAgent
        super.init()
        config.userContentController.add(WeakScriptHandler(self), name: "smartafSel")
        config.userContentController.add(WeakScriptHandler(self), name: "smartafHide")
        config.userContentController.add(WeakScriptHandler(self), name: "smartafSticky")
        config.userContentController.add(WeakScriptHandler(self), name: "smartafProgress")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
    }

    /// Beim Schließen: alle Rückrufe lösen. Sie halten die Ansicht und damit diesen Controller fest
    /// (Controller → WebView → Rückruf → Ansicht → Controller); ohne das blieb jede geschlossene Seite
    /// samt WebKit-Prozess im Speicher.
    func teardown() {
        webView.stopLoading()
        webView.onMarkRequest = nil
        webView.onGlossaryRequest = nil
        savedQuotes = { [] }
        stickies = { [] }
        onPDF = nil
        onLink = nil
        onSticky = nil
        onProgress = nil
        let ucc = webView.configuration.userContentController
        ucc.removeAllScriptMessageHandlers()
        ucc.removeAllUserScripts()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.loadHTMLString("", baseURL: nil)
    }

    /// Erste Seite der Webseiten-Ansicht; davor wird nicht zurückgeblättert
    private var webStartItem: WKBackForwardListItem?

    /// Auf der Webseite eine Seite zurück, falls man darin weitergeklickt hat
    func goBackInPage() -> Bool {
        guard mode == .web, let start = webStartItem, let current = webView.backForwardList.currentItem,
              current != start, webView.canGoBack else { return false }
        webView.goBack()
        return true
    }

    func show(_ m: Mode) {
        guard m != mode else { return }
        // Wahl für diese Website merken
        ViewPreference.set(web: m == .web, for: url)
        UsageLog.shared.action(m == .web ? "Leser: Originalseite" : "Leser: Leseansicht")
        mode = m
        webStartItem = nil
        switch m {
        case .web:
            webView.load(URLRequest(url: url))
        case .reader:
            if let e = extracted { render(e) } else { state = .loading; webView.load(URLRequest(url: url)) }
        }
    }

    // MARK: Navigation

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        // Im Lesemodus: Klick auf einen Link öffnet ihn als neues Lesestück in der App
        if mode == .reader, extracted != nil, action.navigationType == .linkActivated, let target = action.request.url {
            onLink?(target)
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if response.isForMainFrame, response.response.mimeType == "application/pdf", let u = response.response.url {
            onPDF?(u)
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if mode == .web {
            if webStartItem == nil { webStartItem = webView.backForwardList.currentItem }
            applyHidden()
            Task { await renderStickies() }
            state = .ready; title = webView.title ?? title; return
        }
        if extracted != nil {   // gerenderter Lesemodus fertig
            state = .ready
            Task { await installMarks() }
            return
        }
        Task { await extract() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { fail(error) }

    private func fail(_ error: Error) {
        if (error as NSError).code == NSURLErrorCancelled || (error as NSError).code == 102 { return }  // abgebrochen / PDF umgeleitet
        state = .failed(error.localizedDescription)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // Anmeldefenster als Blatt in der App, sonst den Link hier laden. Nie ein externes Fenster.
        if let popup = WebSession.popup(configuration: configuration, action: action, features: windowFeatures) { return popup }
        if action.targetFrame == nil { webView.load(action.request) }
        return nil
    }

    // MARK: Markieren

    /// WebKit ruft das immer auf dem Hauptthread auf; WKScriptMessage ist dort isoliert.
    nonisolated func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { self.receive(name: message.name, body: message.body) }
    }

    private func receive(name: String, body: Any) {
        switch name {
        case "smartafProgress":
            let f = (body as? NSNumber)?.doubleValue ?? 0
            let onPage = mode == .reader || webView.backForwardList.currentItem == webStartItem
            if onPage { onProgress?(f) }
        case "smartafSticky":
            let dict = body as? [String: Any] ?? [:]
            guard let id = dict["id"] as? String else { return }
            onSticky?(id, dict["text"] as? String, (dict["y"] as? NSNumber)?.doubleValue, dict["del"] as? Bool ?? false)
        case "smartafHide":
            let dict = body as? [String: Any]
            if let selector = dict?["selector"] as? String {
                Distractions.add(selector, host: Distractions.host(webView.url)); hiddenCount += 1
            }
            if dict?["done"] as? Bool ?? false { picking = false }
        default:
            let on = body as? Bool ?? false
            hasSelection = on
            webView.hasSelection = on
        }
    }

    // MARK: Ablenkungen ausblenden

    /// Auswahlmodus aktiv: Klicks blenden Elemente aus
    private(set) var picking = false
    /// Auf dieser Website ausgeblendete Elemente
    private(set) var hiddenCount = 0

    func startPicking() {
        UsageLog.shared.action("Leser: Störendes ausblenden")
        guard mode == .web else { return }
        picking = true
        webView.evaluateJavaScript(Distractions.pickScript)
    }

    func stopPicking() {
        picking = false
        webView.evaluateJavaScript(Distractions.stopScript)
    }

    func showHiddenAgain() {
        Distractions.clear(host: Distractions.host(webView.url))
        hiddenCount = 0
        webView.evaluateJavaScript(Distractions.applyScript([]))
    }

    private func applyHidden() {
        let rules = Distractions.rules(for: Distractions.host(webView.url))
        hiddenCount = rules.count
        guard !rules.isEmpty else { return }
        webView.evaluateJavaScript(Distractions.applyScript(rules))
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        picking = false
        if mode == .web { applyHidden() }
        // Im Lesemodus Haftnotizen gleich zeigen, nicht erst wenn alle Bilder geladen sind
        if mode == .reader, extracted != nil {
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                await renderStickies()
            }
        }
    }

    private func installMarks() async {
        _ = try? await webView.evaluateJavaScript(ReaderWebView.markScript)
        for q in savedQuotes() {
            let js = "window.smartaf.mark(\(Self.jsString(q)))"
            _ = try? await webView.evaluateJavaScript(js)
        }
        await renderStickies()
    }

    // MARK: Haftnotizen

    /// Haftnotizen dieser Seite (vom View gesetzt)
    var stickies: () -> [Stickies.Item] = { [] }
    var stickiesVisible = true
    /// Änderung an einem Zettel: id, neuer Text, neue Position, gelöscht
    var onSticky: ((String, String?, Double?, Bool) -> Void)?

    /// Wie weit gelesen (0 … 1), vom View in den Verlauf geschrieben
    var onProgress: ((Double) -> Void)?

    static let progressScript = """
    (function(){
      if (window.__smartafProg) return; window.__smartafProg = 1;
      var last = 0, pending = false;
      function send(){
        var h = Math.max(document.documentElement.scrollHeight, 1);
        var f = Math.min(1, (window.scrollY + window.innerHeight) / h);
        if (f > last + 0.04 || (f >= 0.99 && last < 0.99)) { last = f; try { window.webkit.messageHandlers.smartafProgress.postMessage(f); } catch(e) {} }
      }
      window.addEventListener('scroll', function(){ if (pending) return; pending = true; setTimeout(function(){ pending = false; send(); }, 800); }, {passive: true});
      setTimeout(send, 15000);   // kurze Texte: nach 15 Sekunden zählen sie als gelesen
    })();
    """

    func renderStickies(focus: String? = nil) async {
        _ = try? await webView.evaluateJavaScript(Self.progressScript)
        // Auf der Webseite nur auf der Ausgangsseite, nicht auf weitergeklickten Seiten
        let onPage = mode == .reader || webView.backForwardList.currentItem == webStartItem
        let items = onPage ? stickies() : []
        _ = try? await webView.evaluateJavaScript(Stickies.script + ";0")
        do {
            let n = try await webView.evaluateJavaScript(Stickies.renderScript(items, visible: stickiesVisible, focus: focus))
            if !items.isEmpty { NSLog("SmartAF Haftnotizen: %d für Seite, %@ im Dokument", items.count, String(describing: n)) }
        } catch {
            NSLog("SmartAF Haftnotizen: Fehler %@", error.localizedDescription)
        }
    }

    /// Wo eine neue Haftnotiz hinkommt: etwas oberhalb der Fenstermitte
    func stickyPosition() async -> Double {
        let v = try? await webView.evaluateJavaScript(Stickies.centerScript)
        return (v as? NSNumber)?.doubleValue ?? 0.1
    }

    /// Markiert die aktuelle Auswahl im Lesemodus und gibt den Text zurück.
    func markSelection() async -> String? {
        if mode == .web {
            // Auf der Originalseite: nur den Text übernehmen
            let t = try? await webView.evaluateJavaScript("window.getSelection().toString()") as? String
            return t.flatMap { $0.isEmpty ? nil : $0 }
        }
        let t = try? await webView.evaluateJavaScript("window.smartaf ? window.smartaf.markSelection() : ''") as? String
        hasSelection = false
        return t.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
    }

    nonisolated static func jsString(_ s: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
        let arr = String(data: data, encoding: .utf8) ?? "[\"\"]"
        return String(arr.dropFirst().dropLast())
    }

    // MARK: Lesemodus

    private func extract() async {
        let js = Self.readability + "\n;(function(){ try { var a = new Readability(document.cloneNode(true)).parse(); return a ? JSON.stringify({title:a.title||'', byline:a.byline||'', content:a.content||'', length:a.length||0}) : ''; } catch(e) { return ''; } })();"
        let raw = try? await webView.evaluateJavaScript(js) as? String
        guard let raw, let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = obj["content"] as? String, (obj["length"] as? NSNumber)?.intValue ?? 0 > 400 else {
            // Kein Artikeltext (z. B. Paywall, Startseite): Original zeigen
            readerAvailable = false
            mode = .web
            webStartItem = webView.backForwardList.currentItem
            applyHidden()
            state = .ready
            title = webView.title ?? ""
            return
        }
        readerAvailable = true
        title = (obj["title"] as? String) ?? webView.title ?? ""
        byline = (obj["byline"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        extracted = (title, content)
        if ViewPreference.prefersWeb(url) {
            // Auf dieser Website zuletzt die Webseite gewählt: Originalseite (schon geladen) stehen lassen
            mode = .web
            webStartItem = webView.backForwardList.currentItem
            applyHidden()
            state = .ready
            return
        }
        render(extracted!)
    }

    private func render(_ e: (title: String, html: String)) {
        webView.loadHTMLString(ReaderTemplate.page(title: e.title, byline: byline, host: url.host(), body: e.html), baseURL: url)
    }
}

enum ReaderTemplate {
    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    static func page(title: String, byline: String?, host: String?, body: String) -> String {
        """
        <!doctype html><html lang="de"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        :root { color-scheme: light dark; --bg:#FAF9F6; --fg:#1D1C1A; --mute:#77726A; --line:#E6E2DA; --accent:#2E56C9; --mark: rgba(232,170,40,.32); }
        @media (prefers-color-scheme: dark) { :root { --bg:#131312; --fg:#E8E5DF; --mute:#8F8A82; --line:#2A2927; --accent:#86A2FF; --mark: rgba(235,178,74,.30); } }
        html { background: var(--bg); }
        body { font: 19px/1.62 "New York", ui-serif, Georgia, serif; color: var(--fg); max-width: 660px; margin: 48px auto 120px; padding: 0 28px; -webkit-font-smoothing: antialiased; }
        .kicker { font: 600 12px -apple-system, system-ui; letter-spacing: .08em; text-transform: uppercase; color: var(--mute); }
        h1.title { font-size: 38px; line-height: 1.15; margin: 10px 0 8px; letter-spacing: -.01em; }
        .byline { font: 14px -apple-system, system-ui; color: var(--mute); margin-bottom: 28px; padding-bottom: 20px; border-bottom: 1px solid var(--line); }
        h1, h2, h3 { line-height: 1.25; } h2 { font-size: 26px; margin-top: 1.6em; } h3 { font-size: 21px; }
        a { color: var(--accent); text-decoration: none; } a:hover { text-decoration: underline; }
        img, video, figure { max-width: 100%; height: auto; border-radius: 8px; } figure { margin: 1.4em 0; }
        figcaption { font: 13px/1.4 -apple-system, system-ui; color: var(--mute); margin-top: 6px; }
        blockquote { margin: 1.2em 0; padding-left: 18px; border-left: 3px solid var(--line); color: var(--mute); font-style: italic; }
        pre, code { font: 14px ui-monospace, Menlo, monospace; } pre { overflow-x: auto; padding: 12px; border: 1px solid var(--line); border-radius: 8px; }
        table { border-collapse: collapse; font-size: 15px; } td, th { border: 1px solid var(--line); padding: 6px 8px; }
        ::selection { background: rgba(46,86,201,.22); }
        mark.smartaf { background: var(--mark); color: inherit; border-radius: 2px; }
        </style></head><body>
        <div class="kicker">\(escape(host ?? ""))</div>
        <h1 class="title">\(escape(title))</h1>
        \(byline.map { "<div class=\"byline\">\(escape($0))</div>" } ?? "<div class=\"byline\"></div>")
        <article id="smartaf-article">\(body)</article>
        </body></html>
        """
    }
}

struct WebViewHost: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

/// Legt die Webansicht genau einmal an. SwiftUI ruft init bei jedem Neuzeichnen der Elternansicht auf;
/// ein Controller in State(initialValue:) erzeugte dabei jedes Mal eine neue WKWebView, die gleich zu laden begann.
struct ArticleReaderView: View {
    let target: ReaderTarget
    @State private var controller: ArticleController?

    var body: some View {
        Group {
            if let controller { ArticleReaderContent(target: target, controller: controller) } else { Theme.bg }
        }
        .onAppear { if controller == nil { controller = ArticleController(url: target.url) } }
    }
}

struct ArticleReaderContent: View {
    let target: ReaderTarget
    let controller: ArticleController
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @State private var editing: Highlight?
    @AppStorage("readerPanel") private var showPanel = true
    @AppStorage("showStickies") private var showStickies = true
    @State private var stickyCount = 0

    private var resolved: ReaderTarget {
        var t = target
        if t.title.isEmpty { t.title = controller.title }
        return t
    }

    var body: some View {
        VStack(spacing: 0) {
            ReaderToolbar(target: resolved) {
                if controller.readerAvailable {
                    Picker("", selection: Binding(get: { controller.mode }, set: { controller.show($0) })) {
                        Text("Lesemodus").tag(ArticleController.Mode.reader)
                        Text("Webseite").tag(ArticleController.Mode.web)
                    }
                    .pickerStyle(.segmented).fixedSize()
                }
                Button { Task { await mark(withNote: false) } } label: { Label("Markieren", systemImage: "highlighter") }
                    .buttonStyle(.plain).foregroundStyle(controller.hasSelection ? Theme.amber : Theme.mute)
                    .keyboardShortcut("h", modifiers: [.command, .shift])
                    .help("Ausgewählten Text markieren (⇧⌘H)")
                Button { Task { await addSticky() } } label: { Label("Haftnotiz", systemImage: "note.text.badge.plus") }
                    .buttonStyle(.plain).foregroundStyle(Theme.mute)
                    .keyboardShortcut("j", modifiers: [.command, .shift])
                    .help("Haftnotiz auf diese Seite kleben (⇧⌘J)")
                if stickyCount > 0 {
                    Button { showStickies.toggle(); controller.stickiesVisible = showStickies; Task { await controller.renderStickies() } } label: {
                        Image(systemName: showStickies ? "eye" : "eye.slash.circle")
                    }
                    .buttonStyle(.plain).foregroundStyle(showStickies ? Theme.accent : Theme.mute)
                    .help(showStickies ? "Haftnotizen ausblenden" : "Haftnotizen einblenden (\(stickyCount))")
                }
                if controller.mode == .web {
                    Button { controller.picking ? controller.stopPicking() : controller.startPicking() } label: {
                        Label("Ausblenden", systemImage: "eye.slash")
                    }
                    .buttonStyle(.plain).foregroundStyle(controller.picking ? Theme.accent : Theme.mute)
                    .help("Störende Elemente anklicken, um sie auf dieser Website dauerhaft auszublenden")
                }
                Button { showPanel.toggle(); if showPanel { UsageLog.shared.action("Leser: Seitenleiste") } } label: { Image(systemName: "sidebar.right") }
                    .buttonStyle(.plain).foregroundStyle(showPanel ? Theme.accent : Theme.mute).help("Markierungen und Notizen")
            }
            if controller.picking {
                DistractionBar(controller: controller)
            }
            HStack(spacing: 0) {
                ZStack {
                    WebViewHost(webView: controller.webView)
                        .opacity(controller.state == .loading && controller.mode == .reader ? 0 : 1)
                    switch controller.state {
                    case .loading where controller.mode == .reader:
                        VStack(spacing: 10) { ProgressView(); Text("Artikel wird geladen …").font(Theme.sans(13)).foregroundStyle(Theme.mute) }
                    case .failed(let msg):
                        VStack(spacing: 8) {
                            Text("Seite konnte nicht geladen werden").font(Theme.serif(20, weight: .semibold))
                            Text(msg).font(Theme.sans(12)).foregroundStyle(Theme.mute)
                        }
                        .padding(30).background(Theme.bg)
                    default: EmptyView()
                    }
                }
                if showPanel {
                    Divider().overlay(Theme.line)
                    HighlightPanel(url: target.url, onEdit: { editing = $0 }).frame(width: 300)
                }
            }
        }
        .sheet(item: $editing) { h in HighlightEditor(highlight: h) }
        .onAppear {
            let url = target.url
            let ctx = context
            controller.savedQuotes = { Library(context: ctx).highlights(for: url).map(\.quote) }
            controller.onPDF = { url in model.read(ReaderTarget(url: url, title: target.title, source: target.source, kind: .pdf), replace: true) }
            controller.onLink = { url in model.read(ReaderTarget(url: url)) }
            controller.webView.onMarkRequest = { withNote in Task { await mark(withNote: withNote) } }
            controller.webView.onGlossaryRequest = { Task { await addToGlossary() } }
            let c = controller
            model.pageBack[target.id] = { c.goBackInPage() }
            controller.stickiesVisible = showStickies
            controller.stickies = {
                let notes = Library(context: ctx).notes(for: url).filter(\.isSticky)
                stickyCount = notes.count
                return notes.map { Stickies.Item(id: $0.id.uuidString, text: $0.body, y: $0.posY ?? 0, color: NoteColor($0.color).hex) }
            }
            controller.onProgress = { f in History.shared.progress(url, kind: .article, fraction: f) }
            controller.onSticky = { id, text, y, del in
                let lib = Library(context: ctx)
                guard let uuid = UUID(uuidString: id), let n = lib.note(id: uuid) else { return }
                if del { lib.delete(n); stickyCount = max(0, stickyCount - 1); return }
                if let text { n.body = text; n.updatedAt = .now }
                if let y { n.posY = y }
                try? ctx.save()
            }
        }
        .onDisappear { model.pageBack[target.id] = nil; controller.teardown() }
    }

    private func addToGlossary() async {
        let t = try? await controller.webView.evaluateJavaScript("window.getSelection().toString()") as? String
        guard let t else { return }
        Glossary.shared.add(t, url: resolved.url, itemTitle: resolved.title.isEmpty ? controller.title : resolved.title)
    }

    private func addSticky() async {
        let y = await controller.stickyPosition()
        let n = Library(context: context).newNote(page: resolved, posY: y)
        if !showStickies { showStickies = true; controller.stickiesVisible = true }
        await controller.renderStickies(focus: n.id.uuidString)
    }

    private func mark(withNote: Bool) async {
        guard let text = await controller.markSelection() else { return }
        let h = Library(context: context).highlight(resolved, quote: text)
        if withNote { editing = h }
    }
}

/// Leiste über jedem Lesestück: zurück, Quelle, eigene Knöpfe, Teilen.
struct ReaderToolbar<Extra: View>: View {
    let target: ReaderTarget
    @ViewBuilder var extra: Extra
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news

    var body: some View {
        HStack(spacing: 14) {
            BackButton(title: "Zurück").keyboardShortcut(.cancelAction)
            Text(target.source ?? target.url.host() ?? "").font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase).lineLimit(1)
            if target.url.scheme?.hasPrefix("http") == true,
               let s = FavoriteSources.source(for: target.url, name: target.source,
                                              outlet: ReadingStats.outlet(source: target.source, url: target.url.absoluteString, catalog: news.catalog)) {
                FavoriteSourceButton(source: s, compact: true)
            }
            Spacer()
            extra
            if target.kind != .feed { DoneButton(target: target) }
            SaveButton(target: target)
            ShareLink(item: target.url) { Image(systemName: "square.and.arrow.up") }.buttonStyle(.plain).foregroundStyle(Theme.mute)
        }
        .padding(.horizontal, 20).padding(.vertical, 9)
        .background(Theme.bar)
        .overlay(alignment: .bottom) { Divider().overlay(Theme.line) }
    }
}

/// Hinweiszeile beim Ausblenden
struct DistractionBar: View {
    let controller: ArticleController

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "eye.slash").foregroundStyle(Theme.accent)
            if controller.picking {
                Text("Klicke auf alles, was verschwinden soll. Es bleibt auf dieser Website ausgeblendet.")
            } else {
                Text("\(controller.hiddenCount) Element\(controller.hiddenCount == 1 ? "" : "e") auf dieser Website ausgeblendet")
            }
            Spacer()
            if controller.hiddenCount > 0 {
                Button("Alles wieder einblenden") { controller.showHiddenAgain() }.buttonStyle(.plain).foregroundStyle(Theme.mute)
            }
            if controller.picking {
                Button("Fertig") { controller.stopPicking() }.keyboardShortcut(.defaultAction)
            }
        }
        .font(Theme.sans(12.5))
        .padding(.horizontal, 20).padding(.vertical, 7)
        .background(Theme.accent.opacity(0.08))
        .overlay(alignment: .bottom) { Divider().overlay(Theme.line) }
    }
}

/// Als gelesen / angeschaut / gehört markieren oder wieder zurücksetzen
struct DoneButton: View {
    let target: ReaderTarget
    var body: some View {
        let done = History.shared.entry(target.url)?.done ?? false
        Button { History.shared.setDone(target.url, kind: target.kind, !done) } label: {
            Image(systemName: done ? "checkmark.circle.fill" : "checkmark.circle")
        }
        .buttonStyle(.plain).foregroundStyle(done ? Theme.good : Theme.mute)
        .help(done ? "Als nicht \(ProgressBadge.doneText(target.kind).lowercased()) markieren" : "Als \(ProgressBadge.doneText(target.kind).lowercased()) markieren")
    }
}
