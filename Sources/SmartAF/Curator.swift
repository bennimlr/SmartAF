import Foundation
import SmartAFCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Sorts what is already there with Apple's on-device model (free, offline, no API key):
/// topic, learning value and a grouping key per item. It never writes anything that the app shows –
/// the UI only uses its answers to order, filter and group original titles and teasers.
enum Curator {
    /// Checked once per minute at most (the system call is not free and lists ask often)
    @MainActor static var isAvailable: Bool {
        if let c = cached, Date().timeIntervalSince(c.at) < 60 { return c.value }
        let v = checkAvailability()
        cached = (v, Date())
        return v
    }
    @MainActor private static var cached: (value: Bool, at: Date)?

    private static func checkAvailability() -> Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) { return SystemLanguageModel.default.availability == .available }
        #endif
        return false
    }

    /// Labels for one batch (about 20 items). Items the model cannot handle get a neutral label from their
    /// source's topic, so they are not processed again.
    static func label(_ items: [FeedItem], fallbackTopic: @escaping (FeedItem) -> String) async -> [String: ItemLabel] {
        #if canImport(FoundationModels)
        if #available(macOS 26, *), checkAvailability() {
            return await ModelCurator.label(items, fallbackTopic: fallbackTopic)
        }
        #endif
        return [:]
    }

    /// Kontrast-Modus: fixed labels per candidate ("andere Sicht" / "ergänzend" / "gleiche Sicht"); empty if unavailable
    static func perspectives(current: String, candidates: [String]) async -> [Int: String] {
        #if canImport(FoundationModels)
        if #available(macOS 26, *), checkAvailability() {
            return await ModelCurator.perspectives(current: current, candidates: candidates)
        }
        #endif
        return [:]
    }

    /// Optional suggestions for a card from a highlight: gap words (only kept if they are words of the quote)
    /// and a question title. Shown as suggestions that you accept or edit one by one.
    static func suggestCard(quote: String, note: String) async -> (gaps: [String], question: String?) {
        #if canImport(FoundationModels)
        if #available(macOS 26, *), checkAvailability() {
            return await ModelCurator.suggestCard(quote: quote, note: note)
        }
        #endif
        return ([], nil)
    }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
struct CardSuggestion {
    @Guide(description: "1 to 3 key words or short phrases copied exactly from the quote, good to blank out for a cloze card")
    var gapWords: [String]
    @Guide(description: "A short question in the language of the quote whose answer is in the quote")
    var question: String
}

@available(macOS 26, *)
@Generable
struct CuratedItem {
    @Guide(description: "The number of the item in the list")
    var number: Int
    @Guide(description: "Best matching topic id", .anyOf(ModelCurator.topicIDs))
    var topic: String
    @Guide(description: "Learning value: 0 short-lived news, gossip, sports results or ads; 1 ordinary news; 2 background or analysis; 3 timeless explanation", .range(0...3))
    var value: Int
    @Guide(description: "true if it is very basic or extremely niche")
    var offLevel: Bool
    @Guide(description: "2 to 4 lowercase English keywords naming the main subject or story")
    var subject: String
}

@available(macOS 26, *)
@Generable
struct PerspectiveLabel {
    @Guide(description: "The number of the candidate")
    var number: Int
    @Guide(description: "How the candidate relates to the current item", .anyOf(["andere Sicht", "ergänzend", "gleiche Sicht"]))
    var label: String
}

@available(macOS 26, *)
@Generable
struct PerspectiveBatch {
    var items: [PerspectiveLabel]
}

@available(macOS 26, *)
@Generable
struct CuratedBatch {
    var items: [CuratedItem]
}

@available(macOS 26, *)
enum ModelCurator {
    static let topicIDs = Topics.all.map(\.id)

    static let topicHelp: String = [
        "history: history, past events, archaeology",
        "people: biographies, famous people",
        "geography: places, countries, landscapes, travel, climate regions",
        "society: politics, economy, law, society, business",
        "science: physics, chemistry, space, earth science, environment, climate",
        "body: biology, medicine, health, psychology, nutrition",
        "tech: technology, engineering, computers, AI, energy",
        "math: mathematics, logic, statistics",
        "culture: art, music, literature, film, design",
        "philosophy: philosophy, religion, ethics, big questions",
        "everyday: language, everyday life, food, sport, games",
        "news: current events that fit no other topic",
    ].joined(separator: "\n")

