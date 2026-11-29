import SwiftUI
import WebKit
import Observation
import SmartAFCore

/// What the in-app browser should open; `doneID` is what "Gelernt ✓" marks as learned.
struct BrowserTarget: Codable, Hashable {
    var url: URL
    var title: String
    var doneID: String?
}

/// Forwards script messages without the web view keeping its owner alive
final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(c, didReceive: message)
    }
}

/// Owns the web view. It uses the default website data store, so cookies stay and you stay logged in
/// (e.g. at the FT) the normal way – SmartAF never sees or handles passwords.
@MainActor
@Observable
final class WebController: NSObject, WKScriptMessageHandler, WKUIDelegate {
    let webView: WKWebView
    var canGoBack = false
    var canGoForward = false
    var isLoading = false
    var currentURL: URL?
    var pageTitle = ""
    var picking = false
    /// Called with (site, selector) when an element was hidden in pick mode
    var onHide: ((String, String) -> Void)?
    private var observations: [NSKeyValueObservation] = []
    private var hiddenMap: [String: [String]] = [:]

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.isElementFullscreenEnabled = true
        webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        super.init()
        config.userContentController.add(WeakMessageHandler(self), name: "smartaf")
        webView.uiDelegate = self
        observations = [
            webView.observe(\.canGoBack) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoBack = w.canGoBack } },
            webView.observe(\.canGoForward) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoForward = w.canGoForward } },
            webView.observe(\.isLoading) { [weak self] w, _ in MainActor.assumeIsolated { self?.isLoading = w.isLoading } },
            webView.observe(\.url) { [weak self] w, _ in MainActor.assumeIsolated { self?.currentURL = w.url; self?.picking = false } },
            webView.observe(\.title) { [weak self] w, _ in MainActor.assumeIsolated { self?.pageTitle = w.title ?? "" } },
        ]
    }

    func load(_ url: URL) { webView.load(URLRequest(url: url)) }

    /// Links that want a new window (target=_blank, window.open, login pop-ups) stay in this web view instead of
    /// opening Safari
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil || navigationAction.targetFrame?.isMainFrame == false {
            webView.load(navigationAction.request)
        }
        return nil
    }

    private var hostWindow: NSWindow?

    /// For background loading (reader): WebKit only runs pages properly inside a window, so give it an off-screen one
    func attachOffscreen() {
        guard webView.window == nil, hostWindow == nil else { return }
        let w = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 1000, height: 800), styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = webView
        w.orderBack(nil)
        hostWindow = w
    }

    func detachOffscreen() {
        hostWindow?.orderOut(nil)
        hostWindow?.contentView = nil
        hostWindow = nil
    }

    var site: String { HiddenElements.site(currentURL?.host) }

    // MARK: hidden elements

    /// Installs the stylesheet for every site (applied at document start, kept on SPA navigation) and updates the open page
    func setHidden(_ map: [String: [String]]) {
        guard map != hiddenMap || webView.configuration.userContentController.userScripts.isEmpty else { return }
        hiddenMap = map
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        ucc.addUserScript(WKUserScript(source: Scripts.hiddenStyle(map), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let json = Scripts.json(map)
        webView.evaluateJavaScript("window.__smartafSetHidden && window.__smartafSetHidden(\(json))")
    }

    func togglePick() {
        if picking {
            webView.evaluateJavaScript("window.__smartafPick && window.__smartafPick.stop()")
            picking = false
        } else {
            webView.evaluateJavaScript(Scripts.pick)
            picking = true
        }
    }

    // MARK: reader

    /// A paragraph-level block of the article: h1…h4, p, li, quote, pre, caption
    struct Block: Equatable, Codable { var kind: String; var text: String }

    struct Article: Equatable { var title: String; var html: String; var text: String; var byline: String?; var blocks: [Block] = []; var image: String? = nil }

    /// Runs Readability on the page that is already open (your own login, nothing fetched again)
    func readArticle() async -> Article? {
        guard let result = try? await webView.evaluateJavaScript(Scripts.readability) as? String,
              let data = result.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let html = obj["html"] as? String, let text = obj["text"] as? String, text.count > 200 else { return nil }
        let blocks = (obj["blocks"] as? [[String: String]] ?? []).compactMap { b -> Block? in
            guard let k = b["k"], let x = b["x"], !x.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return Block(kind: k, text: Highlights.normalized(x))
        }
        let byline = (obj["byline"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let image = (obj["image"] as? String).flatMap { $0.hasPrefix("http") ? $0 : nil }
        return Article(title: obj["title"] as? String ?? "", html: html, text: text, byline: byline, blocks: blocks, image: image)
    }

    // MARK: messages from the page

    nonisolated func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        let selector = body["selector"] as? String
        let host = body["host"] as? String
        MainActor.assumeIsolated {
            switch type {
            case "hide": if let selector { onHide?(HiddenElements.site(host), selector) }
            case "pickEnded": picking = false
            default: break
            }
        }
    }
}

struct WebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

/// Clean article text (from Readability) with adjustable font size
struct ReaderView: NSViewRepresentable {
    let article: WebController.Article
    let baseURL: URL?
    let fontSize: Double
    /// Your highlights in this text (shown marked)
    var quotes: [String] = []
    /// Current text selection (empty = none)
    var onSelect: (String) -> Void = { _ in }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(WeakMessageHandler(context.coordinator), name: "reader")
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        context.coordinator.onSelect = onSelect
        let key = "\(article.title.hashValue)-\(fontSize)"
        if context.coordinator.rendered != key {
            context.coordinator.rendered = key
            context.coordinator.marked = []
            web.loadHTMLString(Self.page(article, fontSize: fontSize), baseURL: baseURL)
        }
        context.coordinator.quotes = quotes
        context.coordinator.mark(web)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var rendered = ""
        var quotes: [String] = []
        var marked: Set<String> = []
        var loaded = false
        var onSelect: (String) -> Void = { _ in }

        func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
            onSelect((message.body as? String) ?? "")
        }
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { loaded = false }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded = true; mark(webView) }

        /// Marks quotes that are not marked yet
        func mark(_ web: WKWebView) {
            let todo = quotes.filter { !marked.contains($0) }
            guard loaded, !todo.isEmpty else { return }
            marked.formUnion(todo)
            web.evaluateJavaScript("smartafMark(\(Scripts.jsonArray(todo)))")
        }
    }

    static func page(_ a: WebController.Article, fontSize: Double) -> String {
        let title = a.title.replacingOccurrences(of: "<", with: "&lt;")
        let byline = (a.byline ?? "").replacingOccurrences(of: "<", with: "&lt;")
        return """
        <!doctype html><html><head><meta charset="utf-8"><meta name="color-scheme" content="light dark">
        <style>
        body { font: \(Int(fontSize))px/1.6 -apple-system, "New York", Georgia, serif; max-width: 42em; margin: 2.5em auto; padding: 0 1.5em; }
        h1 { font-size: 1.7em; line-height: 1.25; } .byline { color: gray; font-size: .85em; margin-bottom: 2em; }
        img, video, figure { max-width: 100%; height: auto; } figure { margin: 1.5em 0; } figcaption { font-size: .8em; color: gray; }
        a { color: #0a66d8; } pre, code { white-space: pre-wrap; font-size: .85em; } blockquote { border-left: 3px solid #ccc; margin-left: 0; padding-left: 1em; color: #555; }
        @media (prefers-color-scheme: dark) { body { background: #1e1e1e; color: #ddd; } a { color: #6fb3ff; } blockquote { color: #aaa; } }
        ::selection { background: rgba(255, 214, 0, .5); }
        </style></head><body><h1>\(title)</h1><div class="byline">\(byline)</div>\(a.html)
        <script>\(Scripts.readerSelection)</script></body></html>
        """
    }
}

