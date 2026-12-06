import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Ordnet Meldungen ohne klare Rubrik einem Thema zu. Nutzt Apple Intelligence auf dem Mac,
/// nur zum Sortieren: Das Modell wählt eine Rubrik aus einer festen Liste und schreibt keinen Text.
protocol TopicClassifier: Sendable {
    var isAvailable: Bool { get async }
    func classify(title: String, summary: String) async -> Topic?
}

@MainActor
final class TopicSorter {
    private(set) var cache: [String: String]
    private let classifier: TopicClassifier
    private let defaults: UserDefaults
    private let cacheKey = "aiTopics"
    /// Höchstens so viele neue Meldungen pro Durchgang (der Rest beim nächsten Laden)
    var batchLimit = 120

    init(classifier: TopicClassifier = AppleTopicClassifier(), defaults: UserDefaults = .standard) {
        self.classifier = classifier
        self.defaults = defaults
        cache = defaults.dictionary(forKey: cacheKey) as? [String: String] ?? [:]
    }

    var enabled: Bool {
        get { defaults.object(forKey: "useAppleIntelligence") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "useAppleIntelligence") }
    }

    /// Bekannte Zuordnung für eine Meldung (aus früheren Durchgängen)
    func topic(for story: Story) -> Topic? {
        cache[story.lead.id].flatMap(Topic.init(rawValue:))
    }

    /// Sortiert Meldungen, deren Feeds keine Rubrik haben. Gibt neue Zuordnungen zurück.
    func sort(_ stories: [Story]) async -> [String: Topic] {
        guard enabled, await classifier.isAvailable else { return [:] }
        var result: [String: Topic] = [:]
        let todo = stories.filter { $0.topic == .allgemein && cache[$0.lead.id] == nil }.prefix(batchLimit)
        for s in todo {
            if Task.isCancelled { break }
            let t = await classifier.classify(title: s.lead.title, summary: s.lead.summary) ?? .allgemein
            cache[s.lead.id] = t.rawValue
            if t != .allgemein { result[s.id] = t }
        }
        // Cache klein halten
        if cache.count > 4000 { cache = Dictionary(uniqueKeysWithValues: cache.suffix(2000).map { ($0.key, $0.value) }) }
        defaults.set(cache, forKey: cacheKey)
        return result
    }
}

struct AppleTopicClassifier: TopicClassifier {
    var isAvailable: Bool {
        get async {
            #if canImport(FoundationModels)
            if #available(macOS 26.0, *) { return SystemLanguageModel.default.availability == .available }
            #endif
            return false
        }
    }

    func classify(title: String, summary: String) async -> Topic? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let session = LanguageModelSession(instructions: """
            Du ordnest Nachrichtenmeldungen genau einer Rubrik zu. Antworte nur mit der Rubrik.
            politik: Regierung, Wahlen, Krieg, Diplomatie, Gesellschaft, Justiz.
            wirtschaft: Unternehmen, Börse, Konjunktur, Arbeit, Geld.
            wissenschaft: Forschung, Medizin, Klima, Umwelt, Weltraum.
            technik: Computer, Internet, KI, Software, Geräte.
            kultur: Kunst, Bücher, Film, Musik, Religion, Geschichte.
            sonstiges: Sport, Wetter, Unfälle, Promis, alles andere.
            """)
            let prompt = "Titel: \(title)\nAnriss: \(summary.prefix(300))"
            guard let r = try? await session.respond(to: prompt, generating: TopicChoice.self) else { return nil }
            return r.content.topic
        }
        #endif
        return nil
    }
}

#if canImport(FoundationModels)
@available(macOS 26.0, *)
@Generable
enum TopicChoice {
    case politik, wirtschaft, wissenschaft, technik, kultur, sonstiges

    var topic: Topic {
        switch self {
        case .politik: .politik
        case .wirtschaft: .wirtschaft
        case .wissenschaft: .wissenschaft
        case .technik: .technik
        case .kultur: .kultur
        case .sonstiges: .allgemein
        }
    }
}
#endif
