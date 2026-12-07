import Foundation

/// Erkennt anhand fester Namenslisten, welches Land eine Meldung betrifft (keine KI).
enum Region: String, CaseIterable, Identifiable, Codable {
    case europa, nahost, asien, amerika, afrika, ozeanien
    var id: String { rawValue }
    var title: String {
        switch self {
        case .europa: "Europa"
        case .nahost: "Nahost"
        case .asien: "Asien"
        case .amerika: "Amerika"
        case .afrika: "Afrika"
        case .ozeanien: "Ozeanien"
        }
    }
}

struct Country: Identifiable, Hashable, Decodable, Sendable {
    let id: String      // ISO-Code
    let name: String    // deutscher Name
    let region: Region
    /// Kleingeschriebene Wortanfänge (de + en): Land, Hauptstadt, Adjektiv
    let keys: [String]
}

enum Geo {
    /// Länder mit Suchwörtern aus `data/geo.json` (gemeinsam mit der Android-App)
    static let countries: [Country] = SharedData.geo.countries

    static let byID: [String: Country] = Dictionary(uniqueKeysWithValues: countries.map { ($0.id, $0) })

    /// Ein Schlüssel: Wortanfang (z. B. „ukrain“) oder ganzes Wort (in der Liste mit Leerzeichen am Ende, z. B. „uk “).
    struct Key { let text: String; let exact: Bool; let country: String; let words: Int }

    /// Schlüssel nach den ersten 2 Zeichen, damit pro Wort nur wenige verglichen werden
    static let index: [String: [Key]] = {
        var d: [String: [Key]] = [:]
        for c in countries {
            for raw in c.keys {
                let exact = raw.hasSuffix(" ")
                var k = raw.trimmingCharacters(in: .whitespaces)
                while k.hasSuffix(".") { k.removeLast() }
                guard k.count >= 2 else { continue }
                let key = Key(text: k, exact: exact, country: c.id, words: k.split(separator: " ").count)
                d[String(k.prefix(2)), default: []].append(key)
            }
        }
        return d
    }()

    static func tokens(_ text: String) -> [String] {
        var allowed = CharacterSet.letters.union(.decimalDigits)
        allowed.insert(charactersIn: "-.")
        return text.lowercased().components(separatedBy: allowed.inverted).compactMap { t in
            var t = t
            while t.hasSuffix(".") || t.hasSuffix("-") { t.removeLast() }
            while t.hasPrefix(".") || t.hasPrefix("-") { t.removeFirst() }
            return t.isEmpty ? nil : t
        }
    }

    /// Länder, die im Text vorkommen (Treffer am Wortanfang), in Reihenfolge der Häufigkeit.
    static func countries(in text: String) -> [String] {
        let words = tokens(text)
        var count: [String: Int] = [:]
        func check(_ candidate: String, words n: Int) {
            guard let keys = index[String(candidate.prefix(2))] else { return }
            for k in keys where k.words == n {
                if k.exact ? candidate == k.text || candidate.hasPrefix(k.text + "-") : candidate.hasPrefix(k.text) {
                    count[k.country, default: 0] += 1
                }
            }
        }
        for (i, w) in words.enumerated() {
            check(w, words: 1)
            // Teile von Bindestrich-Wörtern („US-Präsident“, „EU-Gipfel“)
            if w.contains("-") { for part in w.split(separator: "-") where part.count >= 2 { check(String(part), words: 1) } }
            if i + 1 < words.count { check(w + " " + words[i + 1], words: 2) }
        }
        return count.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }
}
