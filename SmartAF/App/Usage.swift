import Foundation
import Observation
import AppKit
import SwiftUI

/// Nutzungs-Analytik, nur auf diesem Mac: welche Bereiche wie lange offen sind, welche Abschnitte man zu sehen bekommt
/// und welche Funktionen man benutzt. Nichts wird gesendet; der Bericht lässt sich in den Einstellungen kopieren oder sichern.
@MainActor @Observable
final class UsageLog {
    struct Counter: Codable, Equatable {
        var count = 0
        var first: Date
        var last: Date
        /// Sekunden (nur bei Seiten)
        var seconds: Double = 0
    }

    struct Stats: Codable, Equatable {
        var since: Date
        var screens: [String: Counter] = [:]
        var sections: [String: Counter] = [:]
        var actions: [String: Counter] = [:]
        var activeDays: Set<String> = []
    }

    static let shared = UsageLog()

    private(set) var data: Stats
    @ObservationIgnored private let file: URL?
    @ObservationIgnored private var screen: String?
    @ObservationIgnored private var enteredAt: Date?
    @ObservationIgnored private var seenThisVisit: Set<String> = []
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// Längstes Stück, das am Stück gezählt wird (falls die App offen herumsteht)
    static let maxStretch: TimeInterval = 20 * 60

    init(file: URL? = UsageLog.defaultFile, now: Date = .now) {
        self.file = file
        if let file, let d = try? Data(contentsOf: file), let decoded = try? JSONDecoder.usage.decode(Stats.self, from: d) {
            data = decoded
        } else {
            data = Stats(since: now)
        }
        // Für Screenshots: Beispiel nach zwei Wochen Nutzung (-usageDemo YES)
        if file == nil, UserDefaults.standard.bool(forKey: "usageDemo") { data = Self.demo(now: now) }
    }

