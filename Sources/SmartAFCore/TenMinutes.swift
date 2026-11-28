import Foundation

/// "Ich habe 10 Minuten": a fixed 5-step session – 3 due recall cards, 1 reflection on an older highlight of yours,
/// 1 short read (< 4 min) or a 90-second clip. Everything shown is your own cards / highlights or original sources.
public enum TenMinutes {
    public static let seconds = 600
    public static let cards = 3
    public static let maxReadMinutes = 3

    public enum Step: Equatable, Sendable {
        case card(String)                 // card id
        case reflection(String)           // highlight id
        case read(String)                 // feed item id (article under 4 min)
        case clip(String, Double, Double) // video id, start, end

        public var label: String {
            switch self {
            case .card: "Recall"
            case .reflection: "Reflexion"
            case .read: "Kurz lesen"
            case .clip: "90-Sek-Clip"
            }
        }
    }

    /// Fixed prompt for the reflection step (a template, not generated)
    public static let reflectionPrompt = "Was davon stimmt für dich heute noch – und wo hast du es seitdem gebraucht?"

    public struct ReadCandidate: Sendable {
        public var id: String
        public var minutes: Int?
        public var isVideo: Bool
        public var signal: Double
        public var chapterStart: Double?
        public init(id: String, minutes: Int?, isVideo: Bool, signal: Double, chapterStart: Double? = nil) {
            self.id = id; self.minutes = minutes; self.isVideo = isVideo; self.signal = signal; self.chapterStart = chapterStart
        }
    }

    /// The plan: due cards first (missing ones are left out), the oldest highlight that is at least 3 days old
    /// (rotating by day), then the best short read – or, if there is none, a 90-second clip of a video.
    public static func plan(dueCards: [String], highlights: [Highlight], reads: [ReadCandidate], today: String) -> [Step] {
        var steps: [Step] = dueCards.prefix(cards).map { .card($0) }
        let older = highlights.filter { !$0.deleted && !$0.created.isEmpty && DayKey.diffDays(today, $0.created) >= 3 }
            .sorted { ($0.created, $0.id) < ($1.created, $1.id) }
        if !older.isEmpty {
            let pick = older[abs(DayKey.diffDays(today, "2026-01-01")) % min(older.count, 5)]
            steps.append(.reflection(pick.id))
        }
        let shortReads = reads.filter { !$0.isVideo && ($0.minutes ?? 99) <= maxReadMinutes }.sorted { $0.signal > $1.signal }
        if let r = shortReads.first {
            steps.append(.read(r.id))
        } else if let v = reads.filter(\.isVideo).sorted(by: { $0.signal > $1.signal }).first {
            let s = v.chapterStart ?? 0
            steps.append(.clip(v.id, s, s + 90))
        }
        return steps
    }

    /// "noch 7:42"
    public static func countdown(_ secondsLeft: Int) -> String {
        let s = max(0, secondsLeft)
        return String(format: "noch %d:%02d", s / 60, s % 60)
    }
}
