import Foundation

/// Etwas, das in der App gelesen, angesehen oder angehört wird.
struct ReaderTarget: Identifiable, Hashable {
    enum Kind: String { case article, pdf, video, audio, feed }

    let url: URL
    var title: String
    var source: String?
    var kind: Kind
    /// Transkript-Datei, die ein Podcast mitliefert (VTT, SRT oder JSON)
    var transcriptURL: URL?

    var id: String { url.absoluteString }

    init(url: URL, title: String = "", source: String? = nil, kind: Kind? = nil, transcriptURL: URL? = nil) {
        self.url = url
        self.title = title
        self.source = source
        self.kind = kind ?? Self.guessKind(url)
        self.transcriptURL = transcriptURL
    }

    static func guessKind(_ url: URL) -> Kind {
        if Transcript.youtubeID(url.absoluteString) != nil { return .video }
        let ext = url.pathExtension.lowercased()
        if ext == "pdf" { return .pdf }
        if ["mp3", "m4a", "aac", "ogg", "opus", "wav"].contains(ext) { return .audio }
        if ["rss", "xml", "podcast"].contains(ext) || url.path.contains("/feed") { return .feed }
        return .article
    }

    /// Text aus der ⌘K-Suche als Link deuten („orf.at/…“ wird zu https://orf.at/…)
    static func parse(_ text: String) -> URL? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(" "), t.contains(".") else { return nil }
        if !t.lowercased().hasPrefix("http") { t = "https://" + t }
        guard let u = URL(string: t), let host = u.host(), host.contains(".") else { return nil }
        return u
    }
}
