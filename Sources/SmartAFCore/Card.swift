import Foundation

/// Review state of a card. Same fields as Schicht Habits (`static/core.js` nextReview + `count`/`first`).
public struct Review: Codable, Equatable, Sendable {
    public var interval: Int = 0
    public var ease: Double = 2.5
    public var reps: Int = 0
    public var lapses: Int = 0
    public var due: String?
    public var last: String?
    public var count: Int?
    public var first: String?

    public init(interval: Int = 0, ease: Double = 2.5, reps: Int = 0, lapses: Int = 0,
                due: String? = nil, last: String? = nil, count: Int? = nil, first: String? = nil) {
        self.interval = interval; self.ease = ease; self.reps = reps; self.lapses = lapses
        self.due = due; self.last = last; self.count = count; self.first = first
    }

    enum CodingKeys: String, CodingKey { case interval, ease, reps, lapses, due, last, count, first }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        interval = c.lenientInt(.interval) ?? 0
        ease = c.lenientDouble(.ease) ?? 2.5
        reps = c.lenientInt(.reps) ?? 0
        lapses = c.lenientInt(.lapses) ?? 0
        due = try? c.decodeIfPresent(String.self, forKey: .due)
        last = try? c.decodeIfPresent(String.self, forKey: .last)
        count = c.lenientInt(.count)
        first = try? c.decodeIfPresent(String.self, forKey: .first)
    }
}

/// Covered area of an image card, as fractions (0…1) of the image.
public struct Mask: Codable, Equatable, Sendable {
    public var x: Double, y: Double, w: Double, h: Double
    public var label: String?
}

public enum CardType: String, Codable, CaseIterable, Sendable {
    case fact, article, why, sequence, cloze, image
    public var icon: String {
        switch self { case .fact: "💡"; case .article: "📰"; case .why: "❓"; case .sequence: "🔢"; case .cloze: "🧩"; case .image: "🖼️" }
    }
    public var label: String {
        switch self { case .fact: "Fakt"; case .article: "Artikel"; case .why: "Warum"; case .sequence: "Reihenfolge"; case .cloze: "Lückentext"; case .image: "Bild" }
    }
}

/// A flashcard. Field names match the Firestore documents in users/{uid}/cards so any client
/// (Mac, web, a later Android app) reads and writes the same data.
public struct Card: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var type: CardType
    public var title: String
    public var text: String
    public var url: String
    public var category: String?
    public var created: String?
    public var items: [String]?
    public var image: String?
    public var masks: [Mask]?
    public var fields: [String: String]?
    public var autoTitle: Bool?
    public var review: Review?

    public init(id: String, type: CardType = .fact, title: String = "", text: String = "", url: String = "",
                category: String? = nil, created: String? = nil, items: [String]? = nil, image: String? = nil,
                masks: [Mask]? = nil, fields: [String: String]? = nil, autoTitle: Bool? = nil, review: Review? = nil) {
        self.id = id; self.type = type; self.title = title; self.text = text; self.url = url
        self.category = category; self.created = created; self.items = items; self.image = image
        self.masks = masks; self.fields = fields; self.autoTitle = autoTitle; self.review = review
    }

    enum CodingKeys: String, CodingKey { case id, type, title, text, url, category, created, items, image, masks, fields, autoTitle, review }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        url = (try? c.decodeIfPresent(String.self, forKey: .url)) ?? ""
        let rawType = (try? c.decodeIfPresent(String.self, forKey: .type)) ?? ""
        // normalizeCard: unknown types become "article" with a link, else "fact"
        type = CardType(rawValue: rawType) ?? (url.isEmpty ? .fact : .article)
        category = try? c.decodeIfPresent(String.self, forKey: .category)
        created = try? c.decodeIfPresent(String.self, forKey: .created)
        items = try? c.decodeIfPresent([String].self, forKey: .items)
        image = try? c.decodeIfPresent(String.self, forKey: .image)
        masks = try? c.decodeIfPresent([Mask].self, forKey: .masks)
        fields = try? c.decodeIfPresent([String: String].self, forKey: .fields)
        autoTitle = try? c.decodeIfPresent(Bool.self, forKey: .autoTitle)
        review = try? c.decodeIfPresent(Review.self, forKey: .review)
    }

    /// cardDue: review.due, or the day after it was created
    public var due: String { review?.due ?? DayKey.addDays(created ?? "2000-01-01", 1) }
    public var isNew: Bool { (review?.count ?? 0) == 0 }
    public var categoryKey: String { category ?? "other" }

    /// Text shown as the answer (answerText in Schicht Habits)
    public var answerText: String {
        switch type {
        case .sequence: return (items ?? []).enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        case .cloze: return Cloze.parse(text).filledIn
        case .image:
            let labels = (masks ?? []).enumerated().map { "\($0.offset + 1). \($0.element.label ?? "…")" }.joined(separator: "\n")
            return [labels, text].filter { !$0.isEmpty }.joined(separator: "\n\n")
        default:
            let template = ["Wer", "Was", "Wann", "Warum", "Folge"]
                .compactMap { k -> String? in
                    guard let v = fields?[k]?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return nil }
                    return "\(k): \(v)"
                }.joined(separator: "\n")
            return [template, text].filter { !$0.isEmpty }.joined(separator: "\n\n")
        }
    }

    /// 0…1, how well a card sits (interval of 60+ days = 1)
    public var strength: Double { min(1, log(Double(review?.interval ?? 0) + 1) / log(61)) }
}

