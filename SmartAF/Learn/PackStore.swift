import Foundation
import Observation

/// Eingefügte Lernpakete: als JSON-Dateien im App-Ordner, plus erledigte Quellen.
@MainActor @Observable
final class PackStore {
    private(set) var packs: [Pack] = []
    private(set) var done: Set<String>
    let dir: URL
    private let doneKey = "packDone"

    init(dir: URL? = nil, defaults: UserDefaults = .standard) {
        self.dir = dir ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SmartAF/Pakete", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.dir, withIntermediateDirectories: true)
        done = Set(defaults.stringArray(forKey: doneKey) ?? [])
        reload()
        // Nur für Screenshots in der CI: SmartAF -installDemoPack YES
        if defaults.bool(forKey: "installDemoPack"), packs.isEmpty,
           let u = Bundle.main.url(forResource: "boerse", withExtension: "json", subdirectory: "data/pakete"),
           let text = try? String(contentsOf: u, encoding: .utf8) {
            _ = try? add(text)
        }
    }

    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        packs = files.filter { $0.pathExtension == "json" }
            .compactMap { try? Pack.parse(String(contentsOf: $0, encoding: .utf8)) }
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    /// Fügt ein Paket hinzu oder ersetzt eines mit derselben ID.
    @discardableResult
    func add(_ text: String) throws -> Pack {
        let p = try Pack.parse(text)
        UsageLog.shared.action("Lernpaket einfügen")
        let data = try JSONEncoder.pretty.encode(p)
        try data.write(to: file(p.id), options: .atomic)
        reload()
        return p
    }

    func remove(_ p: Pack) {
        try? FileManager.default.removeItem(at: file(p.id))
        reload()
    }

    func pack(_ id: String) -> Pack? { packs.first { $0.id == id } }

    var newsFeeds: [Feed] { packs.flatMap(\.newsFeeds) }

    func isDone(_ key: String) -> Bool { done.contains(key) }

    func toggleDone(_ key: String) {
        if done.contains(key) { done.remove(key) } else { done.insert(key) }
        UserDefaults.standard.set(Array(done), forKey: doneKey)
    }

    static func key(_ pack: Pack, _ r: Pack.PackResource) -> String { pack.id + "|" + r.url.absoluteString }

    func progress(_ p: Pack) -> (done: Int, total: Int) {
        let all = p.steps.flatMap(\.resources)
        return (all.filter { isDone(Self.key(p, $0)) }.count, all.count)
    }

    private func file(_ id: String) -> URL {
        let safe = id.lowercased().components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_")).inverted).joined()
        return dir.appendingPathComponent((safe.isEmpty ? "paket" : safe) + ".json")
    }
}

extension JSONEncoder {
    static var pretty: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return e
    }
}
