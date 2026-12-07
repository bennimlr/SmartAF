import Foundation

/// Rubrik einer Meldung.
enum Topic: String, Codable, CaseIterable, Identifiable {
    case allgemein, politik, wirtschaft, wissenschaft, technik, kultur
    var id: String { rawValue }
    var title: String {
        switch self {
        case .allgemein: "Allgemein"
        case .politik: "Politik"
        case .wirtschaft: "Wirtschaft"
        case .wissenschaft: "Wissenschaft"
        case .technik: "Technik"
        case .kultur: "Kultur"
        }
    }
}

/// Ob ein Feed Inland oder Ausland abdeckt (wenn bekannt).
enum Scope: String, Codable { case national, international }

/// Ein Medium mit Herkunft, Vertrauenswert und politischer Ausrichtung, jeweils mit Beleg.
struct Outlet: Codable, Identifiable, Hashable {
    struct Survey: Codable, Hashable { let trust: Int; let neither: Int?; let distrust: Int?; let basis: String }
    struct Leaning: Codable, Hashable { let value: Double; let label: String; let basis: String }
    struct Reprimands: Codable, Hashable { let count: Int; let year: Int; let basis: String }

    let id: String
    let name: String
    let country: String
    let type: String
    let survey: Survey?
    let leaning: Leaning?
    let reprimands: Reprimands?
    /// Schreibweisen des Namens (zum Zuordnen)
    var match: [String]? = nil
    /// Berichtet über Politik (für die Lesestatistik)
    var political: Bool? = nil
    /// Zugang: "frei", "teilweise" (Plus-Artikel, Zählschranke) oder "abo" (meist Bezahlschranke)
    var access: String? = nil

    var accessLevel: AccessLevel { access.flatMap(AccessLevel.init(rawValue:)) ?? .frei }

    /// Anteil der Befragten, die dem Medium vertrauen (0–100), falls erhoben.
    var trust: Int? { survey?.trust }
}

/// Wie frei ein Medium lesbar ist
enum AccessLevel: String, Codable, CaseIterable, Comparable {
    case frei, teilweise, abo

    var label: String {
        switch self {
        case .frei: "Gratis"
        case .teilweise: "Teils Abo"
        case .abo: "Premium"
        }
    }
    private var rank: Int { switch self { case .frei: 0; case .teilweise: 1; case .abo: 2 } }
    static func < (a: AccessLevel, b: AccessLevel) -> Bool { a.rank < b.rank }
}

/// Eine Quelle für die Belege (Umfrage, Bewertung).
struct Basis: Codable, Hashable { let label: String; let url: String }

struct Feed: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let outlet: String
    let url: URL
    let topic: Topic
    let language: String
    let scope: Scope?
    let paid: Bool?
}

/// Eine einzelne Meldung aus einem Feed.
struct Article: Codable, Identifiable, Hashable {
    /// Der Link, ohne Tracking-Parameter
    let id: String
    let title: String
    let summary: String
    let link: URL
    let published: Date
    let imageURL: URL?
    let feedID: String
    let outletID: String
    let topic: Topic
    let language: String
    let scope: Scope?
    /// Eilmeldung laut Feed-Titel („+++“, „Breaking“, „Eilmeldung“, „Live“)
    var isBreaking: Bool {
        let t = title.lowercased()
        return t.hasPrefix("+++") || t.hasPrefix("eil") || t.contains("breaking") || t.hasPrefix("live:") || t.contains("liveblog") || t.hasPrefix("live ")
    }
}

/// Mehrere Berichte verschiedener Medien über dasselbe Ereignis.
struct Story: Identifiable, Hashable {
    let id: String
    /// Hauptbericht (vom vertrauenswürdigsten Medium), danach die übrigen
    let articles: [Article]
    var lead: Article { articles[0] }
    var outletIDs: [String] { var seen = Set<String>(); return articles.compactMap { seen.insert($0.outletID).inserted ? $0.outletID : nil } }
    var latest: Date { articles.map(\.published).max() ?? lead.published }
    var first: Date { articles.map(\.published).min() ?? lead.published }
    var topic: Topic {
        let specific = articles.map(\.topic).filter { $0 != .allgemein }
        return Dictionary(grouping: specific, by: { $0 }).max { $0.value.count < $1.value.count }?.key ?? .allgemein
    }
}