    nonisolated static func demo(now: Date) -> Stats {
        let day: TimeInterval = 86_400
        var d = Stats(since: now - 14 * day)
        func c(_ n: Int, _ s: Double, ago: Double) -> Counter { Counter(count: n, first: now - 14 * day, last: now - ago * day, seconds: s) }
        d.screens = ["Heute": c(31, 2_900, ago: 0), "News": c(58, 9_800, ago: 0), "News › Meldung": c(74, 6_100, ago: 0),
                     "Leser › Artikel": c(92, 21_400, ago: 0), "Leser › Video": c(6, 2_300, ago: 3), "Lernen": c(9, 700, ago: 2),
                     "Lernen › Lernpaket": c(4, 1_500, ago: 5), "Bibliothek › Gespeichert": c(7, 420, ago: 1), "Monitor": c(3, 260, ago: 9)]
        d.sections = ["News › Top-Meldungen": c(57, 0, ago: 0), "News › Meldung › Alle Berichte": c(70, 0, ago: 0),
                      "News › Meldung › Hintergrund": c(41, 0, ago: 0), "News › Meldung › Faktenchecks": c(12, 0, ago: 2),
                      "Heute › An diesem Tag": c(22, 0, ago: 0), "Heute › Märkte": c(30, 0, ago: 0), "Monitor › Konfliktlage": c(2, 0, ago: 9)]
        d.actions = ["Öffnen: Artikel (aus News)": c(85, 0, ago: 0), "Meldung öffnen (aus Heute)": c(26, 0, ago: 0),
                     "News-Filter: Thema": c(18, 0, ago: 1), "Speichern: Artikel": c(9, 0, ago: 1), "Markieren": c(5, 0, ago: 4),
                     "Suche ⌘K": c(11, 0, ago: 0), "Zurück": c(140, 0, ago: 0), "News-Filter: Zeitung": c(3, 0, ago: 6)]
        d.activeDays = Set((0..<12).map { i in
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: now - Double(i) * day)
        })
        return d
    }

    nonisolated static var defaultFile: URL? {
        // Screenshots und Tests schreiben nichts in den echten Bericht
        if AppSession.launchedWithArguments && !UserDefaults.standard.bool(forKey: "usageReal") { return nil }
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("SmartAF") else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("nutzung.json")
    }

    /// Pausiert die Zeitmessung, solange die App nicht vorne ist
    func observeAppActivity() {
        guard observers.isEmpty else { return }
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }
        })
        observers.append(nc.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resume() }
        })
        observers.append(nc.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pause(); self?.saveNow() }
        })
    }

    // MARK: Erfassen

    /// Neue Seite (Tab, Meldung, Leser, Lernpaket …)
    func enter(_ name: String, now: Date = .now) {
        guard name != screen else { return }
        closeStretch(now: now)
        screen = name
        enteredAt = now
        seenThisVisit = []
        bump(&data.screens, name, now: now)
        markDay(now)
        scheduleSave()
    }

    /// Ein Abschnitt war sichtbar (einmal pro Besuch der Seite)
    func seen(_ title: String, on page: String? = nil, now: Date = .now) {
        let key = "\(page ?? screen ?? "?") › \(Self.normalize(title))"
        guard seenThisVisit.insert(key).inserted else { return }
        bump(&data.sections, key, now: now)
        scheduleSave()
    }

    /// Eine Funktion wurde benutzt
    func action(_ name: String, now: Date = .now) {
        bump(&data.actions, name, now: now)
        markDay(now)
        scheduleSave()
    }

    var currentScreen: String? { screen }

    func pause(now: Date = .now) { closeStretch(now: now); enteredAt = nil }
    func resume(now: Date = .now) { if screen != nil { enteredAt = now } }

    func reset(now: Date = .now) {
        data = Stats(since: now)
        if let s = screen { bump(&data.screens, s, now: now); enteredAt = now }
        seenThisVisit = []
        saveNow()
    }

    private func closeStretch(now: Date) {
        guard let s = screen, let t = enteredAt else { return }
        data.screens[s]?.seconds += min(max(0, now.timeIntervalSince(t)), Self.maxStretch)
        enteredAt = now
    }

    private func bump(_ dict: inout [String: Counter], _ key: String, now: Date) {
        if dict[key] == nil { dict[key] = Counter(first: now, last: now) }
        dict[key]!.count += 1
        dict[key]!.last = now
    }

    private func markDay(_ now: Date) {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        data.activeDays.insert(f.string(from: now))
    }

    /// Zahlen in Abschnittstiteln (z. B. „12 Treffer“) zusammenfassen
    static func normalize(_ title: String) -> String {
        title.replacingOccurrences(of: "[0-9]+", with: "#", options: .regularExpression)
    }

    // MARK: Speichern

    private func scheduleSave() {
        guard file != nil, saveTask == nil else { return }
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(30))
            self?.saveNow()
        }
    }

    func saveNow(now: Date = .now) {
        saveTask?.cancel(); saveTask = nil
        closeStretch(now: now)
        guard let file, let d = try? JSONEncoder.usage.encode(data) else { return }
        try? d.write(to: file, options: .atomic)
    }

    // MARK: Bericht

    /// Markdown-Bericht zum Weitergeben
    func report(now: Date = .now) -> String {
        closeStretch(now: now)
        return Self.report(data, now: now)
    }

    nonisolated static func report(_ d: Stats, now: Date) -> String {
        let df = DateFormatter(); df.locale = Locale(identifier: "de_AT"); df.dateFormat = "d. MMM yyyy, HH:mm"
        let short = DateFormatter(); short.locale = Locale(identifier: "de_AT"); short.dateFormat = "d. MMM"
        func dur(_ s: Double) -> String {
            let m = Int(s / 60)
            return m >= 60 ? "\(m / 60) h \(m % 60) min" : m > 0 ? "\(m) min" : "\(Int(s)) s"
        }
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "|", with: "/") }
        let total = d.screens.values.reduce(0) { $0 + $1.seconds }
        var out = ["# SmartAF Nutzungsbericht", "",
                   "Zeitraum: \(df.string(from: d.since)) bis \(df.string(from: now)) · aktiv an \(d.activeDays.count) Tagen · Zeit in der App (vorne): \(dur(total))", ""]

        out += ["## Bereiche", "", "| Bereich | Zeit | Anteil | Besuche |", "|---|---|---|---|"]
        for a in areas(d) {
            out.append("| \(a.title) | \(dur(a.seconds)) | \(a.share) % | \(a.visits) |")
        }
        let never = areas(d).filter { $0.visits == 0 && $0.title != "Leser" }.map(\.title)
        if !never.isEmpty { out += ["", "Nie geöffnet: \(never.joined(separator: ", "))"] }

        out += ["", "## Seiten", "", "| Seite | Zeit | Besuche | zuletzt |", "|---|---|---|---|"]
        for (k, c) in d.screens.sorted(by: { $0.value.seconds > $1.value.seconds }) {
            out.append("| \(esc(k)) | \(dur(c.seconds)) | \(c.count) | \(short.string(from: c.last)) |")
        }

        out += ["", "## Abschnitte (wie oft im Bild, einmal pro Seitenbesuch)", "", "| Abschnitt | gesehen | zuletzt |", "|---|---|---|"]
        for (k, c) in d.sections.sorted(by: { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.key < $1.key }) {
            out.append("| \(esc(k)) | \(c.count) | \(short.string(from: c.last)) |")
        }

        out += ["", "## Funktionen", "", "| Funktion | benutzt | zuletzt |", "|---|---|---|"]
        for (k, c) in d.actions.sorted(by: { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.key < $1.key }) {
            out.append("| \(esc(k)) | \(c.count) | \(short.string(from: c.last)) |")
        }
        out += ["", "_Nur lokal erfasst, ohne Inhalte, Titel oder Adressen._"]
        return out.joined(separator: "\n")
    }

    struct Area: Identifiable, Equatable {
        var title: String
        var seconds: Double
        var visits: Int
        var share: Int
        var id: String { title }
    }

    /// Zeit und Besuche je Tab (plus Leser), in fester Reihenfolge
    nonisolated static func areas(_ d: Stats) -> [Area] {
        var sum: [String: (Double, Int)] = [:]
        for (k, c) in d.screens {
            let tab = String(k.split(separator: "›").first ?? Substring(k)).trimmingCharacters(in: .whitespaces)
            sum[tab, default: (0, 0)].0 += c.seconds
            sum[tab, default: (0, 0)].1 += c.count
        }
        let total = d.screens.values.reduce(0) { $0 + $1.seconds }
        return (Tab.allCases.map(\.title) + ["Leser"]).map { t in
            let v = sum[t] ?? (0, 0)
            return Area(title: t, seconds: v.0, visits: v.1, share: total > 0 ? Int((v.0 / total * 100).rounded()) : 0)
        }
    }

    /// Zählt die laufende Seite bis jetzt mit (für die Anzeige in den Einstellungen)
    func flush(now: Date = .now) { closeStretch(now: now) }

    /// Rohdaten als JSON (zum Auswerten)
    func json() -> String {
        guard let d = try? JSONEncoder.usage.encode(data) else { return "{}" }
        return String(decoding: d, as: UTF8.self)
    }
}