    static let instructions = """
    You sort learning material. Each item has a number, a title and a short teaser (German or English).
    For every item return: its number, the best topic id, a learning value from 0 to 3, \
    whether it is very basic or extremely niche, and 2-4 English keywords for its subject.
    Items about the same story or subject must get the same keywords.
    Learning value rules – be strict, most news headlines are 0 or 1:
    0 = sports results, matches, races, athletes, celebrities, crime, accidents, weather, live tickers, entertainment shows, ads
    1 = ordinary daily news, politics of the day, opinion on current events
    2 = in-depth background, analysis, long reads that explain how something works
    3 = timeless explanations: science, history, how the world works
    Sports always go to topic everyday. Daily political news goes to society or news.
    Topic ids:
    \(topicHelp)
    """

    static func perspectives(current: String, candidates: [String]) async -> [Int: String] {
        do {
            let session = LanguageModelSession(instructions: """
            You compare news and learning items. For each numbered candidate decide how it relates to the current item: \
            "andere Sicht" if it takes a different or opposing angle, criticism or another side of the debate; \
            "ergänzend" if it adds other facts or background; "gleiche Sicht" if it says essentially the same.
            """)
            let prompt = "Current item: \(current.prefix(500))\n\nCandidates:\n" + candidates.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
            let r = try await session.respond(to: prompt, generating: PerspectiveBatch.self)
            var out: [Int: String] = [:]
            for l in r.content.items where (1...candidates.count).contains(l.number) { out[l.number - 1] = l.label }
            return out
        } catch {
            return [:]
        }
    }

    static func suggestCard(quote: String, note: String) async -> (gaps: [String], question: String?) {
        do {
            let session = LanguageModelSession(instructions: "You help turn a quote into a flashcard. Only use words that appear in the quote.")
            let r = try await session.respond(to: "Quote: \(quote.prefix(800))\nLearner's note: \(note.prefix(300))", generating: CardSuggestion.self)
            let q = r.content.question.trimmingCharacters(in: .whitespacesAndNewlines)
            return (r.content.gapWords, q.isEmpty ? nil : q)
        } catch {
            return ([], nil)
        }
    }

    static func label(_ items: [FeedItem], fallbackTopic: @escaping (FeedItem) -> String) async -> [String: ItemLabel] {
        guard !items.isEmpty else { return [:] }
        do {
            let session = LanguageModelSession(instructions: instructions)
            let prompt = items.enumerated().map { i, item in
                let teaser = item.summary.prefix(160)
                return "\(i + 1). \(item.title.prefix(140))\(teaser.isEmpty ? "" : " — \(teaser)")"
            }.joined(separator: "\n")
            let response = try await session.respond(to: prompt, generating: CuratedBatch.self)
            var result: [String: ItemLabel] = [:]
            for c in response.content.items {
                let i = c.number - 1
                guard items.indices.contains(i), result[items[i].id] == nil else { continue }
                let topic = topicIDs.contains(c.topic) ? c.topic : fallbackTopic(items[i])
                result[items[i].id] = ItemLabel(topic: topic, value: c.value, offLevel: c.offLevel, subject: c.subject)
            }
            // anything the model skipped: neutral label, so it is not asked again
            for item in items where result[item.id] == nil {
                result[item.id] = ItemLabel(topic: fallbackTopic(item), value: 1)
            }
            return result
        } catch {
            // e.g. guardrails on a news headline: split the batch to isolate the item
            if items.count == 1 { return [items[0].id: ItemLabel(topic: fallbackTopic(items[0]), value: 1)] }
            let mid = items.count / 2
            var left = await label(Array(items[..<mid]), fallbackTopic: fallbackTopic)
            left.merge(await label(Array(items[mid...]), fallbackTopic: fallbackTopic)) { a, _ in a }
            return left
        }
    }
}
#endif
