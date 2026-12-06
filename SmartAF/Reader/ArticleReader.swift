import SwiftUI
import WebKit
import Observation

/// Lädt eine Webseite in der App und zeigt den Artikeltext im Lesemodus (Mozilla Readability).
/// Klappt das nicht, bleibt die Originalseite sichtbar. Nie ein externes Fenster.
@MainActor @Observable
final class ArticleController: NSObject, WKNavigationDelegate, WKUIDelegate {
    enum Mode { case reader, web }
    enum State: Equatable { case loading, ready, failed(String) }

    let webView: WKWebView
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
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
    }

    func show(_ m: Mode) {
        guard m != mode else { return }
        mode = m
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
        if mode == .web { state = .ready; title = webView.title ?? title; return }
        if extracted != nil { state = .ready; return }   // gerenderter Lesemodus fertig
        Task { await extract() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { fail(error) }

    private func fail(_ error: Error) {
        if (error as NSError).code == NSURLErrorCancelled || (error as NSError).code == 102 { return }  // abgebrochen / PDF umgeleitet
        state = .failed(error.localizedDescription)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil { webView.load(action.request) }
        return nil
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
            state = .ready
            title = webView.title ?? ""
            return
        }
        readerAvailable = true
        title = (obj["title"] as? String) ?? webView.title ?? ""
        byline = (obj["byline"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        extracted = (title, content)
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

struct ArticleReaderView: View {
    let target: ReaderTarget
    @Environment(AppModel.self) private var model
    @State private var controller: ArticleController

    init(target: ReaderTarget) {
        self.target = target
        _controller = State(initialValue: ArticleController(url: target.url))
    }

    var body: some View {
        VStack(spacing: 0) {
            ReaderToolbar(target: target) {
                if controller.readerAvailable {
                    Picker("", selection: Binding(get: { controller.mode }, set: { controller.show($0) })) {
                        Text("Lesemodus").tag(ArticleController.Mode.reader)
                        Text("Webseite").tag(ArticleController.Mode.web)
                    }
                    .pickerStyle(.segmented).fixedSize()
                }
            }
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
        }
        .onAppear {
            controller.onPDF = { url in model.read(ReaderTarget(url: url, title: target.title, source: target.source, kind: .pdf), replace: true) }
            controller.onLink = { url in model.read(ReaderTarget(url: url)) }
        }
    }
}

/// Leiste über jedem Lesestück: zurück, Quelle, eigene Knöpfe, Teilen.
struct ReaderToolbar<Extra: View>: View {
    let target: ReaderTarget
    @ViewBuilder var extra: Extra
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 14) {
            Button { model.closeReader() } label: { Label("Zurück", systemImage: "chevron.left") }
                .buttonStyle(.plain).font(Theme.sans(13)).foregroundStyle(Theme.mute)
                .keyboardShortcut(.cancelAction)
            Text(target.source ?? target.url.host() ?? "").font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase).lineLimit(1)
            Spacer()
            extra
            ShareLink(item: target.url) { Image(systemName: "square.and.arrow.up") }.buttonStyle(.plain).foregroundStyle(Theme.mute)
        }
        .padding(.horizontal, 20).padding(.vertical, 9)
        .background(Theme.bar)
        .overlay(alignment: .bottom) { Divider().overlay(Theme.line) }
    }
}