struct BrowserView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let target: BrowserTarget
    @State private var web = WebController()
    @State private var article: WebController.Article?
    @State private var readerFailed = false
    @AppStorage("readerFontSize") private var fontSize = 19.0
    @State private var showHidden = false
    @State private var selection = ""
    @State private var request: HighlightRequest?

    var body: some View {
        ZStack {
            WebViewRepresentable(webView: web.webView).opacity(article == nil ? 1 : 0)
            if let article {
                ReaderView(article: article, baseURL: web.currentURL, fontSize: fontSize,
                           quotes: model.highlights(for: itemID).map(\.quote).filter { !$0.isEmpty },
                           onSelect: { selection = $0 })
                    .overlay(alignment: .bottomTrailing) {
                        if !selection.isEmpty {
                            Button { markSelection() } label: { Label("Markieren", systemImage: "highlighter") }
                                .buttonStyle(.borderedProminent).controlSize(.large).padding(20)
                                .keyboardShortcut("h", modifiers: [.command, .shift])
                        }
                    }
            }
        }
        .highlightSheet($request)
        .frame(minWidth: 700, minHeight: 500)
        .navigationTitle(web.pageTitle.isEmpty ? target.title : web.pageTitle)
        .overlay(alignment: .top) {
            if web.picking {
                Text("Klick auf ein Element blendet es aus · Esc beendet").font(.callout)
                    .padding(.horizontal, 12).padding(.vertical, 6).background(.orange.opacity(0.9), in: Capsule())
                    .foregroundStyle(.white).padding(.top, 8)
            } else if readerFailed {
                Text("Auf dieser Seite wurde kein Artikeltext gefunden.").font(.callout)
                    .padding(.horizontal, 12).padding(.vertical, 6).background(.thinMaterial, in: Capsule()).padding(.top, 8)
                    .task { try? await Task.sleep(for: .seconds(3)); readerFailed = false }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { article = nil; web.webView.goBack() } label: { Image(systemName: "chevron.left") }
                    .disabled(!web.canGoBack).help("Zurück")
                Button { article = nil; web.webView.goForward() } label: { Image(systemName: "chevron.right") }
                    .disabled(!web.canGoForward).help("Vorwärts")
                Button {
                    if web.isLoading { web.webView.stopLoading() } else { article = nil; _ = web.webView.reload() }
                } label: { Image(systemName: web.isLoading ? "xmark" : "arrow.clockwise") }
                .help(web.isLoading ? "Laden stoppen" : "Neu laden")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button { toggleReader() } label: {
                    Label("Lesemodus", systemImage: article == nil ? "doc.plaintext" : "doc.plaintext.fill")
                }
                .help("Nur den Artikeltext zeigen (von der geöffneten Seite)")
                if article != nil {
                    Button { fontSize = max(13, fontSize - 2) } label: { Image(systemName: "textformat.size.smaller") }.help("Kleiner")
                    Button { fontSize = min(32, fontSize + 2) } label: { Image(systemName: "textformat.size.larger") }.help("Größer")
                } else {
                    Button { web.togglePick() } label: {
                        Label("Ablenkungen ausblenden", systemImage: web.picking ? "eye.slash.fill" : "eye.slash")
                    }
                    .help("Elemente anklicken, die ausgeblendet werden sollen")
                    Button { showHidden = true } label: { Label("Ausgeblendete zurückholen", systemImage: "eye") }
                        .disabled((model.progress.hiddenSelectors[web.site] ?? []).isEmpty)
                        .popover(isPresented: $showHidden) { HiddenList(site: web.site) }
                }
                Button { openURL(web.currentURL ?? target.url) } label: { Label("In Safari öffnen", systemImage: "safari") }
                if let id = target.doneID {
                    let done = model.isDone(id)
                    Button { model.markDone(id) } label: {
                        Label(done ? "Gelernt" : "Gelernt ✓", systemImage: done ? "checkmark.circle.fill" : "checkmark.circle")
                    }
                    .disabled(done)
                }
            }
        }
        .onAppear {
            web.setHidden(model.progress.hiddenSelectors)
            web.onHide = { site, selector in model.hide(selector, site: site) }
            web.load(target.url)
        }
        .onChange(of: model.progress.hiddenSelectors) { web.setHidden(model.progress.hiddenSelectors) }
        .onKeyPress(.escape) {
            if web.picking { web.togglePick(); return .handled }
            return .ignored
        }
    }

    /// The item this page belongs to
    var itemID: String { target.doneID ?? target.url.absoluteString }

    func markSelection() {
        let host = HiddenElements.site(web.currentURL?.host ?? target.url.host)
        let item = model.progress.items[itemID]
        request = HighlightRequest(itemId: itemID, itemTitle: item?.title ?? (article?.title.isEmpty == false ? article!.title : target.title),
                                   source: item?.source ?? host, url: item?.url ?? (web.currentURL ?? target.url).absoluteString,
                                   format: itemID.hasPrefix("wiki:") ? .wiki : (item?.format ?? .article),
                                   quote: selection, timestamp: nil)
    }

    func toggleReader() {
        if article != nil { article = nil; return }
        Task {
            if let a = await web.readArticle() {
                article = a
                model.saveText(a.text, for: itemID)
            } else {
                readerFailed = true
            }
        }
    }
}

