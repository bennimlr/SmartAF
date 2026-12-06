import Foundation

/// Speichert die zuletzt geladenen Meldungen, damit die App beim Start sofort etwas zeigt.
struct ArticleCache {
    struct Snapshot: Codable { let saved: Date; let articles: [Article] }

    var url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SmartAF", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("articles.json")
    }()

    func read() -> Snapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        return try? dec.decode(Snapshot.self, from: data)
    }

    func write(_ articles: [Article], at date: Date = .now) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        guard let data = try? enc.encode(Snapshot(saved: date, articles: articles)) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
