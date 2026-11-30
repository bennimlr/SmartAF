import Foundation

/// Keyword fallback for the News "Thema" filter when the feed section gives no topic.
/// "Politik" only for clearly political stories; music/film goes to "Kultur"; the rest is "Panorama".
public enum NewsTopic {
    static let political = ["wahl", "wahlen", "regierung", "minister", "parlament", "bundestag", "nationalrat", "partei",
                            "koalition", "kanzler", "präsident", "krieg", "nato", "eu-gipfel", "sanktion", "trump", "putin",
                            "selenskyj", "zelensky", "israel", "ukraine", "gaza", "hamas", "election", "government",
                            "parliament", "congress", "senate", "president", "minister", "war", "ceasefire", "waffenruhe"]
    static let culture = ["band", "sänger", "sängerin", "singer", "album", "song", "songs", "hits", "musiker", "musician",
                          "konzert", "concert", "actor", "actress", "schauspieler", "schauspielerin", "oscar", "film",
                          "kino", "movie", "regisseur", "director", "grammy", "rockband", "beach boys"]

    static func words(_ text: String) -> Set<String> {
        // "Beach-Boys-Sänger" counts as itself and as its parts
        let whole = text.lowercased().components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-")).inverted).filter { !$0.isEmpty }
        return Set(whole + whole.filter { $0.contains("-") }.flatMap { $0.split(separator: "-").map(String.init) })
    }

    public static func fallback(title: String, summary: String) -> String {
        let text = (title + " " + summary).lowercased()
        let w = words(text)
        func hit(_ list: [String]) -> Bool { list.contains { $0.contains(" ") ? text.contains($0) : w.contains($0) } }
        if hit(culture) && !hit(political) { return "Kultur" }
        if hit(political) { return "Politik" }
        return "Panorama"
    }
}
