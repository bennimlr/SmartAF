import SwiftUI
import Observation

/// Lieblingsquellen: ganze Medien oder Websites, die man gut findet (nicht einzelne Artikel).
/// Liegt als JSON im App-Ordner, wie das Glossar.
@MainActor @Observable
final class FavoriteSources {
    static let shared = FavoriteSources()

    struct Source: Codable, Identifiable, Hashable {
        /// Medium-ID aus outlets.json, sonst die Website (ohne www.)
        var id: String
        var name: String
        var host: String
        var outletID: String?
        var added: Date
        var homepage: URL? { URL(string: "https://" + host) }
    }

    private(set) var sources: [Source] = []
    @ObservationIgnored private let file: URL?

    init(file: URL? = FavoriteSources.defaultFile) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let s = try? JSONDecoder().decode([Source].self, from: data) { sources = s }
        // Für Screenshots: SmartAF -demoSources YES (nur im Speicher)
        if file == Self.defaultFile, sources.isEmpty, UserDefaults.standard.bool(forKey: "demoSources") {
            sources = [Source(id: "orf", name: "ORF", host: "orf.at", outletID: "orf", added: .now),
                       Source(id: "guardian", name: "The Guardian", host: "theguardian.com", outletID: "guardian", added: .now),
                       Source(id: "bpb.de", name: "Bundeszentrale für politische Bildung", host: "bpb.de", outletID: nil, added: .now)]
        }
    }

    nonisolated static var defaultFile: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("SmartAF") else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("quellen.json")
    }

    nonisolated static func host(_ url: URL) -> String? {
        guard var h = url.host()?.lowercased() else { return nil }
        if h.hasPrefix("www.") { h.removeFirst(4) }
        return h
    }

    /// Quelle zu einer Seite: Medium aus dem Katalog, sonst die Website
    static func source(for url: URL, name: String?, outlet: Outlet?) -> Source? {
        guard let host = host(url) else { return nil }
        if let o = outlet { return Source(id: o.id, name: o.name, host: host, outletID: o.id, added: .now) }
        let n = (name?.isEmpty == false ? name! : host)
        return Source(id: host, name: n, host: host, outletID: nil, added: .now)
    }

    func contains(_ id: String) -> Bool { sources.contains { $0.id == id } }

    func toggle(_ s: Source) {
        if contains(s.id) { sources.removeAll { $0.id == s.id } } else { sources.insert(s, at: 0) }
        save()
    }

    func remove(_ id: String) { sources.removeAll { $0.id == id }; save() }

    private func save() {
        guard let file, let data = try? JSONEncoder().encode(sources) else { return }
        try? data.write(to: file, options: .atomic)
    }
}

/// Stern-Knopf „Quelle merken“
struct FavoriteSourceButton: View {
    let source: FavoriteSources.Source
    var compact = false
    @State private var favorites = FavoriteSources.shared

    var body: some View {
        let on = favorites.contains(source.id)
        Button { favorites.toggle(source) } label: {
            if compact {
                Image(systemName: on ? "star.fill" : "star")
            } else {
                Label(on ? "Gemerkte Quelle" : "Quelle merken", systemImage: on ? "star.fill" : "star").font(Theme.sans(12, weight: .medium))
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(on ? Theme.amber : Theme.mute)
        .help(on ? "\(source.name) aus deinen Quellen entfernen" : "\(source.name) als gute Quelle merken (ganzes Medium, nicht nur diesen Artikel)")
    }
}

/// Bibliothek → Quellen
struct FavoriteSourcesView: View {
    let query: String
    @State private var favorites = FavoriteSources.shared
    @Environment(NewsStore.self) private var news
    @Environment(AppModel.self) private var model

    var body: some View {
        let q = query.lowercased()
        let list = favorites.sources.filter { q.isEmpty || $0.name.lowercased().contains(q) || $0.host.contains(q) }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if list.isEmpty {
                    SectionPlaceholder(title: "Noch keine Quellen gemerkt",
                                      text: "Mit dem Stern „Quelle merken“ in einer Meldung oder beim Lesen merkst du dir ein ganzes Medium oder eine Website, die du gut findest.")
                }
                ForEach(list) { s in row(s) }
            }
            .padding(.horizontal, 40).padding(.vertical, 20)
            .frame(maxWidth: 900, alignment: .leading)
        }
    }

    private func row(_ s: FavoriteSources.Source) -> some View {
        let outlet = s.outletID.flatMap { news.catalog.outlet($0) }
        let latest = s.outletID.map { id in news.stories.filter { $0.outletIDs.contains(id) }.sorted { $0.latest > $1.latest }.prefix(3) } ?? []
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "star.fill").foregroundStyle(Theme.amber)
                Text(s.name).font(Theme.serif(19, weight: .semibold))
                Text(s.host).font(Theme.mono(11)).foregroundStyle(Theme.faint)
                Spacer()
                Button("Entfernen") { favorites.remove(s.id) }.buttonStyle(.plain).font(Theme.sans(12)).foregroundStyle(Theme.mute)
            }
            if let outlet { TrustLine(outlet: outlet) }
            HStack(spacing: 8) {
                if let u = s.homepage {
                    Button("Website öffnen") { model.read(ReaderTarget(url: u, title: s.name, source: s.name)) }
                        .buttonStyle(.plain).font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.accent)
                        .padding(.horizontal, 10).padding(.vertical, 4).background(Theme.accentSoft, in: Capsule())
                }
                if let id = s.outletID {
                    Button("Alle Meldungen") {
                        let feeds = Set(news.catalog.feeds.filter { $0.outlet == id }.map(\.id))
                        model.newsFilter = NewsFilter(feedIDs: feeds, packTitle: "Quelle: " + s.name)
                        model.readerStack = []; model.openStoryID = nil; model.tab = .news
                    }
                    .buttonStyle(.plain).font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.accent)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(Theme.accentSoft, in: Capsule())
                }
            }
            ForEach(Array(latest)) { st in
                Button { model.open(story: st) } label: {
                    Text(st.articles.first { $0.outletID == s.outletID }?.title ?? st.lead.title)
                        .font(Theme.serif(14.5)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .hairline(10)
    }
}
