import Foundation
import NaturalLanguage
import SmartAFCore

/// On-device sentence vectors (NaturalLanguage, no network). Texts are embedded once and cached by key.
@MainActor
final class SemanticIndex {
    static let shared = SemanticIndex()
    private var cache: [String: [Double]] = [:]
    private var embeddings: [NLLanguage: NLEmbedding] = [:]

    func language(of text: String) -> NLLanguage {
        let r = NLLanguageRecognizer()
        r.languageConstraints = [.german, .english]
        r.processString(text)
        return r.dominantLanguage ?? .german
    }

    private func embedding(_ lang: NLLanguage) -> NLEmbedding? {
        if let e = embeddings[lang] { return e }
        let e = NLEmbedding.sentenceEmbedding(for: lang)
        embeddings[lang] = e
        return e
    }

    /// Vector of `text` in the given language model (cached under key + language)
    func vector(_ text: String, key: String, lang: NLLanguage) -> [Double]? {
        let k = "\(lang.rawValue):\(key)"
        if let v = cache[k] { return v }
        let t = String(text.prefix(600))
        guard !t.isEmpty, let v = embedding(lang)?.vector(for: t) else { return nil }
        cache[k] = v
        return v
    }

    /// Nearest candidates to a query text (all embedded with the query's language model)
    func nearest<ID: Hashable>(to query: String, queryKey: String, candidates: [(ID, String)], limit: Int = 3, maxDistance: Double = 0.42) -> [(ID, Double)] {
        let lang = language(of: query)
        guard let q = vector(query, key: queryKey, lang: lang) else { return [] }
        // only texts in the same language: cross-language vectors from one model are noise
        let vecs = candidates.filter { language(of: $0.1) == lang }.compactMap { id, text in vector(text, key: "\(id)", lang: lang).map { (id, $0) } }
        return Vectors.nearest(q, vecs, limit: limit, maxDistance: maxDistance)
    }
}
