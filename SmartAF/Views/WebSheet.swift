import SwiftUI
import WebKit

/// Öffnet eine Webseite innerhalb der App (nie im externen Browser).
struct WebView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let v = WKWebView(frame: .zero, configuration: config)
        v.navigationDelegate = context.coordinator
        v.uiDelegate = context.coordinator
        v.allowsBackForwardNavigationGestures = true
        v.load(URLRequest(url: url))
        return v
    }

    func updateNSView(_ v: WKWebView, context: Context) {
        if v.url == nil { v.load(URLRequest(url: url)) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        /// Links mit target=_blank in derselben Ansicht öffnen statt in einem neuen Fenster
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if action.targetFrame == nil { webView.load(action.request) }
            return nil
        }
    }
}

struct WebSheet: View {
    let article: Article
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: { Label("Schließen", systemImage: "xmark") }.buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Text(article.link.host() ?? "").font(Theme.sans(12)).foregroundStyle(Theme.mute)
                Spacer()
                ShareLink(item: article.link).labelStyle(.iconOnly).buttonStyle(.plain)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Theme.bar)
            Divider()
            WebView(url: article.link)
        }
        .frame(minWidth: 900, idealWidth: 1100, minHeight: 640, idealHeight: 820)
    }
}
