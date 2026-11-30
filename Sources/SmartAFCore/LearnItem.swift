import Foundation

/// What kind of thing an item is
public enum ItemFormat: String, Codable, CaseIterable, Sendable {
    case article, video, podcast, wiki, pdf

    public init(from decoder: Decoder) throws {
        self = ItemFormat(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .article
    }
}

/// Where an item is in your learning flow
public enum ItemStatus: String, Codable, CaseIterable, Sendable {
    /// seen in a list, nothing done yet
    case new
    /// "Später": on your list
    case queued
    /// opened / started
    case inProgress
    case done
    /// kept, but out of the way
    case archived
    /// not interesting – never shown again
    case dropped

    public init(from decoder: Decoder) throws {
        self = ItemStatus(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .new
    }

    /// Hidden from the normal lists
    public var isHidden: Bool { self == .archived || self == .dropped }
}

/// One thing to learn from – a Wikipedia article, a feed article, a video or a podcast episode – in one
/// portable shape. Synced (small) via `LearnProgress.items`; full text and transcripts stay in the local cache.
public struct LearnItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    /// Name of the source ("Kurzgesagt", "Wikipedia", "BBC News")
    public var source: String
    /// "youtube" / "feed" / "podcast" / "wikipedia"
    public var sourceKind: String
    public var format: ItemFormat
    public var url: String
    /// Video / podcast length, or reading time (≈ words / 200)
    public var durationMinutes: Int?
    public var topicId: String?
    public var status: ItemStatus
    /// Day it was added to the list (yyyy-MM-dd)
    public var addedAt: String
    /// Scroll position 0…1 for text, seconds for video / podcast
    public var progress: Double
    /// From a subscription source
    public var paid: Bool
    /// Milliseconds since 1970; the newer copy wins when merging
    public var updatedAt: Double
    /// Kept as timeless knowledge: news items that are pinned do not expire after 7 days
    public var pinned: Bool = false

    public init(id: String, title: String, source: String, sourceKind: String, format: ItemFormat, url: String,
                durationMinutes: Int? = nil, topicId: String? = nil, status: ItemStatus = .new, addedAt: String,
                progress: Double = 0, paid: Bool = false, updatedAt: Double = 0) {
        self.id = id; self.title = title; self.source = source; self.sourceKind = sourceKind; self.format = format
        self.url = url; self.durationMinutes = durationMinutes; self.topicId = topicId; self.status = status
        self.addedAt = addedAt; self.progress = progress; self.paid = paid; self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey { case id, title, source, sourceKind, format, url, durationMinutes, topicId, status, addedAt, progress, paid, updatedAt, pinned }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? id
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? ""
        sourceKind = try c.decodeIfPresent(String.self, forKey: .sourceKind) ?? "feed"
        format = try c.decodeIfPresent(ItemFormat.self, forKey: .format) ?? .article
        url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        durationMinutes = try c.decodeIfPresent(Int.self, forKey: .durationMinutes)
        topicId = try c.decodeIfPresent(String.self, forKey: .topicId)
        status = try c.decodeIfPresent(ItemStatus.self, forKey: .status) ?? .new
        addedAt = try c.decodeIfPresent(String.self, forKey: .addedAt) ?? ""
        progress = try c.decodeIfPresent(Double.self, forKey: .progress) ?? 0
        paid = try c.decodeIfPresent(Bool.self, forKey: .paid) ?? false
        updatedAt = try c.decodeIfPresent(Double.self, forKey: .updatedAt) ?? 0
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
    }

    // MARK: mapping

    public static func from(_ f: FeedItem, topicId: String?, day: String, videoSeconds: Int? = nil) -> LearnItem {
        let format: ItemFormat = f.isPodcast ? .podcast : (f.isVideo ? .video : .article)
        let kind = f.isPodcast ? "podcast" : (f.isVideo ? "youtube" : "feed")
        let minutes = Durations.minutes(f, videoSeconds: videoSeconds)?.minutes
        return LearnItem(id: f.id, title: f.title, source: f.sourceName, sourceKind: kind, format: format, url: f.link,
                         durationMinutes: minutes, topicId: topicId, addedAt: day, paid: f.isPaid)
    }

    public static func from(_ a: ArticleSummary, topicId: String?, day: String) -> LearnItem {
        LearnItem(id: "wiki:\(a.enTitle)", title: a.displayTitle, source: "Wikipedia (\(a.lang))", sourceKind: "wikipedia",
                  format: .wiki, url: a.url, durationMinutes: ReadingTime.minutes(text: a.extract), topicId: topicId, addedAt: day)
    }
}

public enum ReadingTime {
    public static let wordsPerMinute = 200

    public static func words(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    /// At least one minute
    public static func minutes(text: String) -> Int { minutes(words: words(text)) }
    public static func minutes(words: Int) -> Int { max(1, Int((Double(words) / Double(wordsPerMinute)).rounded())) }
    public static func minutes(seconds: Int) -> Int { max(1, Int((Double(seconds) / 60).rounded())) }
}

/// How many new things a day are enough ("Heute reicht's")
public enum DailyCap {
    public static let defaultCap = 5

    /// cap 0 = no limit
    public static func reached(learnedToday: Int, cap: Int) -> Bool { cap > 0 && learnedToday >= cap }
    public static func remaining(learnedToday: Int, cap: Int) -> Int? { cap > 0 ? max(0, cap - learnedToday) : nil }
}

/// "Ich habe … Zeit"
public enum TimeBudget: Int, CaseIterable, Codable, Sendable {
    case any = 0, five = 5, fifteen = 15, thirty = 30, hour = 60

    public var label: String {
        switch self {
        case .any: "egal"
        case .five: "5 min"
        case .fifteen: "15 min"
        case .thirty: "30 min"
        case .hour: "60+ min"
        }
    }

    /// Unknown length only fits "egal"; "60+" fits everything with a known length
    public func fits(_ minutes: Int?) -> Bool {
        if self == .any { return true }
        guard let minutes else { return false }
        return self == .hour || minutes <= rawValue
    }
}

/// How long something takes: real length for podcasts and videos (when known), reading time from the full text,
/// otherwise a rough guess for articles (marked as estimated).
public enum Durations {
    /// Sources that publish long reads
    static let longForm = ["Aeon", "The Guardian – The Long Read", "Quanta", "The Economist – Briefing", "Smithsonian", "The Conversation"]
    public static let typicalArticle = 5
    public static let typicalLongRead = 15

    public static func minutes(_ item: FeedItem, videoSeconds: Int? = nil) -> (minutes: Int, estimated: Bool)? {
        if let d = item.duration { return (ReadingTime.minutes(seconds: d), false) }
        if item.isVideo { return videoSeconds.map { (ReadingTime.minutes(seconds: $0), false) } }
        if let w = item.words { return (ReadingTime.minutes(words: w), false) }
        let long = longForm.contains { item.sourceName.hasPrefix($0) }
        return (long ? typicalLongRead : typicalArticle, true)
    }

    /// "lengthSeconds" from a YouTube watch page
    public static func youtubeSeconds(fromPage html: String) -> Int? {
        guard let r = html.range(of: "\"lengthSeconds\":\"(\\d+)\"", options: .regularExpression) else { return nil }
        return Int(html[r].filter(\.isNumber))
    }
}