private extension JSONEncoder {
    static var usage: JSONEncoder {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e
    }
}

private extension JSONDecoder {
    static var usage: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}

// MARK: Was gerade zu sehen ist

/// Momentaufnahme der Oberfläche. Aus dem Unterschied zweier Aufnahmen entstehen Seitenwechsel und Aktionen.
struct UsageProbe: Equatable {
    var screen: String
    var readers = 0
    var readerKind: String?
    var story: String?
    var filter = NewsFilter()
    var palette = false
    var quickNote = false

    var area: String { String(screen.split(separator: "›").first ?? Substring(screen)).trimmingCharacters(in: .whitespaces) }
}

extension ReaderTarget.Kind {
    var usageLabel: String {
        switch self {
        case .article: "Artikel"
        case .pdf: "PDF"
        case .video: "Video"
        case .audio: "Podcast"
        case .feed: "Feed"
        }
    }
}

extension AppModel {
    /// Name der Seite für die Nutzungs-Analytik (nur feste Bezeichnungen, keine Inhalte)
    func usageProbe(librarySection: String) -> UsageProbe {
        let screen: String
        if let r = reader {
            screen = "Leser › \(r.kind.usageLabel)"
        } else {
            switch tab {
            case .news: screen = openStoryID == nil ? "News" : "News › Meldung"
            case .lernen: screen = learnPackID != nil ? "Lernen › Lernpaket" : learnCategoryID != nil ? "Lernen › Kategorie" : "Lernen"
            case .bibliothek: screen = "Bibliothek › \(librarySection)"
            default: screen = tab.title
            }
        }
        return UsageProbe(screen: screen, readers: readerStack.count, readerKind: reader?.kind.usageLabel, story: openStoryID,
                          filter: newsFilter, palette: showPalette, quickNote: quickNote)
    }
}

extension UsageLog {
    /// Vergleicht zwei Aufnahmen und zählt, was sich geändert hat
    func observe(_ old: UsageProbe?, _ new: UsageProbe, now: Date = .now) {
        if let old {
            let from = old.area
            if new.readers > old.readers, let k = new.readerKind { action("Öffnen: \(k) (aus \(from))", now: now) }
            if new.readers == old.readers, let s = new.story, s != old.story { action("Meldung öffnen (aus \(from))", now: now) }
            let a = old.filter, b = new.filter
            if b.topic != a.topic, b.topic != nil { action("News-Filter: Thema", now: now) }
            if b.region != a.region, b.region != nil { action("News-Filter: Region", now: now) }
            if b.country != a.country, b.country != nil { action("News-Filter: Land", now: now) }
            if b.length != a.length, b.length != nil { action("News-Filter: Lesezeit", now: now) }
            if b.outlet != a.outlet, b.outlet != nil { action("News-Filter: Zeitung", now: now) }
            if b.feedIDs != a.feedIDs, b.feedIDs != nil { action("News-Filter: Lernpaket", now: now) }
            if b.isEmpty, !a.isEmpty { action("News-Filter zurückgesetzt", now: now) }
            if new.palette, !old.palette { action("Suche ⌘K", now: now) }
            if new.quickNote, !old.quickNote { action("Schnellnotiz", now: now) }
        }
        enter(new.screen, now: now)
    }
}

// MARK: Abschnitte

extension EnvironmentValues {
    /// Seite, auf der eine Ansicht gerade liegt (für die Nutzungs-Analytik)
    @Entry var usageScreen: String? = nil
}

private struct UsageSection: ViewModifier {
    let title: String
    @Environment(\.usageScreen) private var screen
    func body(content: Content) -> some View {
        content.onScrollVisibilityChange(threshold: 0.3) { visible in
            if visible { UsageLog.shared.seen(title, on: screen) }
        }
    }
}

extension View {
    /// Zählt, wie oft dieser Abschnitt ins Bild kommt (einmal pro Seitenbesuch)
    func usageSection(_ title: String) -> some View { modifier(UsageSection(title: title)) }
}
