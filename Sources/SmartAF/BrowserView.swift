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

/// Owns the web view. It uses the default website data store, so cookies stay and you stay logged in
/// (e.g. at the FT) the normal way – SmartAF never sees or handles passwords.
@MainActor
@Observable
final class WebController: NSObject {
    let webView: WKWebView
    var canGoBack = false
    var canGoForward = false
    var isLoading = false
    var currentURL: URL?
    var pageTitle = ""
    private var observations: [NSKeyValueObservation] = []

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.isElementFullscreenEnabled = true
        webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        super.init()
        observations = [
            webView.observe(\.canGoBack) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoBack = w.canGoBack } },
            webView.observe(\.canGoForward) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoForward = w.canGoForward } },
            webView.observe(\.isLoading) { [weak self] w, _ in MainActor.assumeIsolated { self?.isLoading = w.isLoading } },
            webView.observe(\.url) { [weak self] w, _ in MainActor.assumeIsolated { self?.currentURL = w.url } },
            webView.observe(\.title) { [weak self] w, _ in MainActor.assumeIsolated { self?.pageTitle = w.title ?? "" } },
        ]
    }

    func load(_ url: URL) { webView.load(URLRequest(url: url)) }
}

struct WebViewRepresentable: NSViewRepresentable {
    let controller: WebController
    func makeNSView(context: Context) -> WKWebView { controller.webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

struct BrowserView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let target: BrowserTarget
    @State private var web = WebController()

    var body: some View {
        WebViewRepresentable(controller: web)
            .frame(minWidth: 700, minHeight: 500)
            .navigationTitle(web.pageTitle.isEmpty ? target.title : web.pageTitle)
            .toolbar {
                ToolbarItemGroup(placement: .navigation) {
                    Button { web.webView.goBack() } label: { Image(systemName: "chevron.left") }
                        .disabled(!web.canGoBack).help("Zurück")
                    Button { web.webView.goForward() } label: { Image(systemName: "chevron.right") }
                        .disabled(!web.canGoForward).help("Vorwärts")
                    Button { if web.isLoading { web.webView.stopLoading() } else { _ = web.webView.reload() } } label: {
                        Image(systemName: web.isLoading ? "xmark" : "arrow.clockwise")
                    }
                    .help(web.isLoading ? "Laden stoppen" : "Neu laden")
                }
                ToolbarItemGroup(placement: .primaryAction) {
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
            .onAppear { web.load(target.url) }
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

extension View {
    /// Small "Abo" badge for subscription sources
    func aboBadge(_ show: Bool) -> some View {
        overlay(alignment: .topTrailing) {
            if show { AboBadge().offset(x: 4, y: -4) }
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
