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
final class WebController: NSObject, WKScriptMessageHandler {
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
        observations = [
            webView.observe(\.canGoBack) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoBack = w.canGoBack } },
            webView.observe(\.canGoForward) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoForward = w.canGoForward } },
            webView.observe(\.isLoading) { [weak self] w, _ in MainActor.assumeIsolated { self?.isLoading = w.isLoading } },
            webView.observe(\.url) { [weak self] w, _ in MainActor.assumeIsolated { self?.currentURL = w.url; self?.picking = false } },
            webView.observe(\.title) { [weak self] w, _ in MainActor.assumeIsolated { self?.pageTitle = w.title ?? "" } },
        ]
    }

    func load(_ url: URL) { webView.load(URLRequest(url: url)) }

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

    struct Article: Equatable { var title: String; var html: String; var text: String; var byline: String? }

    /// Runs Readability on the page that is already open (your own login, nothing fetched again)
    func readArticle() async -> Article? {
        let js = "(function(){\(ReadabilityJS.source)\n;try{var a=new Readability(document.cloneNode(true)).parse();" +
            "return a?JSON.stringify({title:a.title||'',html:a.content||'',text:a.textContent||'',byline:a.byline||''}):null}catch(e){return null}})()"
        guard let result = try? await webView.evaluateJavaScript(js) as? String,
              let obj = try? JSONSerialization.jsonObject(with: Data(result.utf8)) as? [String: String],
              let html = obj["html"], let text = obj["text"], text.count > 200 else { return nil }
        return Article(title: obj["title"] ?? "", html: html, text: text, byline: obj["byline"].flatMap { $0.isEmpty ? nil : $0 })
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

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        return WKWebView(frame: .zero, configuration: config)
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        let key = "\(article.title.hashValue)-\(fontSize)"
        guard context.coordinator.rendered != key else { return }
        context.coordinator.rendered = key
        web.loadHTMLString(Self.page(article, fontSize: fontSize), baseURL: baseURL)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var rendered = "" }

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
        </style></head><body><h1>\(title)</h1><div class="byline">\(byline)</div>\(a.html)</body></html>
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

    var body: some View {
        ZStack {
            WebViewRepresentable(webView: web.webView).opacity(article == nil ? 1 : 0)
            if let article {
                ReaderView(article: article, baseURL: web.currentURL, fontSize: fontSize)
            }
        }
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

    func toggleReader() {
        if article != nil { article = nil; return }
        Task {
            if let a = await web.readArticle() {
                article = a
                model.saveText(a.text, for: target.doneID ?? (web.currentURL ?? target.url).absoluteString)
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
        if model.shouldOpenInApp(paid: paid) {
            openWindow(id: "browser", value: BrowserTarget(url: url, title: title, doneID: doneID))
        } else {
            openURL(url)
        }
    }
}

struct AboBadge: View {
    var body: some View {
        Text("Abo")
            .font(.caption2.bold())
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(.orange.opacity(0.2), in: Capsule())
            .foregroundStyle(.orange)
            .help("Abo-Quelle: lesen mit deinem eigenen Login")
    }
}
