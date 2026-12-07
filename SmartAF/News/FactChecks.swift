import SwiftUI
import Observation

/// Faktenchecks zur Meldung: aktuelle Prüfungen anerkannter Faktencheck-Redaktionen (Correctiv, APA, AFP,
/// tagesschau, dpa, BR, Full Fact), zugeordnet über dieselben Stichwörter wie „Zum Anhören“. Kein erzeugter Text.
enum FactChecks {
    struct Feed: Codable, Hashable, Identifiable {
        let id: String
        let name: String
        let lang: String
        let url: URL
    }
    struct File: Codable { let feeds: [Feed] }

    static let feeds: [Feed] = {
        guard let url = Bundle.main.url(forResource: "faktenchecks", withExtension: "json", subdirectory: "data"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return f.feeds
    }()

    /// Als Eintrag für die Stichwort-Zuordnung (dieselbe Logik wie bei Podcasts)
    static func show(_ f: Feed) -> Listening.Show {
        Listening.Show(id: f.id, name: f.name, source: f.name, kind: .podcast, lang: f.lang, feed: f.url)
    }

    /// Nur Prüfungen der letzten Monate: ältere passen selten zur aktuellen Meldung
    static let maxAge: TimeInterval = 120 * 86400

    static func matches(_ keywords: [Listening.Keyword], in items: [Listening.Item], now: Date = .now, limit: Int = 3) -> [Listening.Match] {
        let recent = items.filter { now.timeIntervalSince($0.episode.published) < maxAge }
        return Listening.matches(keywords, in: recent, limit: limit, perShow: 1, recentTo: now)
    }
}

@MainActor @Observable
final class FactCheckStore {
    static let shared = FactCheckStore()

    private(set) var items: [Listening.Item] = []
    private(set) var loading = false
    private var loadedAt: Date?
    var loaded: Bool { loadedAt != nil }

    func loadIfNeeded(now: Date = .now) async {
        if let t = loadedAt, now.timeIntervalSince(t) < 3600 { return }
        guard !loading else { return }
        loading = true
        defer { loading = false }
        let shows = FactChecks.feeds.map(FactChecks.show)
        items = await withTaskGroup(of: [Listening.Item].self) { group in
            for s in shows {
                group.addTask { await PodcastLoader.episodes(s.feed).prefix(100).map { Listening.Item(show: s, episode: $0) } }
            }
            var out: [Listening.Item] = []
            for await x in group { out += x }
            return out
        }
        loadedAt = now
    }
}

struct FactCheckSection: View {
    let keywords: [Listening.Keyword]
    @Environment(AppModel.self) private var model
    @State private var store = FactCheckStore.shared

    var body: some View {
        let matches = store.loaded ? FactChecks.matches(keywords, in: store.items) : []
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Faktenchecks", detail: matches.isEmpty ? nil : "\(matches.count)")
            if !store.loaded {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Faktencheck-Redaktionen werden durchsucht …").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                }
            } else if matches.isEmpty {
                Text("Kein aktueller Faktencheck zu diesem Thema.").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
            }
            ForEach(matches) { m in
                let e = m.item.episode
                Button { if let l = e.link { model.read(ReaderTarget(url: l, title: e.title, source: m.item.show.name)) } } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "checkmark.shield").font(.system(size: 20)).foregroundStyle(Theme.good)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(m.item.show.name).font(Theme.sans(11.5, weight: .semibold)).foregroundStyle(Theme.mute)
                                if e.published != .distantPast {
                                    Text(e.published.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "de_AT"))))
                                        .font(Theme.mono(11)).foregroundStyle(Theme.faint)
                                }
                            }
                            Text(e.title).font(Theme.serif(16.5, weight: .semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            if !e.summary.isEmpty {
                                Text(e.summary).font(Theme.serif(13.5)).foregroundStyle(Theme.mute).lineLimit(2)
                            }
                            Text("passt zu: \(m.reason)").font(Theme.sans(10.5, weight: .medium)).foregroundStyle(Theme.amber)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider().overlay(Theme.line)
            }
            Text("Aus \(FactChecks.feeds.count) Faktencheck-Redaktionen (u. a. Correctiv, APA, AFP, tagesschau) der letzten vier Monate, zugeordnet über Stichwörter.")
                .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
        }
        .task { await store.loadIfNeeded() }
    }
}
