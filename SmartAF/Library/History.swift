import Foundation
import SwiftUI
import Observation

/// Was du schon gelesen, angeschaut oder gehört hast, und wie weit.
/// Liegt als kleine JSON-Datei im App-Ordner (nur auf diesem Mac).
@MainActor @Observable
final class History {
    static let shared = History()

    struct Entry: Codable, Equatable {
        var progress: Double      // 0 … 1
        var done: Bool
        var position: Double?     // Sekunden (Video, Podcast)
        var last: Date
        var kind: String          // ReaderTarget.Kind
        /// Herausgeber, wie beim Öffnen angezeigt (für die Lesestatistik)
        var source: String? = nil
    }

    private(set) var entries: [String: Entry] = [:]
    @ObservationIgnored private let file: URL?
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(file: URL? = History.defaultFile) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let e = try? JSONDecoder().decode([String: Entry].self, from: data) {
            entries = e
        }
    }

    nonisolated static var defaultFile: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("SmartAF") else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("verlauf.json")
    }

    nonisolated static func key(_ url: URL) -> String {
        var s = url.absoluteString
        if var c = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            c.fragment = nil
            let items = (c.queryItems ?? []).filter { !$0.name.hasPrefix("utm_") }
            c.queryItems = items.isEmpty ? nil : items
            s = c.string ?? s
        }
        if s.hasSuffix("/") { s.removeLast() }
        return s.replacingOccurrences(of: "http://", with: "https://")
    }

    func entry(_ url: URL?) -> Entry? { url.flatMap { entries[Self.key($0)] } }

    /// Fertig ab diesem Anteil
    static func doneThreshold(_ kind: ReaderTarget.Kind) -> Double {
        switch kind {
        case .video, .audio: 0.9
        default: 0.8
        }
    }

    func opened(_ url: URL, kind: ReaderTarget.Kind, source: String? = nil) {
        update(url, kind: kind) {
            $0.progress = max($0.progress, 0.02)
            if let source, !source.isEmpty { $0.source = source }
        }
    }

    func progress(_ url: URL, kind: ReaderTarget.Kind, fraction: Double, position: Double? = nil) {
        guard fraction.isFinite else { return }
        update(url, kind: kind) { e in
            e.progress = max(e.progress, min(1, fraction))
            if let position { e.position = position }
            if fraction >= Self.doneThreshold(kind) { e.done = true }
        }
    }

    func setDone(_ url: URL, kind: ReaderTarget.Kind, _ done: Bool) {
        if done { UsageLog.shared.action("Als erledigt markieren") }
        update(url, kind: kind) { e in
            e.done = done
            if !done { e.progress = min(e.progress, 0.5); e.position = nil }
        }
    }

    private func update(_ url: URL, kind: ReaderTarget.Kind, _ change: (inout Entry) -> Void) {
        let k = Self.key(url)
        var e = entries[k] ?? Entry(progress: 0, done: false, position: nil, last: .now, kind: kind.rawValue)
        let before = e
        change(&e)
        e.last = .now
        // Nur sichtbare Änderungen veröffentlichen, sonst jede Sekunde neu zeichnen
        if e.done != before.done || abs(e.progress - before.progress) >= 0.05 || entries[k] == nil || e.source != before.source {
            entries[k] = e
        } else {
            entries[k]?.position = e.position
            entries[k]?.last = e.last
        }
        scheduleSave()
    }

    private func scheduleSave() {
        guard let file else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, !Task.isCancelled else { return }
            // Nur die letzten 5000 behalten
            var e = self.entries
            if e.count > 5000 {
                let keep = e.sorted { $0.value.last > $1.value.last }.prefix(4000)
                e = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
                self.entries = e
            }
            if let data = try? JSONEncoder().encode(e) { try? data.write(to: file, options: .atomic) }
        }
    }
}

/// Kleines Abzeichen: „Gelesen“, „Angeschaut“, „Gehört“ oder wie weit
struct ProgressBadge: View {
    let url: URL?
    var kind: ReaderTarget.Kind? = nil

    var body: some View {
        if let e = History.shared.entry(url) {
            let k = kind ?? ReaderTarget.Kind(rawValue: e.kind) ?? .article
            HStack(spacing: 4) {
                Image(systemName: e.done ? "checkmark.circle.fill" : "circle.lefthalf.filled")
                Text(e.done ? Self.doneText(k) : Self.partText(k, e.progress))
            }
            .font(Theme.sans(10.5, weight: .medium))
            .foregroundStyle(e.done ? Theme.good : Theme.mute)
            .help(e.last.formatted(.dateTime.day().month().hour().minute().locale(.de)))
        }
    }

    static func doneText(_ k: ReaderTarget.Kind) -> String {
        switch k {
        case .video: "Angeschaut"
        case .audio, .feed: "Gehört"
        default: "Gelesen"
        }
    }

    static func partText(_ k: ReaderTarget.Kind, _ p: Double) -> String {
        let pct = Int((p * 100).rounded())
        switch k {
        case .video: return pct < 5 ? "Angesehen" : "\(pct) % angeschaut"
        case .audio, .feed: return pct < 5 ? "Angehört" : "\(pct) % gehört"
        default: return pct < 5 ? "Geöffnet" : "Angefangen"
        }
    }
}
