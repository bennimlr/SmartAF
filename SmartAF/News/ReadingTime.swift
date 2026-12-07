import SwiftUI
import Observation

/// Lesezeit je Artikel: Wörter im Fließtext der Seite (Absätze), 220 Wörter pro Minute.
/// Seiten mit sehr wenig Text (Bezahlschranke, Video, Liveblog-Anriss) bekommen keine Lesezeit.
enum ReadingTime {
    enum Length: String, CaseIterable, Hashable {
        case kurz, mittel, lang
        var title: String {
            switch self {
            case .kurz: "bis 3 Min."
            case .mittel: "3–10 Min."
            case .lang: "über 10 Min."
            }
        }
        func contains(_ minutes: Int) -> Bool {
            switch self {
            case .kurz: minutes <= 3
            case .mittel: minutes > 3 && minutes <= 10
            case .lang: minutes > 10
            }
        }
    }

    static let wordsPerMinute = 220
    static let minWords = 150

    /// Wörter in <p>-Absätzen, ohne Skripte, Navigation und Fußzeile
    static func words(inHTML html: String) -> Int {
        var s = html
        for tag in ["script", "style", "nav", "footer", "header", "aside", "form", "noscript"] {
            s = s.replacingOccurrences(of: "(?s)<\(tag)\\b[^>]*>.*?</\(tag)>", with: " ", options: [.regularExpression, .caseInsensitive])
        }
        guard let re = try? NSRegularExpression(pattern: "<p\\b[^>]*>(.*?)</p>", options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return 0 }
        var count = 0
        for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
            guard let r = Range(m.range(at: 1), in: s) else { continue }
            let text = Plain.plain(String(s[r]), limit: 100_000)
            let n = text.split { $0.isWhitespace }.count
            if n >= 8 { count += n }   // kurze Absätze sind meist Bildunterschriften oder Hinweise
        }
        return count
    }

    static func minutes(words: Int) -> Int? {
        guard words >= minWords else { return nil }
        return max(1, Int((Double(words) / Double(wordsPerMinute)).rounded()))
    }
}

/// Misst Lesezeiten im Hintergrund (höchstens 6 Seiten gleichzeitig) und merkt sie sich auf der Festplatte.
@MainActor @Observable
final class ReadingTimeStore {
    static let shared = ReadingTimeStore()

    /// Link → Minuten (0 = gemessen, aber keine Lesezeit möglich)
    private(set) var minutes: [String: Int] = [:]
    private var pending = Set<String>()
    private let file: URL?

    init(file: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("SmartAF", isDirectory: true).appendingPathComponent("lesezeit.json")) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let m = try? JSONDecoder().decode([String: Int].self, from: data) { minutes = m }
    }

    func value(_ url: URL) -> Int? { minutes[url.absoluteString].flatMap { $0 > 0 ? $0 : nil } }
    func measured(_ url: URL) -> Bool { minutes[url.absoluteString] != nil }

    func measure(_ urls: [URL]) async {
        let todo = urls.filter { minutes[$0.absoluteString] == nil && !pending.contains($0.absoluteString) }.prefix(150)
        guard !todo.isEmpty else { return }
        todo.forEach { pending.insert($0.absoluteString) }
        var rest = todo.makeIterator()
        await withTaskGroup(of: (String, Int).self) { group in
            for _ in 0..<6 {
                if let u = rest.next() { group.addTask { (u.absoluteString, await Self.fetchMinutes(u) ?? 0) } }
            }
            for await (u, m) in group {
                minutes[u] = m
                pending.remove(u)
                if let n = rest.next() { group.addTask { (n.absoluteString, await Self.fetchMinutes(n) ?? 0) } }
            }
        }
        save()
    }

    nonisolated static func fetchMinutes(_ url: URL) async -> Int? {
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue("Mozilla/5.0 (Macintosh) SmartAF/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
        return ReadingTime.minutes(words: ReadingTime.words(inHTML: String(decoding: data, as: UTF8.self)))
    }

    private func save() {
        guard let file else { return }
        // Nicht unbegrenzt wachsen lassen
        if minutes.count > 5000 { minutes = [:] }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(minutes).write(to: file, options: .atomic)
    }
}

/// „5 Min.“ neben einer Meldung
struct ReadingTimeBadge: View {
    let url: URL
    @State private var store = ReadingTimeStore.shared

    var body: some View {
        if let m = store.value(url) {
            Label("\(m) Min.", systemImage: "clock").font(Theme.sans(11)).foregroundStyle(Theme.faint)
                .help("Geschätzte Lesezeit")
        }
    }
}
