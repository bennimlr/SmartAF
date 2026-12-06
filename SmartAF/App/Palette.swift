import Foundation

/// Ein Eintrag in der ⌘K-Suche.
struct PaletteCommand: Identifiable, Equatable {
    enum Action: Equatable { case open(Tab), openURL(URL) }

    let id: String
    let title: String
    let hint: String
    let shortcut: String?
    let keywords: [String]
    let action: Action

    static var all: [PaletteCommand] {
        Tab.allCases.enumerated().map { i, t in
            PaletteCommand(id: "open-\(t.rawValue)", title: t.title, hint: "öffnen", shortcut: "⌘\(i + 1)",
                           keywords: [t.rawValue], action: .open(t))
        }
    }

    /// Befehle für eine Eingabe: ein eingefügter Link wird zuerst angeboten
    static func results(for query: String) -> [PaletteCommand] {
        var list = filter(all, query: query)
        if let u = ReaderTarget.parse(query) {
            let kind: String
            switch ReaderTarget.guessKind(u) {
            case .video: kind = "Video ansehen"
            case .audio: kind = "Anhören"
            case .pdf: kind = "PDF lesen"
            case .article: kind = "Im Lesemodus öffnen"
            case .feed: kind = "Podcast öffnen"
            }
            list.insert(PaletteCommand(id: "url", title: u.host() ?? u.absoluteString, hint: kind, shortcut: nil, keywords: [], action: .openURL(u)), at: 0)
        }
        return list
    }

    /// Filtert nach allen Wörtern der Eingabe (Groß/Klein und Umlaute egal), Treffer am Wortanfang zuerst.
    static func filter(_ commands: [PaletteCommand], query: String) -> [PaletteCommand] {
        let words = normalize(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return commands }
        let scored: [(PaletteCommand, Int)] = commands.compactMap { c in
            let hay = normalize(([c.title] + c.keywords).joined(separator: " "))
            guard words.allSatisfy({ hay.contains($0) }) else { return nil }
            let prefix = words.contains { w in hay.split(separator: " ").contains { $0.hasPrefix(w) } }
            return (c, prefix ? 0 : 1)
        }
        return scored.enumerated().sorted { ($0.element.1, $0.offset) < ($1.element.1, $1.offset) }.map(\.element.0)
    }

    static func normalize(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .init(identifier: "de")).lowercased()
            .trimmingCharacters(in: .whitespaces)
    }
}

/// Begrüßung je nach Tageszeit.
enum Greeting {
    static func text(hour: Int) -> String {
        switch hour {
        case 5..<11: "Guten Morgen"
        case 11..<18: "Guten Tag"
        case 18..<23: "Guten Abend"
        default: "Gute Nacht"
        }
    }

    /// „SONNTAG, 6. DEZEMBER“
    static func dateLine(_ date: Date, locale: Locale = Locale(identifier: "de_AT")) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
    }
}
