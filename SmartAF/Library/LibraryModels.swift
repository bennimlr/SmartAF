import Foundation
import SwiftData

/// Gespeicherter Artikel, PDF, Video oder Podcast.
@Model
final class SavedItem {
    @Attribute(.unique) var url: String
    var title: String
    var source: String?
    var kind: String
    var savedAt: Date

    init(url: String, title: String, source: String?, kind: String, savedAt: Date = .now) {
        self.url = url
        self.title = title
        self.source = source
        self.kind = kind
        self.savedAt = savedAt
    }

    var target: ReaderTarget? {
        URL(string: url).map { ReaderTarget(url: $0, title: title, source: source, kind: ReaderTarget.Kind(rawValue: kind)) }
    }
}

/// Markierter Textausschnitt, optional mit Notiz. Bei Video und Podcast mit Zeitstempel.
@Model
final class Highlight {
    var id: UUID
    var url: String
    var itemTitle: String
    var source: String?
    var kind: String
    var quote: String
    var note: String
    var timestamp: Double?
    var createdAt: Date

    init(url: String, itemTitle: String, source: String?, kind: String, quote: String, note: String = "", timestamp: Double? = nil, createdAt: Date = .now) {
        self.id = UUID()
        self.url = url
        self.itemTitle = itemTitle
        self.source = source
        self.kind = kind
        self.quote = quote
        self.note = note
        self.timestamp = timestamp
        self.createdAt = createdAt
    }

    var target: ReaderTarget? {
        URL(string: url).map { ReaderTarget(url: $0, title: itemTitle, source: source, kind: ReaderTarget.Kind(rawValue: kind)) }
    }
}

/// Eigene Notiz. Frei, zu einer Seite gehörend, oder als Haftnotiz direkt auf einer Seite.
@Model
final class Note {
    var id: UUID
    var title: String
    var body: String
    var createdAt: Date
    var updatedAt: Date
    /// Farbe des Zettels (NoteColor)
    var color: String = "gelb"
    /// Oben angeheftet
    var pinned: Bool = false
    /// Seite, zu der die Notiz gehört
    var url: String? = nil
    var itemTitle: String? = nil
    /// Haftnotiz: senkrechte Position auf der Seite (0 = oben, 1 = unten)
    var posY: Double? = nil

    init(title: String = "", body: String = "", createdAt: Date = .now) {
        self.id = UUID()
        self.title = title
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = createdAt
    }

    var target: ReaderTarget? { url.flatMap(URL.init(string:)).map { ReaderTarget(url: $0, title: itemTitle ?? "") } }
    var isSticky: Bool { posY != nil }

    var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        let first = body.split(separator: "\n").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        return first.isEmpty ? "Neue Notiz" : String(first.prefix(60))
    }
}

/// Zugriff auf die Bibliothek, testbar ohne UI.
@MainActor
struct Library {
    let context: ModelContext

    static let schema: [any PersistentModel.Type] = [SavedItem.self, Highlight.self, Note.self]

    func isSaved(_ url: URL) -> Bool { saved(url) != nil }

    func saved(_ url: URL) -> SavedItem? {
        let s = url.absoluteString
        return try? context.fetch(FetchDescriptor<SavedItem>(predicate: #Predicate { $0.url == s })).first
    }

    /// Speichern oder wieder entfernen. Gibt zurück, ob es jetzt gespeichert ist.
    @discardableResult
    func toggleSaved(_ t: ReaderTarget) -> Bool {
        if let existing = saved(t.url) {
            context.delete(existing)
            try? context.save()
            return false
        }
        UsageLog.shared.action("Speichern: \(t.kind.usageLabel)")
        context.insert(SavedItem(url: t.url.absoluteString, title: t.title.isEmpty ? (t.url.host() ?? t.url.absoluteString) : t.title, source: t.source, kind: t.kind.rawValue))
        try? context.save()
        return true
    }

    @discardableResult
    func highlight(_ t: ReaderTarget, quote: String, note: String = "", timestamp: Double? = nil) -> Highlight? {
        let q = quote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return nil }
        let h = Highlight(url: t.url.absoluteString, itemTitle: t.title.isEmpty ? (t.url.host() ?? "") : t.title, source: t.source,
                          kind: t.kind.rawValue, quote: String(q.prefix(4000)), note: note, timestamp: timestamp)
        UsageLog.shared.action(timestamp == nil ? "Markieren" : "Markieren (mit Zeitstempel)")
        context.insert(h)
        try? context.save()
        return h
    }

    func highlights(for url: URL) -> [Highlight] {
        let s = url.absoluteString
        return (try? context.fetch(FetchDescriptor<Highlight>(predicate: #Predicate { $0.url == s }, sortBy: [SortDescriptor(\.createdAt)]))) ?? []
    }

    func delete(_ object: any PersistentModel) {
        context.delete(object)
        try? context.save()
    }

    @discardableResult
    func newNote(body: String = "", page: ReaderTarget? = nil, posY: Double? = nil, color: NoteColor = .gelb) -> Note {
        let n = Note(body: body)
        n.color = color.rawValue
        if let page {
            n.url = page.url.absoluteString
            n.itemTitle = page.title.isEmpty ? page.url.host() : page.title
        }
        n.posY = posY
        UsageLog.shared.action(posY != nil ? "Haftnotiz" : page != nil ? "Notiz zur Seite" : "Notiz")
        context.insert(n)
        try? context.save()
        return n
    }

    func notes(for url: URL) -> [Note] {
        let s = url.absoluteString
        return (try? context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.url == s }, sortBy: [SortDescriptor(\.createdAt)]))) ?? []
    }

    func note(id: UUID) -> Note? {
        try? context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first
    }
}

/// Zettelfarben
enum NoteColor: String, CaseIterable, Identifiable {
    case gelb, rosa, blau, gruen, lila
    var id: String { rawValue }
    var name: String {
        switch self { case .gelb: "Gelb"; case .rosa: "Rosa"; case .blau: "Blau"; case .gruen: "Grün"; case .lila: "Lila" }
    }
    /// Hintergrund als Hex (auch für die Haftnotizen auf Webseiten)
    var hex: String {
        switch self { case .gelb: "FFF1A8"; case .rosa: "FFD6E0"; case .blau: "D4E8FF"; case .gruen: "D7F2D0"; case .lila: "E6DBFF" }
    }
    init(_ raw: String) { self = NoteColor(rawValue: raw) ?? .gelb }
}
