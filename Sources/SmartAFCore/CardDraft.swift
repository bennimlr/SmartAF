import Foundation

/// Turns a highlight into a Schicht Habits card (same schema as `users/{uid}/cards/{id}`).
/// The text is always your own note plus the verbatim quote; cloze gaps can only be words of that quote.
public enum CardDraft {
    /// Card category in Schicht Habits for a topic page
    public static func category(forTopic id: String?) -> String {
        switch id {
        case "history": "history"
        case "geography": "geography"
        case "society": "politics"
        case "science": "science"
        case "body": "health"
        case "tech": "tech"
        case "culture": "art"
        case "philosophy": "philosophy"
        case "everyday": "everyday"
        default: "other"
        }
    }

    /// Words of the quote as the cloze editor shows them
    public static func words(_ quote: String) -> [String] {
        Highlights.normalized(quote).split(separator: " ").map(String.init)
    }

    /// "Der {{Buchdruck}} veränderte {{Europa}}." – punctuation stays outside the gap
    public static func clozeText(_ quote: String, gaps: Set<Int>) -> String {
        words(quote).enumerated().map { i, w in
            guard gaps.contains(i) else { return w }
            let core = w.trimmingCharacters(in: .punctuationCharacters.union(.symbols))
            guard !core.isEmpty, let r = w.range(of: core) else { return w }
            return String(w[..<r.lowerBound]) + "{{" + core + "}}" + String(w[r.upperBound...])
        }.joined(separator: " ")
    }

    /// Indexes of suggested gap words that really are words of the quote (anything else is dropped)
    public static func gapIndexes(for suggested: [String], in quote: String) -> Set<Int> {
        let ws = words(quote).map { $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols)).lowercased() }
        var out = Set<Int>()
        for s in suggested {
            let parts = Highlights.normalized(s).lowercased().split(separator: " ").map { $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols)) }
            guard !parts.isEmpty else { continue }
            for start in ws.indices where start + parts.count <= ws.count {
                if Array(ws[start..<start + parts.count]) == parts { out.formUnion(start..<start + parts.count); break }
            }
        }
        return out
    }

    public static func text(note: String, quote: String, source: String) -> String {
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !quote.isEmpty else { return "\(n)\n\n— \(source)" }
        return "\(n)\n\n„\(quote)“ — \(source)"
    }

    /// Card id like the web app's: short, lowercase, unique enough
    public static func newID() -> String {
        String(UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(12))
    }

    public static func card(from h: Highlight, type: CardType, title: String, gaps: Set<Int>, today: String, id: String = newID()) -> Card {
        let quote = type == .cloze ? clozeText(h.quote, gaps: gaps) : h.quote
        return Card(id: id, type: type, title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                    text: text(note: h.note, quote: quote, source: h.source), url: h.sourceLink,
                    category: category(forTopic: h.topicId), created: today, autoTitle: type == .cloze && title.isEmpty ? true : nil)
    }
}

/// Obsidian-friendly Markdown: one file per item with front matter, quotes, links / timestamps and your notes
public enum MarkdownExport {
    public static func document(_ highlights: [Highlight], exported: String) -> String {
        guard let first = highlights.first else { return "" }
        func yaml(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        let topic = first.topicId.flatMap(Topics.byID)
        var lines = ["---",
                     "title: \(yaml(first.itemTitle))",
                     "source: \(yaml(first.source))",
                     "url: \(first.url)",
                     "type: \(first.format.rawValue)",
                     "topic: \(yaml(topic?.name ?? ""))",
                     "exported: \(exported)",
                     "tags: [smartaf\(first.topicId.map { ", \($0)" } ?? "")]",
                     "---", "", "# \(first.itemTitle)", "", "Quelle: [\(first.source)](\(first.url))", ""]
        for h in highlights.sorted(by: { ($0.timestamp ?? 0, $0.created) < ($1.timestamp ?? 0, $1.created) }) {
            if !h.quote.isEmpty {
                lines += h.quote.split(separator: "\n").map { "> \($0)" }
            }
            let when = h.timestamp.map { " · \(Transcript.clock($0))" } ?? ""
            lines.append("> — [Zur Stelle](\(h.sourceLink))\(when) · \(h.created)")
            lines.append("")
            lines.append(h.note)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    /// A safe file name from the item title
    public static func fileName(_ title: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|#^[]").union(.newlines).union(.controlCharacters)
        let cleaned = title.components(separatedBy: bad).joined(separator: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return String((cleaned.isEmpty ? "Highlights" : cleaned).prefix(90)) + ".md"
    }
}