/// "Ausgeblendete zurückholen" for the open site
struct HiddenList: View {
    @Environment(AppModel.self) private var model
    let site: String
    var body: some View {
        let list = model.progress.hiddenSelectors[site] ?? []
        VStack(alignment: .leading, spacing: 8) {
            Text("Ausgeblendet auf \(site)").font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(list, id: \.self) { sel in
                        HStack {
                            Text(sel).font(.caption.monospaced()).lineLimit(2).textSelection(.enabled)
                            Spacer()
                            Button("Zurückholen") { model.unhide(sel, site: site) }.controlSize(.small)
                        }
                    }
                }
            }
            .frame(maxHeight: 260)
            Button("Alle zurückholen", role: .destructive) { model.unhide(nil, site: site) }.disabled(list.isEmpty)
        }
        .padding()
        .frame(width: 420)
    }
}

/// Opens a link the way the settings say: in SmartAF's own browser (keeps logins) or in the default browser
@MainActor
struct LinkOpener {
    let model: AppModel
    let openWindow: OpenWindowAction
    let openURL: OpenURLAction

    func open(_ link: String, title: String, paid: Bool, doneID: String?) {
        guard let url = URL(string: link) else { return }
        // subscription sites always stay in SmartAF (your login lives in its browser), whatever the setting says
        let isPublisher = Publisher.all.contains { p in url.host.map { $0 == p.domain || $0.hasSuffix("." + p.domain) } ?? false }
        if paid || isPublisher || model.shouldOpenInApp(paid: paid) {
            openWindow(id: "browser", value: BrowserTarget(url: url, title: title, doneID: doneID))
        } else {
            openURL(url)
        }
    }
}

struct AboBadge: View {
    var body: some View {
        Text("Abo")
            .font(Theme.sans(10, weight: .semibold))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .overlay(Capsule().strokeBorder(Theme.line))
            .foregroundStyle(Theme.mute)
            .help("Abo-Quelle: lesen mit deinem eigenen Login")
    }
}
