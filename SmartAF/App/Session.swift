import Foundation

/// Merkt sich je Website, ob zuletzt Lesemodus oder Webseite genutzt wurde.
enum ViewPreference {
    static let key = "viewModeByHost"

    static func host(_ url: URL) -> String? {
        guard var h = url.host()?.lowercased() else { return nil }
        if h.hasPrefix("www.") { h.removeFirst(4) }
        return h
    }

    static func prefersWeb(_ url: URL, defaults: UserDefaults = .standard) -> Bool {
        guard let h = host(url) else { return false }
        return (defaults.dictionary(forKey: key) as? [String: String])?[h] == "web"
    }

    static func set(web: Bool, for url: URL, defaults: UserDefaults = .standard) {
        guard let h = host(url) else { return }
        var d = (defaults.dictionary(forKey: key) as? [String: String]) ?? [:]
        d[h] = web ? "web" : "reader"
        defaults.set(d, forKey: key)
    }
}

/// Was beim Beenden offen war: Tab, geöffnete Meldung, Lernseite und die offenen Lesestücke.
/// Beim nächsten Start wird genau das wiederhergestellt (Scrollstelle kommt aus dem Leseverlauf).
struct AppSession: Codable, Equatable {
    struct Target: Codable, Equatable {
        let url: URL
        let title: String
        let source: String?
        let kind: String
        let transcriptURL: URL?
    }

    var tab: String
    var openStoryID: String?
    var selectedArticleID: String?
    var learnCategoryID: String?
    var learnPackID: String?
    var readers: [Target]

    static let key = "lastSession"

    static func load(defaults: UserDefaults = .standard) -> AppSession? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(AppSession.self, from: $0) }
    }

    func save(defaults: UserDefaults = .standard) {
        if let d = try? JSONEncoder().encode(self) { defaults.set(d, forKey: Self.key) }
    }

    /// Beim Start mit Testargumenten (z. B. -tab news für Screenshots) nichts wiederherstellen
    static var launchedWithArguments: Bool {
        // Auch nicht in Unit-Tests (die App läuft dort als Testumgebung)
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return true }
        let args = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain).keys
        return args.contains { !$0.hasPrefix("NS") && !$0.hasPrefix("Apple") && !$0.hasPrefix("_") }
    }
}

extension AppModel {
    var session: AppSession {
        AppSession(tab: tab.rawValue, openStoryID: openStoryID, selectedArticleID: selectedArticleID,
                   learnCategoryID: learnCategoryID, learnPackID: learnPackID,
                   readers: readerStack.suffix(5).map {
                       AppSession.Target(url: $0.url, title: $0.title, source: $0.source, kind: $0.kind.rawValue, transcriptURL: $0.transcriptURL)
                   })
    }

    func restore(_ s: AppSession) {
        if let t = Tab(rawValue: s.tab) { tab = t }
        openStoryID = s.openStoryID
        selectedArticleID = s.selectedArticleID
        learnCategoryID = s.learnCategoryID
        learnPackID = s.learnPackID
        readerStack = s.readers.map {
            ReaderTarget(url: $0.url, title: $0.title, source: $0.source, kind: ReaderTarget.Kind(rawValue: $0.kind), transcriptURL: $0.transcriptURL)
        }
    }
}
