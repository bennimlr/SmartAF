import AppKit
import UniformTypeIdentifiers

/// Teilen-Erweiterung „SmartAF“ (z. B. in Safari): übergibt Adresse und Titel an die App,
/// die den Text unter „Gespeichert“ / „Später lesen“ ablegt. Keine eigene Oberfläche.
final class ShareViewController: NSViewController {
    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        Task { await handle() }
    }

    private func handle() async {
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        var title = items.first?.attributedContentText?.string ?? items.first?.attributedTitle?.string
        var found: URL?
        for item in items {
            for provider in item.attachments ?? [] where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                if let u = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                    found = u
                    break
                }
            }
            if found != nil { break }
        }
        if title?.isEmpty == true { title = nil }
        if let found, let link = Self.link(for: found, title: title) {
            NSWorkspace.shared.open(link)
            extensionContext?.completeRequest(returningItems: nil)
        } else {
            extensionContext?.cancelRequest(withError: NSError(domain: "SmartAFShare", code: 1))
        }
    }

    /// Gleich wie ReadLater.link in der App
    static func link(for url: URL, title: String?) -> URL? {
        var c = URLComponents()
        c.scheme = "smartaf"
        c.host = "save"
        // Streng kodieren: „&“, „=“ und „+“ in Adresse oder Titel dürfen den Link nicht zerteilen
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        c.percentEncodedQuery = "url=" + enc(url.absoluteString) + (title.map { "&title=" + enc($0) } ?? "")
        return c.url
    }
}