extension KeyedDecodingContainer {
    func lenientInt(_ key: Key) -> Int? {
        if let v = try? decodeIfPresent(Int.self, forKey: key) { return v }
        if let v = try? decodeIfPresent(Double.self, forKey: key) { return Int(v.rounded()) }
        return nil
    }
    func lenientDouble(_ key: Key) -> Double? {
        if let v = try? decodeIfPresent(Double.self, forKey: key) { return v }
        if let v = try? decodeIfPresent(Int.self, forKey: key) { return Double(v) }
        return nil
    }
}

public struct CardCategory: Sendable {
    public let key: String, emoji: String, label: String
}

/// CARD_CATEGORIES from Schicht Habits, plus own categories written as "c:Name".
public enum CardCategories {
    public static let builtIn: [CardCategory] = [
        .init(key: "economy", emoji: "💶", label: "Wirtschaft"),
        .init(key: "money", emoji: "💰", label: "Geld & Finanzen"),
        .init(key: "geo", emoji: "🌐", label: "Geopolitik"),
        .init(key: "politics", emoji: "🗳️", label: "Politik"),
        .init(key: "history", emoji: "🏛️", label: "Geschichte"),
        .init(key: "geography", emoji: "🌍", label: "Geographie"),
        .init(key: "science", emoji: "🔬", label: "Wissenschaft"),
        .init(key: "nature", emoji: "🌿", label: "Natur & Umwelt"),
        .init(key: "health", emoji: "🫀", label: "Gesundheit & Körper"),
        .init(key: "mind", emoji: "🧠", label: "Psychologie & Lernen"),
        .init(key: "tech", emoji: "👨‍💻", label: "Tech"),
        .init(key: "aviation", emoji: "✈️", label: "Luftfahrt"),
        .init(key: "law", emoji: "⚖️", label: "Recht & Behörden"),
        .init(key: "everyday", emoji: "🏠", label: "Alltag & Haushalt"),
        .init(key: "safety", emoji: "🛟", label: "Sicherheit & Erste Hilfe"),
        .init(key: "literature", emoji: "📖", label: "Literatur"),
        .init(key: "art", emoji: "🎨", label: "Kunst & Architektur"),
        .init(key: "music", emoji: "🎵", label: "Musik"),
        .init(key: "film", emoji: "🎬", label: "Film & Medien"),
        .init(key: "philosophy", emoji: "🤔", label: "Philosophie"),
        .init(key: "religion", emoji: "🕊️", label: "Religion & Mythen"),
        .init(key: "language", emoji: "🗣️", label: "Sprache"),
        .init(key: "italian", emoji: "🇮🇹", label: "Italienisch"),
        .init(key: "sport", emoji: "⚽", label: "Sport"),
        .init(key: "other", emoji: "✨", label: "Sonstiges"),
    ]

    public static func of(_ key: String?) -> CardCategory {
        if let key, key.hasPrefix("c:"), key.count > 2 { return .init(key: key, emoji: "📌", label: String(key.dropFirst(2))) }
        return builtIn.first { $0.key == key } ?? builtIn.last!
    }
}
