import SwiftUI
import Observation

/// Ausgeblendete Meldungen: über das Kontextmenü weg, jederzeit wiederherstellbar.
/// Gemerkt werden die Links aller Berichte; kommt ein neuer Bericht zur Meldung dazu, bleibt sie trotzdem weg.
@MainActor @Observable
final class HiddenStories {
    static let shared = HiddenStories()

    struct Entry: Codable, Identifiable, Hashable {
        var id: String { links.first ?? title }
        let title: String
        let links: [String]
        let hiddenAt: Date
    }

    private(set) var entries: [Entry] = []
    @ObservationIgnored private var links = Set<String>()
    @ObservationIgnored private let file: URL?

    /// Nach 30 Tagen vergessen (die Meldung ist dann ohnehin nicht mehr in den News)
    static let keep: TimeInterval = 30 * 86400

    init(file: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("SmartAF", isDirectory: true).appendingPathComponent("ausgeblendet.json"), now: Date = .now) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let e = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = e.filter { now.timeIntervalSince($0.hiddenAt) < Self.keep }
        }
        rebuild()
    }

    func isHidden(_ story: Story) -> Bool { story.articles.contains { links.contains($0.link.absoluteString) } }

    func hide(_ story: Story, now: Date = .now) {
        guard !isHidden(story) else { return }
        UsageLog.shared.action("Meldung ausblenden")
        entries.insert(Entry(title: story.lead.title, links: story.articles.map(\.link.absoluteString), hiddenAt: now), at: 0)
        rebuild(); save()
    }

    func restore(_ entry: Entry) {
        UsageLog.shared.action("Ausgeblendete Meldung zurückholen")
        entries.removeAll { $0.id == entry.id }
        rebuild(); save()
    }

    func restoreAll() {
        entries = []
        rebuild(); save()
    }

    private func rebuild() { links = Set(entries.flatMap(\.links)) }

    private func save() {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(entries).write(to: file, options: .atomic)
    }
}

/// Kontextmenü für eine Meldung
struct HideStoryMenu: ViewModifier {
    let story: Story
    func body(content: Content) -> some View {
        content.contextMenu {
            Button { HiddenStories.shared.hide(story) } label: { Label("Meldung ausblenden", systemImage: "eye.slash") }
        }
    }
}

extension View {
    func hideStoryMenu(_ story: Story) -> some View { modifier(HideStoryMenu(story: story)) }
}

/// Liste der ausgeblendeten Meldungen mit Wiederherstellen
struct HiddenStoriesSheet: View {
    @State private var store = HiddenStories.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ausgeblendete Meldungen").font(Theme.serif(24, weight: .bold))
            if store.entries.isEmpty {
                Text("Nichts ausgeblendet.").font(Theme.sans(13)).foregroundStyle(Theme.mute)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(store.entries) { e in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.title).font(Theme.serif(15, weight: .semibold)).lineLimit(2)
                                Text("ausgeblendet " + e.hiddenAt.dayHM).font(Theme.mono(10.5)).foregroundStyle(Theme.faint)
                            }
                            Spacer()
                            Button("Wiederherstellen") { store.restore(e) }
                        }
                        .padding(.vertical, 8)
                        Divider().overlay(Theme.line)
                    }
                }
            }
            .frame(maxHeight: 380)
            HStack {
                if !store.entries.isEmpty { Button("Alle wiederherstellen") { store.restoreAll() } }
                Spacer()
                Button("Fertig") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 560)
    }
}
