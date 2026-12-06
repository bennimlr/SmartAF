import AppKit
import SwiftUI
import WebKit
import Observation

/// Gemeinsame Web-Sitzung für alle Webansichten der App: ein dauerhafter Datenspeicher
/// (wie in Safari), damit Logins, Cookies und Cookie-Einwilligungen erhalten bleiben.
@MainActor
enum WebSession {
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    static func configuration() -> WKWebViewConfiguration {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .default()   // auf der Festplatte, nicht flüchtig
        c.preferences.javaScriptCanOpenWindowsAutomatically = true
        c.preferences.isElementFullscreenEnabled = true
        return c
    }

    /// Ein Anmeldefenster (z. B. „Mit Google anmelden“), das eine Seite öffnen will.
    /// Läuft in der App als Blatt und teilt sich die Sitzung mit der Seite, die es geöffnet hat.
    static func popup(configuration: WKWebViewConfiguration, action: WKNavigationAction, features: WKWindowFeatures) -> WKWebView? {
        // Ohne Fenstermaße ist es ein normaler Link mit target="_blank": den lädt die Seite selbst
        guard features.width != nil || features.height != nil else { return nil }
        let popup = PopupController(configuration: configuration)
        PopupCenter.shared.current = popup
        return popup.webView
    }

    /// Alle gespeicherten Website-Daten löschen (Einstellungen)
    static func clearAll() async {
        let store = WKWebsiteDataStore.default()
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }
}

@MainActor @Observable
final class PopupCenter {
    static let shared = PopupCenter()
    var current: PopupController?
}

@MainActor
final class PopupController: NSObject, Identifiable, WKUIDelegate, WKNavigationDelegate {
    let id = UUID()
    let webView: WKWebView

    init(configuration: WKWebViewConfiguration) {
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.customUserAgent = WebSession.userAgent
        super.init()
        webView.uiDelegate = self
        webView.navigationDelegate = self
    }

    func webViewDidClose(_ webView: WKWebView) { close() }

    func close() {
        if PopupCenter.shared.current === self { PopupCenter.shared.current = nil }
    }
}

/// Blatt für Anmeldefenster
struct PopupSheet: View {
    let popup: PopupController

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(popup.webView.url?.host() ?? "Anmelden").font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.mute)
                Spacer()
                Button("Fertig") { popup.close() }.keyboardShortcut(.cancelAction)
            }
            .padding(10)
            Divider()
            WebViewHost(webView: popup.webView)
        }
        .frame(width: 560, height: 680)
    }
}
