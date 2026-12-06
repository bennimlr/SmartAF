import SwiftUI
import SwiftData

/// „Später lesen“ von außen: Safari-Teilen-Menü (Erweiterung SmartAFShare) oder Link smartaf://save?url=…&title=…
enum ReadLater {
    static let scheme = "smartaf"

    /// Link, den die Teilen-Erweiterung öffnet
    static func link(for url: URL, title: String?) -> URL? {
        var c = URLComponents()
        c.scheme = scheme
        c.host = "save"
        // Streng kodieren: „&“, „=“ und „+“ in Adresse oder Titel dürfen den Link nicht zerteilen
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        c.percentEncodedQuery = "url=" + enc(url.absoluteString) + (title.map { "&title=" + enc($0) } ?? "")
        return c.url
    }

    /// Liest einen smartaf://save-Link. Nur http(s)-Adressen.
    static func parse(_ link: URL) -> ReaderTarget? {
        guard link.scheme == scheme, link.host() == "save",
              let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems,
              let raw = items.first(where: { $0.name == "url" })?.value, let url = URL(string: raw),
              let s = url.scheme?.lowercased(), s == "https" || s == "http" else { return nil }
        let title = items.first(where: { $0.name == "title" })?.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let kind: ReaderTarget.Kind? = url.pathExtension.lowercased() == "pdf" ? .pdf
            : (url.host()?.contains("youtube.com") == true || url.host() == "youtu.be") ? .video : nil
        return ReaderTarget(url: url, title: title.isEmpty ? (url.host() ?? raw) : title, source: url.host()?.replacingOccurrences(of: "www.", with: ""), kind: kind)
    }
}

/// Nimmt smartaf://save-Links entgegen und legt sie unter „Gespeichert“ ab.
struct ReadLaterReceiver: ViewModifier {
    @Environment(\.modelContext) private var context
    @State private var toast: String?

    func body(content: Content) -> some View {
        content
            .onOpenURL { link in
                guard let t = ReadLater.parse(link) else { return }
                let lib = Library(context: context)
                if !lib.isSaved(t.url) { lib.toggleSaved(t) }
                withAnimation { toast = t.title }
                Task { try? await Task.sleep(for: .seconds(3)); withAnimation { toast = nil } }
            }
            .handlesExternalEvents(preferring: [ReadLater.scheme], allowing: ["*"])
            .overlay(alignment: .bottom) {
                if let toast {
                    Label("Für später gespeichert: \(toast)", systemImage: "bookmark.fill")
                        .font(Theme.sans(13, weight: .medium)).lineLimit(1)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
    }
}

/// Auf „Heute“: gespeicherte Texte, die noch nicht fertig gelesen sind
struct ReadLaterSection: View {
    @Query(sort: \SavedItem.savedAt, order: .reverse) private var items: [SavedItem]
    @Environment(AppModel.self) private var model

    var body: some View {
        let open = items.filter { History.shared.entry(URL(string: $0.url))?.done != true }.prefix(4)
        if !open.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Später lesen", detail: "\(open.count)")
                ForEach(Array(open)) { item in
                    Button { if let t = item.target { model.read(t) } } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "bookmark").foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(Theme.serif(16, weight: .semibold)).lineLimit(1)
                                HStack(spacing: 6) {
                                    Text(item.source ?? URL(string: item.url)?.host() ?? "").font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
                                    ProgressBadge(url: URL(string: item.url), kind: ReaderTarget.Kind(rawValue: item.kind))
                                }
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Text("Aus Safari: Teilen → SmartAF.").font(Theme.sans(11)).foregroundStyle(Theme.faint)
            }
        }
    }
}
