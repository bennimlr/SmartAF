import XCTest
@testable import SmartAFCore

/// Expected values come from Schicht Habits (static/core.js nextReview), so both apps schedule alike.
final class SRSTests: XCTestCase {
    func testFirstGrades() {
        XCTAssertEqual(SRS.nextReview(nil, grade: .again, today: "2026-11-27").interval, 1)
        XCTAssertEqual(SRS.nextReview(nil, grade: .hard, today: "2026-11-27").interval, 2)
        XCTAssertEqual(SRS.nextReview(nil, grade: .good, today: "2026-11-27").interval, 3)
        XCTAssertEqual(SRS.nextReview(nil, grade: .easy, today: "2026-11-27").interval, 5)
        XCTAssertEqual(SRS.nextReview(nil, grade: .good, today: "2026-11-27").due, "2026-11-30")
    }

    func testGoodChain() {
        var r = SRS.nextReview(nil, grade: .good, today: "2026-01-01")      // 3
        r = SRS.nextReview(r, grade: .good, today: "2026-01-04")            // 7
        XCTAssertEqual(r.interval, 7)
        r = SRS.nextReview(r, grade: .good, today: "2026-01-11")            // round(7*2.5)=18
        XCTAssertEqual(r.interval, 18)
        XCTAssertEqual(r.due, "2026-01-29")
    }

    func testEaseFloorAndRounding() {
        var r = Review(interval: 10, ease: 1.4, reps: 3)
        r = SRS.nextReview(r, grade: .again, today: "2026-01-01")
        XCTAssertEqual(r.ease, 1.3)
        XCTAssertEqual(r.lapses, 1)
        XCTAssertEqual(r.reps, 0)
        let e = SRS.nextReview(Review(interval: 4, ease: 2.5, reps: 2), grade: .easy, today: "2026-01-01")
        XCTAssertEqual(e.interval, 13)   // round(4*2.5*1.3) = 13
        XCTAssertEqual(e.ease, 2.65)
    }

    func testGradedCountsFirst() {
        let c = Card(id: "a", created: "2026-11-20")
        let g = SRS.graded(c, grade: .good, today: "2026-11-27")
        XCTAssertEqual(g.review?.count, 1)
        XCTAssertEqual(g.review?.first, "2026-11-27")
        let g2 = SRS.graded(g, grade: .good, today: "2026-11-30")
        XCTAssertEqual(g2.review?.count, 2)
        XCTAssertEqual(g2.review?.first, "2026-11-27")
    }

    func testQueueLimitsNewAndInterleaves() {
        var cards: [Card] = []
        for i in 0..<15 { cards.append(Card(id: "n\(i)", category: i % 2 == 0 ? "history" : "science", created: "2026-11-0\(i % 9 + 1)")) }
        cards.append(Card(id: "r1", category: "history", created: "2026-10-01", review: Review(interval: 3, reps: 1, due: "2026-11-26", count: 2)))
        let q = SRS.buildQueue(cards, today: "2026-11-27", newLimit: 10)
        XCTAssertEqual(q.reviews, 1)
        XCTAssertEqual(q.fresh, 10)
        XCTAssertEqual(q.heldBack, 5)
        XCTAssertEqual(q.ids.count, 11)
        let filtered = SRS.buildQueue(cards, today: "2026-11-27", categories: ["science"])
        XCTAssertTrue(filtered.ids.allSatisfy { id in cards.first(where: { c in c.id == id })?.category == "science" })
    }
}

final class DayTests: XCTestCase {
    func testAddAndDiff() {
        XCTAssertEqual(DayKey.addDays("2026-12-31", 1), "2027-01-01")
        XCTAssertEqual(DayKey.addDays("2026-03-01", -1), "2026-02-28")
        XCTAssertEqual(DayKey.diffDays("2026-11-27", "2026-11-01"), 26)
    }
}

final class AnswerTests: XCTestCase {
    func testFuzzy() {
        XCTAssertTrue(Answers.fuzzyMatch("slowenien", "Slowenien"))
        XCTAssertTrue(Answers.fuzzyMatch("Slowenein", "Slowenien"))
        XCTAssertFalse(Answers.fuzzyMatch("1990", "1991"))
        XCTAssertTrue(Answers.fuzzyMatch("1992", "1991|1992"))
        XCTAssertTrue(Answers.fuzzyMatch("Strasse", "Straße"))
    }

    func testCloze() {
        let c = Cloze.parse("Der Krieg begann {{1991}} in {{Slowenien}}.")
        XCTAssertEqual(c.answers, ["1991", "Slowenien"])
        XCTAssertEqual(c.filledIn, "Der Krieg begann [1991] in [Slowenien].")
        XCTAssertEqual(c.check(["1991", "x"]).grade, .hard)
        XCTAssertEqual(c.check(["1991", "slowenien"]).grade, .good)
    }

    func testSequence() {
        XCTAssertEqual(Answers.checkSequence([0, 1, 2, 3]).grade, .good)
        XCTAssertEqual(Answers.checkSequence([3, 2, 1, 0]).grade, .again)
        XCTAssertNotEqual(Answers.shuffledOrder(3), [0, 1, 2])
    }
}

final class FirestoreTests: XCTestCase {
    func testDecodeCard() {
        let fields: [String: Any] = [
            "title": ["stringValue": "Mauerfall"], "type": ["stringValue": "fact"], "category": ["stringValue": "history"],
            "created": ["stringValue": "2026-11-01"],
            "review": ["mapValue": ["fields": ["interval": ["integerValue": "7"], "ease": ["doubleValue": 2.35],
                                               "reps": ["integerValue": "2"], "due": ["stringValue": "2026-12-01"]]]],
        ]
        var plain = FirestoreValue.decodeFields(fields)
        plain["id"] = "abc"
        let card = FirestoreValue.typed(Card.self, from: plain)
        XCTAssertEqual(card?.title, "Mauerfall")
        XCTAssertEqual(card?.review?.interval, 7)
        XCTAssertEqual(card?.review?.ease, 2.35)
        XCTAssertEqual(card?.due, "2026-12-01")
    }

    func testUnknownTypeFallsBack() {
        let card = FirestoreValue.typed(Card.self, from: ["id": "x", "type": "weird", "url": "https://a.b"] as [String: Any])
        XCTAssertEqual(card?.type, .article)
    }

    func testFieldPathQuoting() {
        XCTAssertEqual(FirestoreValue.fieldPath(["logs", "2026-11-27", "_reviews"]), "logs.`2026-11-27`._reviews")
        XCTAssertEqual(FirestoreValue.fieldPath(["stats", "retentionCat", "c:Wein"]), "stats.retentionCat.`c:Wein`")
    }

    func testEncodeIntegers() {
        let v = FirestoreValue.encode(["interval": 3, "ease": 2.5] as [String: Any])
        let f = (v["mapValue"] as? [String: Any])?["fields"] as? [String: Any]
        XCTAssertEqual((f?["interval"] as? [String: Any])?["integerValue"] as? String, "3")
        XCTAssertEqual((f?["ease"] as? [String: Any])?["doubleValue"] as? Double, 2.5)
    }
}

final class FeedTests: XCTestCase {
    func testAtom() {
        let xml = """
        <feed xmlns="http://www.w3.org/2005/Atom" xmlns:media="http://search.yahoo.com/mrss/">
        <entry><title>Why bridges stand</title><link rel="alternate" href="https://www.youtube.com/watch?v=abc"/>
        <published>2026-11-20T10:00:00+00:00</published>
        <media:group><media:thumbnail url="https://i.ytimg.com/vi/abc/hqdefault.jpg"/><media:description>How it works</media:description></media:group></entry>
        </feed>
        """
        let items = FeedParser.parse(Data(xml.utf8), sourceName: "Test", isVideo: true)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.link, "https://www.youtube.com/watch?v=abc")
        XCTAssertEqual(items.first?.imageURL, "https://i.ytimg.com/vi/abc/hqdefault.jpg")
        XCTAssertNotNil(items.first?.published)
    }

    func testRSS() {
        let xml = "<rss><channel><item><title>A &amp; B</title><link>https://x.org/a</link><description><![CDATA[<p>Hello <b>world</b></p>]]></description><pubDate>Fri, 27 Nov 2026 08:00:00 +0000</pubDate></item></channel></rss>"
        let items = FeedParser.parse(Data(xml.utf8), sourceName: "X", isVideo: false)
        XCTAssertEqual(items.first?.title, "A & B")
        XCTAssertEqual(items.first?.summary, "Hello world")
    }

    func testChannelID() {
        XCTAssertEqual(YouTube.channelID(fromPage: "...\"externalId\":\"UCsXVk37bltHxD1rDPwtNM8Q\"..."), "UCsXVk37bltHxD1rDPwtNM8Q")
    }

    func testProgressMerge() {
        var a = LearnProgress(); a.markDone("x", day: "2026-11-26")
        var b = LearnProgress(); b.markDone("y", day: "2026-11-27")
        let m = a.merged(with: b)
        XCTAssertEqual(Set(m.done.keys), ["x", "y"])
        XCTAssertEqual(m.streak(today: "2026-11-27"), 2)
    }
}

final class WikipediaTests: XCTestCase {
    func testVitalPrefixesUseCurrentNamingFirst() {
        XCTAssertEqual(Wikipedia.vitalPrefixes(level: 5, section: "History"),
                       ["Vital articles/Level 5/History", "Vital articles/Level/5/History"])
    }

    func testSectionPagesKeepsSubpagesButNotSiblingSections() {
        let found = ["Wikipedia:Vital articles/Level 5/History",
                     "Wikipedia:Vital articles/Level 5/History/Europe",
                     "Wikipedia:Vital articles/Level 5/History and geography"]
        XCTAssertEqual(Wikipedia.sectionPages(found, prefix: "Vital articles/Level 5/History"),
                       ["Wikipedia:Vital articles/Level 5/History", "Wikipedia:Vital articles/Level 5/History/Europe"])
    }

    /// Hits the real Wikipedia API; run with SMARTAF_LIVE=1 swift test
    func testLiveVitalArticles() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SMARTAF_LIVE"] == "1", "live test")
        let titles = try await Wikipedia.vitalArticles(level: 4, section: "History")
        XCTAssertGreaterThan(titles.count, 100)
        let s = try await Wikipedia.summary(title: titles.randomElement()!, lang: "en")
        XCTAssertGreaterThan(s.extract.count, 0)
    }
}

final class DescriptionCleanerTests: XCTestCase {
    func testSponsorLinesAreDropped() {
        let raw = """
        Get 22% off Plaud with code Economics22: https://bit.ly/3abcd

        Why did the Roman Republic collapse into an empire? We look at the economic pressures, the land reforms of the Gracchi and the armies loyal to generals rather than the state.

        95,000+ read our free newsletter
        """
        let r = DescriptionCleaner.clean(raw)
        XCTAssertTrue(r.preview.hasPrefix("Why did the Roman Republic collapse"))
        XCTAssertFalse(r.preview.contains("Plaud"))
    }

    func testGermanPromoAndShopifyOnly() {
        XCTAssertEqual(DescriptionCleaner.preview("Mit dem Code BLACK50 satte 50% Rabatt auf alles!\n\nJetzt sichern"), "")
        XCTAssertEqual(DescriptionCleaner.preview("Read Shopify's latest data on retail trends here: https://shopify.com/report"), "")
        XCTAssertEqual(DescriptionCleaner.preview("95,000+ read our free newsletter"), "")
    }

    func testCleanDescriptionSurvivesAndChaptersAreKept() {
        let raw = """
        Black holes are not completely black: quantum effects near the horizon make them glow very faintly. In this video we explain Hawking radiation step by step.

        00:00 Intro
        03:15 What is a horizon?
        1:02:03 Evaporation

        Sources:
        Hawking, S. (1974) Black hole explosions? Nature
        #physics #space #science
        """
        let r = DescriptionCleaner.clean(raw)
        XCTAssertTrue(r.preview.hasPrefix("Black holes are not completely black"))
        XCTAssertEqual(r.chapters, [Chapter(seconds: 0, title: "Intro"), Chapter(seconds: 195, title: "What is a horizon?"),
                                    Chapter(seconds: 3723, title: "Evaporation")])
        XCTAssertFalse(r.preview.contains("Hawking, S."))
    }

    func testPreviewIsCutAroundThreeHundredChars() {
        let sentence = "The history of the printing press shows how a single technology reshaped religion, science and politics across Europe. "
        let p = DescriptionCleaner.preview(String(repeating: sentence, count: 5))
        XCTAssertLessThanOrEqual(p.count, 302)
        XCTAssertGreaterThan(p.count, 150)
    }

    func testSocialAndHashtagLinesDropped() {
        XCTAssertTrue(DescriptionCleaner.isNoise("Follow us on Instagram and TikTok"))
        XCTAssertTrue(DescriptionCleaner.isNoise("#history #rome #empire"))
        XCTAssertFalse(DescriptionCleaner.isNoise("About 70% of the Earth's surface is covered by water, which shapes the climate."))
    }
}

final class LiveYouTubeTests: XCTestCase {
    /// Real channel feeds; run with SMARTAF_LIVE=1 swift test
    func testLivePreviewsHaveNoPromo() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SMARTAF_LIVE"] == "1", "live test")
        for id in ["UCZ4AMrDcNrfy3X6nsU8-rPg", "UCKGMHVipEvuZudhHD05FOYA", "UCsXVk37bltHxD1rDPwtNM8Q", "UCHnyfMqiRRG1u-2MsSQLbXA"] {
            let (data, _) = try await URLSession.shared.data(from: YouTube.feedURL(channelID: id))
            for item in FeedParser.parse(data, sourceName: id, isVideo: true) {
                print("PREVIEW [\(item.title.prefix(40))]: \(item.summary.prefix(120))")
                XCTAssertFalse(item.summary.contains("http"), item.summary)
                XCTAssertNil(item.summary.range(of: "(?i)\\bcode\\b\\s*[a-z]*\\d", options: .regularExpression), item.summary)
            }
        }
    }
}

final class SourceDecodingTests: XCTestCase {
    func testOldContentSourceJSONStillLoads() throws {
        let old = #"{"kind":"feed","value":"https://example.org/rss","name":"Example","language":"de"}"#
        let s = try JSONDecoder().decode(ContentSource.self, from: Data(old.utf8))
        XCTAssertFalse(s.paid)
        XCTAssertFalse(s.optional)
        XCTAssertEqual(s.language, "de")
    }

    func testPaidRoundTripAndUnknownKind() throws {
        let paid = ContentSource.paid("https://www.ft.com/world?format=rss", "FT – World")
        let back = try JSONDecoder().decode(ContentSource.self, from: JSONEncoder().encode(paid))
        XCTAssertEqual(back, paid)
        XCTAssertTrue(back.paid && back.optional)
        let future = #"{"kind":"newsletter","value":"x","name":"X"}"#
        XCTAssertEqual(try JSONDecoder().decode(ContentSource.self, from: Data(future.utf8)).kind, .feed)
    }

    func testOldProgressJSONStillLoads() throws {
        let old = #"{"seen":{"wiki:Rome":"2026-11-01"},"done":{},"perDay":{},"addedSources":{},"hiddenSources":[],"updatedAt":5}"#
        let p = try JSONDecoder().decode(LearnProgress.self, from: Data(old.utf8))
        XCTAssertEqual(p.seen["wiki:Rome"], "2026-11-01")
        XCTAssertTrue(p.enabledSources.isEmpty)
        XCTAssertNoThrow(try JSONDecoder().decode(LearnProgress.self, from: Data("{}".utf8)))
    }

    func testEnabledSourcesFollowNewerCopy() {
        var a = LearnProgress(); a.enabledSources = ["feed:ft"]; a.updatedAt = 10
        var b = LearnProgress(); b.enabledSources = []; b.updatedAt = 20
        XCTAssertEqual(a.merged(with: b).enabledSources, [])
        XCTAssertEqual(b.merged(with: a).enabledSources, [])
    }

    func testOldFeedItemJSONStillLoads() throws {
        let old = #"{"title":"T","link":"https://x","summary":"","sourceName":"S","isVideo":false}"#
        let item = try JSONDecoder().decode(FeedItem.self, from: Data(old.utf8))
        XCTAssertFalse(item.isPaid)
        XCTAssertFalse(item.isPodcast)
    }

    func testAllBuiltInSourcesAreUniqueAndPaidOnesAreOptional() {
        let all = Topics.all.flatMap(\.sources)
        XCTAssertTrue(all.filter(\.paid).allSatisfy(\.optional))
        for t in Topics.all { XCTAssertEqual(Set(t.sources.map(\.id)).count, t.sources.count, t.id) }
        XCTAssertFalse(Topics.byID("news")!.hasDiscovery)
        XCTAssertTrue(Topics.ofDay("2026-11-27").hasDiscovery)
    }
}

final class PodcastTests: XCTestCase {
    func testEpisodeAudioAndDuration() {
        let rss = """
        <rss xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"><channel><title>P</title>
        <item><title>Folge 1</title><link>https://p.example/1</link><pubDate>Fri, 27 Nov 2026 10:00:00 +0100</pubDate>
        <enclosure url="https://cdn.example/1.mp3" type="audio/mpeg" length="1"/><itunes:duration>1:02:03</itunes:duration>
        <description>In dieser Folge geht es um die Geschichte der Eisenbahn in Europa und warum sie das Reisen für immer verändert hat.</description></item>
        <item><title>Folge 2</title><enclosure url="https://cdn.example/2.m4a" length="1"/><itunes:duration>2700</itunes:duration></item>
        </channel></rss>
        """
        let items = FeedParser.parse(Data(rss.utf8), sourceName: "P", isVideo: false)
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].audioURL, "https://cdn.example/1.mp3")
        XCTAssertEqual(items[0].duration, 3723)
        XCTAssertTrue(items[0].summary.hasPrefix("In dieser Folge"))
        XCTAssertEqual(items[1].link, "https://cdn.example/2.m4a")
        XCTAssertEqual(items[1].duration, 2700)
        XCTAssertEqual(FeedParser.seconds("59:30"), 3570)
        XCTAssertNil(FeedParser.seconds("abc"))
    }

    func testLongFeedsAreCapped() {
        let items = (0..<200).map { "<item><title>E\($0)</title><link>https://e/\($0)</link></item>" }.joined()
        XCTAssertEqual(FeedParser.parse(Data("<rss><channel>\(items)</channel></rss>".utf8), sourceName: "x", isVideo: false).count, FeedParser.maxItems)
    }

    func testITunesResultsNeedAFeed() {
        let json = #"{"results":[{"collectionName":"In Our Time","artistName":"BBC","feedUrl":"https://podcasts.files.bbci.co.uk/b006qykl.rss","artworkUrl100":"https://a/1.jpg"},{"collectionName":"No feed"}]}"#
        let r = PodcastDirectory.parse(Data(json.utf8))
        XCTAssertEqual(r.map(\.name), ["In Our Time"])
        XCTAssertEqual(r.first?.artwork?.absoluteString, "https://a/1.jpg")
        XCTAssertTrue(PodcastDirectory.searchURL("Geschichten aus der Geschichte").absoluteString.contains("media=podcast"))
    }
}

final class CurationTests: XCTestCase {
    func item(_ id: String, _ source: String = "S", daysAgo: Double = 0) -> FeedItem {
        FeedItem(title: id, link: "https://x/\(id)", summary: "", published: Date(timeIntervalSinceNow: -daysAgo * 86400),
                 imageURL: nil, sourceName: source, isVideo: false)
    }

    func testPendingAndBatches() {
        let items = (0..<45).map { item("i\($0)") }
        let labels = ["https://x/i0": ItemLabel(topic: "history", value: 2)]
        let pending = Curation.pending(items + [items[1]], labels: labels)
        XCTAssertEqual(pending.count, 44)
        XCTAssertEqual(Curation.batches(pending).map(\.count), [20, 20, 4])
    }

    func testSubjectKeyIsOrderIndependent() {
        XCTAssertEqual(Curation.subjectKey("Black hole evaporation"), Curation.subjectKey("evaporation of black holes"))
    }

    func testDuplicatesAreGroupedWithOtherOutlets() {
        let a = item("a", "BBC"), b = item("b", "ZDF"), c = item("c", "ORF"), d = item("d", "BBC")
        let labels = ["https://x/a": ItemLabel(topic: "news", value: 1, subject: "german election result"),
                      "https://x/b": ItemLabel(topic: "news", value: 1, subject: "result german election"),
                      "https://x/c": ItemLabel(topic: "science", value: 2, subject: "mars rover"),
                      "https://x/d": ItemLabel(topic: "news", value: 1, subject: "german election result")]
        let g = Curation.groups([a, b, c, d], labels: labels)
        XCTAssertEqual(g.count, 2)
        XCTAssertEqual(g[0].alsoAt, ["ZDF"])
        XCTAssertEqual(g[0].others.count, 2)
    }

    func testSortingAndOnlyWorthwhile() {
        let a = item("a", daysAgo: 0), b = item("b", daysAgo: 1), c = item("c", daysAgo: 2), d = item("d", daysAgo: 3)
        let labels = ["https://x/a": ItemLabel(topic: "news", value: 0),
                      "https://x/b": ItemLabel(topic: "science", value: 3),
                      "https://x/c": ItemLabel(topic: "science", value: 3, offLevel: true)]
        XCTAssertEqual(Curation.sorted([a, b, c, d], labels: labels, onlyWorthwhile: false).map(\.title), ["b", "c", "d", "a"])
        XCTAssertEqual(Curation.sorted([a, b, c, d], labels: labels, onlyWorthwhile: true).map(\.title), ["b"])
    }

    func testDailyPicksBalanceTopicsAndAvoidCovered() {
        var cands: [Curation.Candidate] = []
        for t in ["history", "science", "tech", "news"] {
            for i in 0..<3 { cands.append(.init(item: item("\(t)\(i)"), topic: t, value: 3 - i)) }
        }
        let picks = Curation.dailyPicks(cands, coveredToday: ["science"], isSeen: { $0 == "https://x/history0" }, count: 5)
        XCTAssertEqual(picks.count, 5)
        // one per fresh topic first, best unseen of each
        XCTAssertEqual(Array(picks.prefix(3)).map(\.title).sorted(), ["history1", "news0", "tech0"])
        // the covered topic only appears after fresh topics ran out of first-round picks
        XCTAssertFalse(picks.prefix(3).contains { $0.title.hasPrefix("science") })
        XCTAssertFalse(picks.contains { $0.title == "history0" })
    }
}

final class LearnItemTests: XCTestCase {
    func testMappingFromFeedPodcastAndWiki() {
        var pod = FeedItem(title: "Folge", link: "https://p/1", summary: "", published: nil, imageURL: nil, sourceName: "BR radioWissen", isVideo: false)
        pod.audioURL = "https://p/1.mp3"; pod.duration = 1500
        let p = LearnItem.from(pod, topicId: "science", day: "2026-11-27")
        XCTAssertEqual(p.format, .podcast)
        XCTAssertEqual(p.durationMinutes, 25)
        XCTAssertEqual(p.sourceKind, "podcast")
        XCTAssertEqual(p.status, .new)

        let v = LearnItem.from(FeedItem(title: "V", link: "https://yt/v", summary: "", published: nil, imageURL: nil, sourceName: "Kurzgesagt", isVideo: true), topicId: nil, day: "d")
        XCTAssertEqual(v.format, .video)

        let a = ArticleSummary(title: "Rom", displayTitle: "Rom", description: nil, extract: String(repeating: "wort ", count: 400),
                               thumbnail: nil, url: "https://de.wikipedia.org/wiki/Rom", lang: "de", enTitle: "Rome")
        let w = LearnItem.from(a, topicId: "history", day: "d")
        XCTAssertEqual(w.id, "wiki:Rome")
        XCTAssertEqual(w.format, .wiki)
        XCTAssertEqual(w.durationMinutes, 2)
    }

    func testReadingTimeAndCap() {
        XCTAssertEqual(ReadingTime.minutes(words: 0), 1)
        XCTAssertEqual(ReadingTime.minutes(words: 1000), 5)
        XCTAssertEqual(ReadingTime.minutes(seconds: 89), 1)
        XCTAssertEqual(ReadingTime.minutes(seconds: 3600), 60)
        XCTAssertFalse(DailyCap.reached(learnedToday: 4, cap: 5))
        XCTAssertTrue(DailyCap.reached(learnedToday: 5, cap: 5))
        XCTAssertFalse(DailyCap.reached(learnedToday: 50, cap: 0))
        XCTAssertEqual(DailyCap.remaining(learnedToday: 2, cap: 5), 3)
    }

    func testStatusChangesAndDoneCounts() {
        var p = LearnProgress()
        let item = LearnItem(id: "x", title: "X", source: "S", sourceKind: "feed", format: .article, url: "https://x", addedAt: "")
        p.setStatus(item, .queued, day: "2026-11-27", now: 1)
        XCTAssertEqual(p.status("x"), .queued)
        XCTAssertEqual(p.items["x"]?.addedAt, "2026-11-27")
        p.setStatus(item, .done, day: "2026-11-27", now: 2)
        XCTAssertEqual(p.status("x"), .done)
        XCTAssertEqual(p.perDay["2026-11-27"], 1)
        // marking done again does not count twice
        p.markDone("x", day: "2026-11-27")
        XCTAssertEqual(p.perDay["2026-11-27"], 1)
        // items done before the list existed
        p.done["old"] = "2026-11-01"
        XCTAssertEqual(p.status("old"), .done)
        XCTAssertEqual(p.status("unknown"), .new)
    }

    func testMergeNewestItemWins() {
        let base = LearnItem(id: "x", title: "X", source: "S", sourceKind: "feed", format: .article, url: "u", addedAt: "d")
        var a = LearnProgress(); var b = LearnProgress()
        var ia = base; ia.status = .queued; ia.updatedAt = 10; a.items["x"] = ia
        var ib = base; ib.status = .archived; ib.updatedAt = 20; b.items["x"] = ib
        var only = base; only.id = "y"; only.status = .inProgress; only.progress = 0.4; only.updatedAt = 5; a.items["y"] = only
        let m = a.merged(with: b)
        XCTAssertEqual(m.items["x"]?.status, .archived)
        XCTAssertEqual(m.items["y"]?.progress, 0.4)
        XCTAssertEqual(b.merged(with: a).items["x"]?.status, .archived)
    }

    func testProgressRoundTripAndPruning() throws {
        var p = LearnProgress()
        for i in 0..<(LearnProgress.maxItems + 10) {
            let it = LearnItem(id: "i\(i)", title: "", source: "", sourceKind: "feed", format: .article, url: "", addedAt: "d")
            p.setStatus(it, i < 5 ? .queued : .done, day: "d", now: Double(i))
        }
        XCTAssertEqual(p.items.count, LearnProgress.maxItems)
        XCTAssertEqual(p.items["i0"]?.status, .queued, "open items are never pruned")
        let back = try JSONDecoder().decode(LearnProgress.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(back.items.count, p.items.count)
        let unknown = #"{"items":{"z":{"id":"z","status":"someday","format":"hologram"}}}"#
        let u = try JSONDecoder().decode(LearnProgress.self, from: Data(unknown.utf8))
        XCTAssertEqual(u.items["z"]?.status, .new)
        XCTAssertEqual(u.items["z"]?.format, .article)
    }
}

final class TimeBudgetTests: XCTestCase {
    func testFits() {
        XCTAssertTrue(TimeBudget.any.fits(nil))
        XCTAssertFalse(TimeBudget.five.fits(nil))
        XCTAssertTrue(TimeBudget.five.fits(5))
        XCTAssertFalse(TimeBudget.five.fits(6))
        XCTAssertTrue(TimeBudget.thirty.fits(25))
        XCTAssertTrue(TimeBudget.hour.fits(140))
    }

    func testDurations() {
        var pod = FeedItem(title: "P", link: "p", summary: "", published: nil, imageURL: nil, sourceName: "X", isVideo: false)
        pod.audioURL = "a.mp3"; pod.duration = 1800
        XCTAssertEqual(Durations.minutes(pod)?.minutes, 30)
        XCTAssertEqual(Durations.minutes(pod)?.estimated, false)
        let video = FeedItem(title: "V", link: "v", summary: "", published: nil, imageURL: nil, sourceName: "Kurzgesagt", isVideo: true)
        XCTAssertNil(Durations.minutes(video))
        XCTAssertEqual(Durations.minutes(video, videoSeconds: 610)?.minutes, 10)
        var full = FeedItem(title: "A", link: "a", summary: "", published: nil, imageURL: nil, sourceName: "Quanta Magazine", isVideo: false)
        full.words = 2400
        XCTAssertEqual(Durations.minutes(full)?.minutes, 12)
        full.words = nil
        XCTAssertEqual(Durations.minutes(full)?.minutes, Durations.typicalLongRead)
        XCTAssertEqual(Durations.minutes(full)?.estimated, true)
        let news = FeedItem(title: "N", link: "n", summary: "", published: nil, imageURL: nil, sourceName: "BBC News", isVideo: false)
        XCTAssertEqual(Durations.minutes(news)?.minutes, Durations.typicalArticle)
        XCTAssertEqual(Durations.youtubeSeconds(fromPage: #"…"videoId":"x","lengthSeconds":"754","keywords"…"#), 754)
    }

    func testFullTextWordCount() {
        let words = String(repeating: "Wort ", count: 600)
        let rss = "<rss xmlns:content=\"http://purl.org/rss/1.0/modules/content/\"><channel><item><title>T</title><link>https://t</link><description>Kurz</description><content:encoded><![CDATA[<p>\(words)</p>]]></content:encoded></item></channel></rss>"
        let item = FeedParser.parse(Data(rss.utf8), sourceName: "Q", isVideo: false).first
        XCTAssertEqual(item?.words, 600)
        XCTAssertEqual(item?.summary, "Kurz")
    }
}

final class TranscriptTests: XCTestCase {
    func testJSON3AndMerging() {
        let json = #"{"events":[{"tStartMs":0,"dDurationMs":2000,"segs":[{"utf8":"Hello"},{"utf8":" there"}]},{"tStartMs":1500,"segs":[{"utf8":"everyone."}]},{"tStartMs":4000,"segs":[{"utf8":"\n"}]},{"tStartMs":5000,"segs":[{"utf8":"Next sentence"}]}]}"#
        let lines = Transcript.parseJSON3(Data(json.utf8))
        XCTAssertEqual(lines, [TranscriptLine(start: 0, text: "Hello there everyone."), TranscriptLine(start: 5, text: "Next sentence")])
        XCTAssertEqual(Transcript.current(lines, at: 3), 0)
        XCTAssertEqual(Transcript.current(lines, at: 6), 1)
        XCTAssertEqual(Transcript.search(lines, "NEXT").count, 1)
        XCTAssertEqual(Transcript.search(lines, "").count, 2)
    }

    func testXMLFormats() {
        let xml = #"<transcript><text start="1.5" dur="2">It&amp;#39;s here.</text><text start="4" dur="1">Second.</text></transcript>"#
        let lines = Transcript.parseXML(xml)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].start, 1.5)
        let srv3 = #"<timedtext><body><p t="2000" d="1000">Eins.</p><p t="3500">Zwei.</p></body></timedtext>"#
        XCTAssertEqual(Transcript.parse(Data(srv3.utf8)).map(\.start), [2, 3.5])
    }

    func testYouTubeIDsAndClock() {
        XCTAssertEqual(Transcript.youtubeID("https://www.youtube.com/watch?v=abc123XYZ_-"), "abc123XYZ_-")
        XCTAssertEqual(Transcript.youtubeID("https://youtu.be/abc123"), "abc123")
        XCTAssertEqual(Transcript.youtubeID("https://www.youtube.com/shorts/xyz"), "xyz")
        XCTAssertNil(Transcript.youtubeID("https://example.org/"))
        XCTAssertEqual(Transcript.clock(3723), "1:02:03")
        XCTAssertEqual(Transcript.clock(65), "1:05")
    }

    func testPodcastChapters() {
        let json = #"{"version":"1.2.0","chapters":[{"startTime":0,"title":"Intro"},{"startTime":95.5,"title":"Thema"},{"startTime":300,"title":"hidden","toc":false}]}"#
        XCTAssertEqual(PodcastChapters.parse(Data(json.utf8)), [Chapter(seconds: 0, title: "Intro"), Chapter(seconds: 95, title: "Thema")])
        let rss = #"<rss xmlns:podcast="https://podcastindex.org/namespace/1.0"><channel><item><title>F</title><enclosure url="https://a/1.mp3" type="audio/mpeg"/><podcast:chapters url="https://a/1.json" type="application/json+chapters"/></item></channel></rss>"#
        XCTAssertEqual(FeedParser.parse(Data(rss.utf8), sourceName: "P", isVideo: false).first?.chaptersURL, "https://a/1.json")
    }
}

final class HiddenElementsTests: XCTestCase {
    func testAddRemoveCapAndCSS() {
        XCTAssertEqual(HiddenElements.site("www.FT.com"), "ft.com")
        var m: [String: [String]] = [:]
        m = HiddenElements.adding("#cookie-banner", site: "ft.com", to: m)
        m = HiddenElements.adding("#cookie-banner", site: "ft.com", to: m)
        m = HiddenElements.adding("div.promo > aside", site: "ft.com", to: m)
        XCTAssertEqual(m["ft.com"], ["#cookie-banner", "div.promo > aside"])
        // no CSS injection
        XCTAssertEqual(HiddenElements.adding("a{} body", site: "ft.com", to: m), m)
        XCTAssertEqual(HiddenElements.adding("x", site: "", to: m), m)
        for i in 0..<150 { m = HiddenElements.adding("#e\(i)", site: "nyt.com", to: m) }
        XCTAssertEqual(m["nyt.com"]?.count, HiddenElements.maxPerSite)
        XCTAssertEqual(m["nyt.com"]?.last, "#e149")
        m = HiddenElements.removing("#cookie-banner", site: "ft.com", from: m)
        XCTAssertEqual(m["ft.com"], ["div.promo > aside"])
        m = HiddenElements.removing(nil, site: "ft.com", from: m)
        XCTAssertNil(m["ft.com"])
        XCTAssertEqual(HiddenElements.css(["#a", ".b > c"]), "#a { display: none !important; }\n.b > c { display: none !important; }")
    }

    func testSyncedWithProgress() throws {
        var a = LearnProgress(); a.hiddenSelectors = ["ft.com": ["#x"]]; a.updatedAt = 30
        let b = LearnProgress()
        XCTAssertEqual(a.merged(with: b).hiddenSelectors["ft.com"], ["#x"])
        let back = try JSONDecoder().decode(LearnProgress.self, from: JSONEncoder().encode(a))
        XCTAssertEqual(back.hiddenSelectors, a.hiddenSelectors)
    }
}

final class SourceCatalogTests: XCTestCase {
    func testTopicOverrideMovesSourceAndBack() {
        var p = LearnProgress()
        let bbcBusiness = SourceCatalog.entries(p).first { $0.source.name == "BBC – Business" }!
        XCTAssertEqual(bbcBusiness.topicId, "society")
        SourceCatalog.setTopic("news", for: bbcBusiness, in: &p)
        XCTAssertEqual(p.topicOverrides[bbcBusiness.id], "news")
        XCTAssertTrue(SourceCatalog.sources(for: "news", p).contains { $0.id == bbcBusiness.id })
        XCTAssertFalse(SourceCatalog.sources(for: "society", p).contains { $0.id == bbcBusiness.id })
        let moved = SourceCatalog.entries(p).first { $0.id == bbcBusiness.id }!
        SourceCatalog.setTopic("society", for: moved, in: &p)
        XCTAssertNil(p.topicOverrides[bbcBusiness.id], "back to its own topic removes the override")
    }

    func testOverridesMergeFromNewerCopyAndRestoreKeepsOwn() throws {
        var a = LearnProgress(); a.topicOverrides = ["feed:x": "news"]; a.updatedAt = 1
        var b = LearnProgress(); b.topicOverrides = ["feed:y": "science"]; b.updatedAt = 2
        XCTAssertEqual(a.merged(with: b).topicOverrides, ["feed:y": "science"])
        XCTAssertEqual(try JSONDecoder().decode(LearnProgress.self, from: JSONEncoder().encode(b)).topicOverrides, b.topicOverrides)

        var p = LearnProgress()
        let own = ContentSource.feed("https://own.example/rss", "Own")
        p.addedSources["science"] = [own]
        p.topicOverrides = [own.id: "history", "feed:https://feeds.bbci.co.uk/news/rss.xml": "science"]
        p.hiddenSources = ["feed:https://feeds.bbci.co.uk/news/rss.xml"]
        p.enabledSources = ["feed:https://www.ft.com/world?format=rss"]
        SourceCatalog.restoreDefaults(&p)
        XCTAssertEqual(p.topicOverrides, [own.id: "history"])
        XCTAssertTrue(p.hiddenSources.isEmpty && p.enabledSources.isEmpty)
        XCTAssertEqual(p.addedSources["science"], [own])
    }

    func testDetectInput() {
        XCTAssertEqual(SourceCatalog.detect("@kurzgesagt"), .youtubeHandle("kurzgesagt"))
        XCTAssertEqual(SourceCatalog.detect("https://www.youtube.com/@veritasium/videos"), .youtubeHandle("veritasium"))
        XCTAssertEqual(SourceCatalog.detect("https://www.youtube.com/channel/UCsXVk37bltHxD1rDPwtNM8Q"), .youtubeChannel("UCsXVk37bltHxD1rDPwtNM8Q"))
        XCTAssertEqual(SourceCatalog.detect("https://www.youtube.com/feeds/videos.xml?channel_id=UCabc"), .youtubeChannel("UCabc"))
        XCTAssertEqual(SourceCatalog.detect("https://aeon.co/feed.rss"), .feed(URL(string: "https://aeon.co/feed.rss")!))
        XCTAssertEqual(SourceCatalog.detect("quantamagazine.org/feed/"), .feed(URL(string: "https://quantamagazine.org/feed/")!))
        XCTAssertEqual(SourceCatalog.detect("Geschichten aus der Geschichte"), .search("Geschichten aus der Geschichte"))
        XCTAssertNil(SourceCatalog.detect("   "))
        XCTAssertEqual(SourceCatalog.feedTitle(Data("<rss><channel><title><![CDATA[Quanta Magazine]]></title>".utf8)), "Quanta Magazine")
    }

    func testOPMLRoundTripAndImport() {
        var p = LearnProgress()
        p.addedSources["history"] = [.pod("https://pod.example/feed.xml", "Mein Podcast", "de"), .yt("UCsXVk37bltHxD1rDPwtNM8Q", "Kanal")]
        let xml = SourceCatalog.opml(SourceCatalog.entries(p), channelIDs: Topics.knownChannelIDs)
        XCTAssertTrue(xml.contains("xmlUrl=\"https://www.youtube.com/feeds/videos.xml?channel_id=UCsXVk37bltHxD1rDPwtNM8Q\""))
        XCTAssertTrue(xml.contains("smartafPaid=\"true\""))
        let parsed = SourceCatalog.parseOPML(Data(xml.utf8))
        XCTAssertEqual(parsed.count, SourceCatalog.entries(p).count)
        let pod = parsed.first { $0.source.value == "https://pod.example/feed.xml" }
        XCTAssertEqual(pod?.source.kind, .podcast)
        XCTAssertEqual(pod?.topicId, "history")
        XCTAssertEqual(pod?.source.language, "de")
        // importing into a fresh copy adds only what is not built in already
        var fresh = LearnProgress()
        XCTAssertEqual(SourceCatalog.importSources(parsed, into: &fresh), 2)
        XCTAssertEqual(SourceCatalog.importSources(parsed, into: &fresh), 0)
    }

    func testForeignOPML() {
        let feedly = """
        <?xml version="1.0"?><opml version="1.0"><body>
        <outline text="Geschichte" title="Geschichte"><outline type="rss" text="History Blog" xmlUrl="https://hist.example/rss"/></outline>
        <outline text="Tech"><outline type="rss" text="Some Tech" xmlUrl="https://tech.example/atom"/></outline>
        <outline type="rss" text="Loose" xmlUrl="https://loose.example/rss"/>
        <outline type="rss" text="A channel" xmlUrl="https://www.youtube.com/feeds/videos.xml?channel_id=UCzzz"/>
        </body></opml>
        """
        let r = SourceCatalog.parseOPML(Data(feedly.utf8))
        XCTAssertEqual(r.map(\.topicId), ["history", "news", "news", "news"])
        XCTAssertEqual(r[3].source.kind, .youtube)
        XCTAssertEqual(r[3].source.value, "UCzzz")
    }

    func testPublishers() {
        let ft = Topics.all.flatMap(\.sources).first { $0.value.contains("ft.com/world") }!
        XCTAssertEqual(Publisher.of(ft)?.name, "Financial Times")
        XCTAssertTrue(Topics.all.flatMap(\.sources).filter(\.paid).allSatisfy { Publisher.of($0) != nil }, "every paid source has a publisher")
        let p = Publisher.of(ft)!
        XCTAssertEqual(p.session(cookies: []), .none)
        XCTAssertEqual(p.session(cookies: [("spoor-id", ".ft.com"), ("x", ".nytimes.com")]), .cookies(1))
        XCTAssertEqual(p.session(cookies: [("FTSession_s", ".ft.com")]), .loggedIn)
        XCTAssertFalse(p.owns(cookieDomain: "notft.com"))
        // the real cookie names found in SmartAF's store after logging in (names only)
        let economist = Publisher.all.first { $0.domain == "economist.com" }!
        XCTAssertEqual(economist.session(cookies: [("fcx_user", ".economist.com"), ("_ga", ".economist.com")]), .loggedIn)
        XCTAssertEqual(economist.session(cookies: [("_ga", ".economist.com")]), .cookies(1))
        XCTAssertEqual(p.session(cookies: [("FTSession_s", ".ft.com"), ("__cf_bm", ".accounts.ft.com")]), .loggedIn)
    }
}

final class HighlightTests: XCTestCase {
    let text = "Die Druckerpresse veränderte Europa. Sie verbreitete „neue Ideen“ schnell –\nund billig."

    func testQuoteMustBeVerbatim() {
        XCTAssertTrue(Highlights.isVerbatim("veränderte Europa.", in: text))
        XCTAssertTrue(Highlights.isVerbatim("verbreitete \"neue Ideen\" schnell - und billig", in: text), "quotes, dashes and line breaks are not differences")
        XCTAssertFalse(Highlights.isVerbatim("veränderte ganz Europa", in: text))
        XCTAssertFalse(Highlights.isVerbatim("", in: text))
        XCTAssertFalse(Highlights.isVerbatim("Europa veränderte", in: text))
    }

    func testProblems() {
        XCTAssertNotNil(Highlights.problem(quote: "veränderte Europa", note: "", timestamp: nil, sourceText: text), "note is required")
        XCTAssertNil(Highlights.problem(quote: "veränderte Europa", note: "Buchdruck = Wissen für alle", timestamp: nil, sourceText: text))
        XCTAssertNotNil(Highlights.problem(quote: "erfunden", note: "meine Notiz", timestamp: nil, sourceText: text), "not in the text")
        XCTAssertNotNil(Highlights.problem(quote: "veränderte Europa", note: "meine Notiz", timestamp: nil, sourceText: nil), "no source text to check")
        XCTAssertNil(Highlights.problem(quote: "", note: "Wichtige Stelle", timestamp: 754, sourceText: nil), "timestamp only is fine")
        XCTAssertNotNil(Highlights.problem(quote: "", note: "Wichtige Stelle", timestamp: nil, sourceText: text))
    }

    func testLinks() {
        XCTAssertEqual(Highlights.link(url: "https://www.youtube.com/watch?v=abc", quote: "x", timestamp: 123.7, format: .video),
                       "https://www.youtube.com/watch?v=abc&t=123s")
        XCTAssertEqual(Highlights.link(url: "https://pod.example/ep1", quote: "", timestamp: 60, format: .podcast), "https://pod.example/ep1#t=60")
        XCTAssertEqual(Highlights.link(url: "https://a.example/x#top", quote: "kurzes Zitat", timestamp: nil, format: .article),
                       "https://a.example/x#:~:text=kurzes%20Zitat")
        let long = Highlights.textFragment("one two three four five six seven eight nine ten")
        XCTAssertEqual(long, "one%20two%20three%20four,seven%20eight%20nine%20ten")
        XCTAssertEqual(Highlights.textFragment("Kosten, Nutzen & mehr"), "Kosten%2C%20Nutzen%20%26%20mehr")
    }

    func testVisibleSearchMergeAndPrune() throws {
        var a = LearnProgress()
        let h1 = Highlight(id: "1", itemId: "i", itemTitle: "Rom", source: "Wikipedia", url: "u", format: .wiki, quote: "Senat", note: "Machtzentrum", created: "d", updatedAt: 10)
        let h2 = Highlight(id: "2", itemId: "j", itemTitle: "Mars", source: "BBC", url: "u", format: .article, quote: "Rover", note: "Landung", created: "d", updatedAt: 20)
        a.highlights = ["1": h1, "2": h2]
        XCTAssertEqual(Highlights.visible(a.highlights).map(\.id), ["2", "1"])
        XCTAssertEqual(Highlights.visible(a.highlights, search: "macht").map(\.id), ["1"])
        // deleted on the other device later → stays deleted
        var b = LearnProgress()
        var gone = h1; gone.deleted = true; gone.quote = ""; gone.note = ""; gone.updatedAt = 30
        b.highlights = ["1": gone]
        let m = a.merged(with: b)
        XCTAssertEqual(Highlights.visible(m.highlights).map(\.id), ["2"])
        XCTAssertEqual(try JSONDecoder().decode(LearnProgress.self, from: JSONEncoder().encode(m)).highlights, m.highlights)
        var many: [String: Highlight] = [:]
        for i in 0..<(Highlights.maxCount + 5) {
            many["\(i)"] = Highlight(id: "\(i)", itemId: "x", itemTitle: "", source: "", url: "", format: .article, quote: "q", note: "n",
                                     created: "d", updatedAt: Double(i), deleted: i < 3)
        }
        let p = Highlights.pruned(many)
        XCTAssertEqual(p.count, Highlights.maxCount)
        XCTAssertNil(p["0"], "tombstones go first")
        XCTAssertNil(p["4"], "then the oldest highlights")
        XCTAssertNotNil(p["5"])
    }
}

final class CardDraftTests: XCTestCase {
    let h = Highlight(id: "h1", itemId: "https://bbc.example/a", itemTitle: "Printing \"press\"", source: "BBC News",
                      url: "https://bbc.example/a", format: .article, quote: "Der Buchdruck veränderte Europa, schnell und billig.",
                      note: "Wissen wurde billig → Reformation möglich", topicId: "history", created: "2026-11-27")

    func testClozeGapsKeepPunctuationOutside() {
        // words: 0 Der 1 Buchdruck 2 veränderte 3 Europa, 4 schnell 5 und 6 billig.
        let t = CardDraft.clozeText(h.quote, gaps: [1, 3, 6])
        XCTAssertEqual(t, "Der {{Buchdruck}} veränderte {{Europa}}, schnell und {{billig}}.")
        XCTAssertEqual(Cloze.parse(t).answers, ["Buchdruck", "Europa", "billig"])
    }

    func testSuggestedGapsMustBeWordsOfTheQuote() {
        XCTAssertEqual(CardDraft.gapIndexes(for: ["buchdruck", "Europa", "Gutenberg"], in: h.quote), [1, 3])
        XCTAssertEqual(CardDraft.gapIndexes(for: ["schnell und billig"], in: h.quote), [4, 5, 6])
        XCTAssertTrue(CardDraft.gapIndexes(for: ["", "veränderte die Welt"], in: h.quote).isEmpty)
    }

    func testCardFromHighlight() {
        let fact = CardDraft.card(from: h, type: .fact, title: "Was bewirkte der Buchdruck?", gaps: [], today: "2026-11-27", id: "abc")
        XCTAssertEqual(fact.id, "abc")
        XCTAssertEqual(fact.category, "history")
        XCTAssertEqual(fact.created, "2026-11-27")
        XCTAssertTrue(fact.text.hasPrefix("Wissen wurde billig"))
        XCTAssertTrue(fact.text.contains("„Der Buchdruck veränderte Europa, schnell und billig.“ — BBC News"))
        XCTAssertTrue(fact.url.hasPrefix("https://bbc.example/a#:~:text="))
        XCTAssertNil(fact.review)
        let cloze = CardDraft.card(from: h, type: .cloze, title: "", gaps: [1], today: "d")
        XCTAssertEqual(cloze.type, .cloze)
        XCTAssertEqual(cloze.autoTitle, true)
        XCTAssertEqual(Cloze.parse(cloze.text).answers, ["Buchdruck"])
        XCTAssertEqual(CardDraft.category(forTopic: "body"), "health")
        XCTAssertEqual(CardDraft.category(forTopic: "news"), "other")
        XCTAssertEqual(CardDraft.category(forTopic: nil), "other")
    }

    func testMarkdownExport() {
        var v = h; v.id = "h2"; v.format = .video; v.url = "https://www.youtube.com/watch?v=x"; v.timestamp = 125; v.quote = ""; v.note = "Gute Erklärung"
        let md = MarkdownExport.document([h, v], exported: "2026-11-28")
        XCTAssertTrue(md.hasPrefix("---\ntitle: \"Printing \\\"press\\\"\"\n"))
        XCTAssertTrue(md.contains("tags: [smartaf, history]"))
        XCTAssertTrue(md.contains("> Der Buchdruck veränderte Europa, schnell und billig."))
        XCTAssertTrue(md.contains("[Zur Stelle](https://bbc.example/a#:~:text="))
        XCTAssertTrue(md.contains("[Zur Stelle](https://www.youtube.com/watch?v=x&t=125s) · 2:05"))
        XCTAssertTrue(md.contains("Wissen wurde billig → Reformation möglich"))
        XCTAssertEqual(MarkdownExport.fileName("A/B: \"Rom\" #1?"), "A B Rom 1.md")
        XCTAssertEqual(MarkdownExport.fileName("   "), "Highlights.md")
    }
}

final class ResurfacingTests: XCTestCase {
    func progress() -> LearnProgress {
        var p = LearnProgress()
        p.highlights["h"] = Highlight(id: "h", itemId: "i", itemTitle: "T", source: "S", url: "u", format: .article, quote: "q", note: "n", created: "2026-11-01")
        var gone = p.highlights["h"]!; gone.id = "x"; gone.deleted = true
        p.highlights["x"] = gone
        p.items["a"] = LearnItem(id: "a", title: "A", source: "S", sourceKind: "feed", format: .article, url: "u", status: .queued, addedAt: "2026-11-02")
        p.items["b"] = LearnItem(id: "b", title: "B", source: "S", sourceKind: "feed", format: .article, url: "u", status: .done, addedAt: "2026-11-01")
        p.items["c"] = LearnItem(id: "c", title: "C", source: "S", sourceKind: "feed", format: .video, url: "u", status: .inProgress, addedAt: "2026-11-20")
        return p
    }

    func testDueAfterThreeDays() {
        let p = progress()
        XCTAssertEqual(Resurfacing.due(p, today: "2026-11-03").map(\.key), [])
        XCTAssertEqual(Resurfacing.due(p, today: "2026-11-04").map(\.key), ["h:h"])
        XCTAssertEqual(Resurfacing.due(p, today: "2026-11-05").map(\.key), ["h:h", "i:a"], "done and deleted never come back")
        XCTAssertEqual(Resurfacing.due(p, today: "2026-11-30", limit: 3).map(\.key), ["h:h", "i:a", "i:c"])
        XCTAssertEqual(Resurfacing.due(p, today: "2026-11-30", limit: 1).count, 1)
    }

    func testKeepWalksThroughIntervalsThenStops() {
        var r = Resurfacing.initial(from: "2026-11-01")
        XCTAssertEqual(r, Resurface(stage: 0, due: "2026-11-04"))
        r = Resurfacing.kept(r, today: "2026-11-04")
        XCTAssertEqual(r, Resurface(stage: 1, due: "2026-11-14"))
        r = Resurfacing.kept(r, today: "2026-11-15")
        XCTAssertEqual(r, Resurface(stage: 2, due: "2026-12-15"))
        r = Resurfacing.kept(r, today: "2026-12-15")
        XCTAssertEqual(r.stage, Resurfacing.finished)
        var p = progress()
        p.resurface["h:h"] = r
        XCTAssertFalse(Resurfacing.due(p, today: "2027-06-01").contains { $0.key == "h:h" })
    }

    func testMergeKeepsTheFurtherState() throws {
        let a = ["h:1": Resurface(stage: 1, due: "2026-11-14"), "h:2": Resurface(stage: 0, due: "2026-11-04")]
        let b = ["h:1": Resurface(stage: 0, due: "2026-11-20"), "h:2": Resurface(stage: 0, due: "2026-11-09"), "i:3": Resurface(stage: 3, due: "d")]
        let m = Resurfacing.merged(a, b)
        XCTAssertEqual(m["h:1"]?.stage, 1)
        XCTAssertEqual(m["h:2"]?.due, "2026-11-09")
        XCTAssertEqual(m["i:3"]?.stage, 3)
        var p = LearnProgress(); p.resurface = a
        var q = LearnProgress(); q.resurface = b
        XCTAssertEqual(p.merged(with: q).resurface, m)
        XCTAssertEqual(try JSONDecoder().decode(LearnProgress.self, from: JSONEncoder().encode(p)).resurface, a)
    }
}

final class SignalTests: XCTestCase {
    func testBlendAndLabel() {
        XCTAssertEqual(Signal.stars(aiValue: 0), 1)
        XCTAssertEqual(Signal.stars(aiValue: 3), 5)
        XCTAssertEqual(Signal.score(sourceStars: 4.4, aiValue: 3)!, 4.7, accuracy: 0.001)
        XCTAssertEqual(Signal.score(sourceStars: nil, aiValue: 3), 5)
        XCTAssertEqual(Signal.score(sourceStars: 3, aiValue: nil), 3)
        XCTAssertNil(Signal.score(sourceStars: nil, aiValue: nil))
        XCTAssertEqual(Signal.label(4.75), "4,8")
    }

    func testExpiry() {
        let now = Date()
        // news stay 48 hours
        XCTAssertEqual(Expiry.daysLeft(published: now, now: now), 2)
        XCTAssertEqual(Expiry.daysLeft(published: now.addingTimeInterval(-1.5 * 86400), now: now), 0)
        XCTAssertNil(Expiry.daysLeft(published: now.addingTimeInterval(-2.2 * 86400), now: now))
        XCTAssertEqual(Expiry.label(daysLeft: 2), "läuft in 2 Tagen ab")
        XCTAssertEqual(Expiry.label(daysLeft: 0), "läuft heute ab")
    }
}

final class InspectorLogicTests: XCTestCase {
    func testGlossaryMatching() throws {
        var g: [String: GlossaryTerm] = [:]
        for t in ["Inflation", "Hawking-Strahlung", "Ereignishorizont", "Rom"] {
            let x = GlossaryTerm(term: t, definition: "eigene Definition", created: "2026-11-25"); g[x.id] = x
        }
        let text = "Die Inflationen der 1920er und die Hawking-Strahlung am Ereignishorizont. Romantik ist kein Treffer."
        XCTAssertEqual(Set(Glossary.terms(in: text, from: g).map(\.term)), ["Inflation", "Hawking-Strahlung", "Ereignishorizont"])
        XCTAssertNotNil(Glossary.existing("inflation", in: g))
        XCTAssertTrue(Glossary.isNew(g.values.first!, today: "2026-11-27"))
        XCTAssertFalse(Glossary.isNew(g.values.first!, today: "2026-12-27"))
        var gone = g.values.first { $0.term == "Rom" }!; gone.deleted = true; gone.updatedAt += 1
        let m = Glossary.merged(g, [gone.id: gone])
        XCTAssertEqual(Glossary.visible(m).count, 3)
        var p = LearnProgress(); p.glossary = m
        XCTAssertEqual(try JSONDecoder().decode(LearnProgress.self, from: JSONEncoder().encode(p)).glossary, m)
    }

    func testContrastFindsOtherOutletsOnly() {
        func item(_ t: String, _ s: String) -> FeedItem { FeedItem(title: t, link: "https://x/\(t.hashValue)", summary: "", published: nil, imageURL: nil, sourceName: s, isVideo: false) }
        let a = item("Russia nuclear weapon satellite space plans", "BBC News")
        let pool = [a, item("Russia planning nuclear weapon in space, officials say", "The Guardian"),
                    item("Nuclear weapon satellite: what Russia plans in space", "BBC News"),
                    item("Russland plant Atomwaffe im Weltall", "tagesschau"),
                    item("Bundesliga: Bayern wins again", "ZDF")]
        let o = Contrast.others(for: a, in: pool, labels: [:])
        XCTAssertEqual(o.map(\.sourceName), ["The Guardian"])
        var labels: [String: ItemLabel] = [:]
        labels[a.id] = ItemLabel(topic: "news", value: 1, subject: "russia nuclear space weapon")
        labels[pool[3].id] = ItemLabel(topic: "news", value: 1, subject: "nuclear weapon space russia")
        XCTAssertEqual(Set(Contrast.others(for: a, in: pool, labels: labels).map(\.sourceName)), ["The Guardian", "tagesschau"])
    }

    func testVectors() {
        XCTAssertEqual(Vectors.cosineDistance([1, 0], [1, 0]), 0, accuracy: 1e-9)
        XCTAssertEqual(Vectors.cosineDistance([1, 0], [0, 1]), 1, accuracy: 1e-9)
        XCTAssertEqual(Vectors.cosineDistance([1], [1, 2]), 2)
        let r = Vectors.nearest([1, 0], [("a", [1, 0.1]), ("b", [0, 1]), ("c", [1, 0.3])], limit: 5, maxDistance: 0.5)
        XCTAssertEqual(r.map(\.0), ["a", "c"])
    }
}

final class FeynmanTests: XCTestCase {
    func testKeyPointsComeFromTheSource() {
        let paras = ["The printing press spread across Europe within fifty years and made books cheap. Later more.",
                     "Short.",
                     "Literacy rose sharply in cities where presses were set up early, historians found. More text."]
        let pts = Feynman.keyPoints(paragraphs: paras, highlights: ["cheap books changed religion"], chapters: [Chapter(seconds: 194, title: "Luther and the pamphlets")])
        XCTAssertEqual(pts.map(\.origin), ["Absatz 1", "Absatz 3", "Dein Highlight", "Kapitel 3:14"])
        XCTAssertTrue(pts[0].text.hasPrefix("The printing press spread across Europe"))
    }

    func testSentenceCountAndCoverage() {
        XCTAssertEqual(Feynman.sentences("Eins zwei. Drei vier! Fünf sechs? x").count, 3)
        let points = [KeyPoint(text: "The printing press spread across Europe and made books cheap.", origin: "Absatz 1"),
                      KeyPoint(text: "Literacy rose in cities with early presses.", origin: "Absatz 3")]
        let r = Feynman.check(summary: "Printing presses spread quickly across Europe, books became cheap.", points: points)
        XCTAssertEqual(r.covered.map(\.origin), ["Absatz 1"])
        XCTAssertEqual(r.missed.map(\.origin), ["Absatz 3"])
    }

    func testRatings() throws {
        var p = LearnProgress()
        p.ratings["a"] = SourceRating(source: "BBC", stars: 5, day: "d", updatedAt: 1)
        p.ratings["b"] = SourceRating(source: "BBC", stars: 3, day: "d", updatedAt: 1)
        p.ratings["c"] = SourceRating(source: "ZDF", stars: 9, day: "d", updatedAt: 1)
        XCTAssertEqual(Ratings.average(p.ratings, source: "BBC")?.average, 4)
        XCTAssertEqual(Ratings.average(p.ratings, source: "BBC")?.count, 2)
        XCTAssertEqual(p.ratings["c"]?.stars, 5)
        XCTAssertNil(Ratings.average(p.ratings, source: "NYT"))
        var q = LearnProgress(); q.ratings["a"] = SourceRating(source: "BBC", stars: 1, day: "d", updatedAt: 2)
        XCTAssertEqual(p.merged(with: q).ratings["a"]?.stars, 1)
        XCTAssertEqual(try JSONDecoder().decode(LearnProgress.self, from: JSONEncoder().encode(p)).ratings, p.ratings)
    }
}

final class TenMinutesTests: XCTestCase {
    func h(_ id: String, _ created: String) -> Highlight {
        Highlight(id: id, itemId: "i", itemTitle: "T", source: "S", url: "u", format: .article, quote: "q", note: "n", created: created)
    }

    func testPlan() {
        let reads = [TenMinutes.ReadCandidate(id: "long", minutes: 12, isVideo: false, signal: 5),
                     TenMinutes.ReadCandidate(id: "short", minutes: 3, isVideo: false, signal: 3),
                     TenMinutes.ReadCandidate(id: "vid", minutes: 10, isVideo: true, signal: 5, chapterStart: 42)]
        let steps = TenMinutes.plan(dueCards: ["c1", "c2", "c3", "c4"], highlights: [h("new", "2026-11-27"), h("old", "2026-11-01")],
                                    reads: reads, today: "2026-11-28")
        XCTAssertEqual(steps, [.card("c1"), .card("c2"), .card("c3"), .reflection("old"), .read("short")])
        let noShort = TenMinutes.plan(dueCards: [], highlights: [], reads: Array(reads.filter { $0.id != "short" }), today: "2026-11-28")
        XCTAssertEqual(noShort, [.clip("vid", 42, 132)])
        XCTAssertEqual(TenMinutes.countdown(462), "noch 7:42")
        XCTAssertEqual(TenMinutes.countdown(-3), "noch 0:00")
    }
}

final class GraphAndBriefingTests: XCTestCase {
    func testGraphNodesEdgesAndLayout() {
        let a = LearnItem(id: "a", title: "Inflation erklärt", source: "S", sourceKind: "feed", format: .article, url: "u", status: .done, addedAt: "d")
        let b = LearnItem(id: "b", title: "Weimarer Republik", source: "S", sourceKind: "feed", format: .article, url: "u", status: .inProgress, addedAt: "d")
        let c = LearnItem(id: "c", title: "Unberührt", source: "S", sourceKind: "feed", format: .article, url: "u", status: .queued, addedAt: "d")
        let h = Highlight(id: "h1", itemId: "b", itemTitle: "W", source: "S", url: "u", format: .article, quote: "Hyperinflation 1923", note: "n", created: "d")
        let t = GlossaryTerm(id: "t1", term: "Inflation", definition: "Geld verliert Wert", created: "d")
        let g = KnowledgeGraph.build(items: [a, b, c], highlights: [h], terms: [t]) { id in id == "a" ? "Was ist Inflation?" : "" }
        XCTAssertEqual(Set(g.nodes.map(\.id)), ["i:a", "i:b", "h:h1", "t:t1"])
        XCTAssertTrue(g.edges.contains(.init(a: "h:h1", b: "i:b")))
        XCTAssertTrue(g.edges.contains(.init(a: "t:t1", b: "i:a")))
        let pos = KnowledgeGraph.layout(g.nodes, g.edges)
        XCTAssertEqual(pos.count, 4)
        XCTAssertTrue(pos.values.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
        XCTAssertEqual(pos["i:a"]!.x, KnowledgeGraph.layout(g.nodes, g.edges)["i:a"]!.x, "deterministic")
    }

    func testBriefingUsesOnlyYourText() {
        let h = Highlight(id: "h", itemId: "i", itemTitle: "Rom", source: "S", url: "u", format: .article, quote: "Der Senat tagte", note: "Machtzentrum", created: "2026-11-20")
        let old = Highlight(id: "o", itemId: "i", itemTitle: "Alt", source: "S", url: "u", format: .article, quote: "x", note: "y", created: "2026-01-01")
        let p = Briefing.parts([h, old], today: "2026-11-28")
        XCTAssertEqual(p.map(\.highlightID), ["h"])
        XCTAssertEqual(p[0].text, "Aus „Rom“. Zitat: Der Senat tagte. Deine Notiz: Machtzentrum")
        XCTAssertEqual(Briefing.minutes(p), 1)
        XCTAssertEqual(Briefing.minutes([]), 0)
    }
}

final class ActivityTests: XCTestCase {
    func testDailyHeatmapAndWeek() {
        var p = LearnProgress()
        p.perDay = ["2026-11-27": 2, "2026-11-10": 1]
        p.highlights["h"] = Highlight(id: "h", itemId: "i", itemTitle: "T", source: "S", url: "u", format: .article, quote: "q", note: "n", created: "2026-11-27")
        let card = Card(id: "c", review: Review(interval: 3, reps: 1, due: "2026-11-30", last: "2026-11-27", count: 1))
        let d = Activity.daily(p, cards: [card])
        XCTAssertEqual(d["2026-11-27"], 4)
        XCTAssertEqual(Activity.level(0), 0); XCTAssertEqual(Activity.level(4), 2); XCTAssertEqual(Activity.level(20), 4)
        let weeks = Activity.days(endingAt: "2026-11-28")
        XCTAssertEqual(weeks.count, 53)
        XCTAssertEqual(weeks.last?.first, "2026-11-23", "weeks start on Monday")
        XCTAssertTrue(weeks.last!.contains("2026-11-28"))
        XCTAssertEqual(DayKey.weekdayMondayFirst("2026-11-28"), 5)
        var item = LearnItem(id: "x", title: "X", source: "S", sourceKind: "feed", format: .article, url: "u", status: .done, addedAt: "d")
        p.items["x"] = item; p.done["x"] = "2026-11-26"
        item.id = "y"; p.items["y"] = item; p.done["y"] = "2026-11-01"
        let w = Activity.week(p, cards: [card], today: "2026-11-28")
        XCTAssertEqual(w.done.map(\.id), ["x"])
        XCTAssertEqual(w.learned, 2)
        XCTAssertEqual(w.highlights.count, 1)
        XCTAssertEqual(w.activeDays, 1)
    }
}

final class ContrastRankingTests: XCTestCase {
    func item(_ title: String, _ source: String, paid: Bool = false) -> FeedItem {
        FeedItem(title: title, link: "https://x/\(title.hashValue)", summary: "", published: nil, imageURL: nil, sourceName: source, isVideo: false, paid: paid)
    }

    func testOtherOutletsDiversityAndOnePerOutlet() {
        let ctx = ContrastRanking.Context(source: "BBC – World", language: "en", paid: false)
        let cands: [ContrastRanking.Candidate] = [
            .init(item: item("Same outlet", "BBC News"), similarity: 0.9, sharedEntities: 2, language: "en"),
            .init(item: item("Guardian take", "The Guardian – World"), similarity: 0.6, sharedEntities: 1, language: "en"),
            .init(item: item("Guardian second", "The Guardian"), similarity: 0.55, sharedEntities: 1, language: "en"),
            .init(item: item("tagesschau Sicht", "tagesschau – Ausland"), similarity: 0, sharedEntities: 3, language: "de"),
            .init(item: item("FT view", "Financial Times – World", paid: true), similarity: 0.58, sharedEntities: 1, language: "en"),
            .init(item: item("Unrelated", "ZDFheute"), similarity: 0.1, sharedEntities: 0, language: "de"),
        ]
        let r = ContrastRanking.rank(cands, context: ctx)
        XCTAssertEqual(r.map(\.item.title), ["tagesschau Sicht", "FT view", "Guardian take"])
        XCTAssertFalse(r.contains { $0.item.sourceName.hasPrefix("BBC") })
        XCTAssertEqual(ContrastRanking.outlet("The Guardian – World"), "the guardian")
        XCTAssertEqual(ContrastRanking.outlet("BBC News"), ContrastRanking.outlet("BBC – World"))
        XCTAssertEqual(ContrastRanking.outlet("DW (English)"), ContrastRanking.outlet("Deutsche Welle"))
        XCTAssertEqual(ContrastRanking.outlet("DER SPIEGEL"), ContrastRanking.outlet("SPIEGEL – Ausland"))
        XCTAssertTrue(ContrastRanking.isCriticismSection("Kritik und Kontroversen"))
        XCTAssertTrue(ContrastRanking.isCriticismSection("Criticism"))
        XCTAssertFalse(ContrastRanking.isCriticismSection("Geschichte"))
    }
}

final class NewsDeskTests: XCTestCase {
    func item(_ t: String, _ s: String, hoursAgo: Double = 1) -> FeedItem {
        FeedItem(title: t, link: "https://x/\(t.hashValue)\(s.hashValue)", summary: "", published: Date(timeIntervalSinceNow: -hoursAgo * 3600), imageURL: nil, sourceName: s, isVideo: false)
    }

    func testOutletsAndRessorts() {
        XCTAssertEqual(Outlets.info("ORF News")?.country, "AT")
        XCTAssertEqual(Outlets.info("The Guardian – World")?.flag, "🇬🇧")
        XCTAssertNil(Outlets.info("Unknown Blog"))
        XCTAssertEqual(Ressort.of(source: "BBC – Business", language: "en", topic: nil), .wirtschaft)
        XCTAssertEqual(Ressort.of(source: "tagesschau – Ausland", language: "de", topic: nil), .welt)
        XCTAssertEqual(Ressort.of(source: "tagesschau", language: "de", topic: "news"), .dach)
        XCTAssertEqual(Ressort.of(source: "BBC News", language: "en", topic: "body"), .gesundheit)
        XCTAssertEqual(Ressort.of(source: "The Economist – Europe", language: "en", topic: nil), .europa)
        XCTAssertEqual(Ressort.of(source: "BBC News", language: "en", topic: nil), .welt)
    }

    func testClustersRankByOutlets() {
        let items = [item("Russia Ukraine ceasefire talks in Geneva", "BBC News"),
                     item("Ukraine ceasefire talks Geneva begin", "The Guardian – World", hoursAgo: 2),
                     item("Geneva talks: Russia Ukraine ceasefire", "DW (English)", hoursAgo: 3),
                     item("Geneva ceasefire talks Ukraine", "BBC – World", hoursAgo: 4),
                     item("Bundesliga results", "ZDFheute"),
                     item("Pension reform Germany debate", "tagesschau"), item("Germany pension reform debate", "ZEIT")]
        let c = StoryClusters.build(items, labels: [:])
        XCTAssertEqual(c.count, 2)
        XCTAssertEqual(c[0].outlets.count, 3, "BBC News and BBC – World are one outlet")
        XCTAssertEqual(c[0].items.count, 4)
        XCTAssertEqual(c[1].outlets.count, 2)
    }

    func testDayBuckets() {
        let now = Date()
        XCTAssertEqual(DayBucket.of(now, now: now), .heute)
        XCTAssertEqual(DayBucket.of(now.addingTimeInterval(-86400), now: now), .gestern)
        XCTAssertEqual(DayBucket.of(now.addingTimeInterval(-3 * 86400), now: now), .aelter)
        XCTAssertEqual(DayBucket.of(nil), .aelter)
    }
}

final class TrustScoreTests: XCTestCase {
    let cat = OutletCatalog.shared

    func testCatalogLoadsAndMatchesSourceNames() {
        XCTAssertGreaterThan(cat.outlets.count, 50)
        XCTAssertEqual(cat.outlet(for: "ORF News")?.id, "orf")
        XCTAssertEqual(cat.outlet(for: "science.ORF.at")?.id, "orf")
        XCTAssertEqual(cat.outlet(for: "Der Standard – Wissenschaft")?.id, "derstandard")
        XCTAssertEqual(cat.outlet(for: "SPIEGEL – Ausland")?.id, "spiegel")
        XCTAssertEqual(cat.outlet(for: "DER SPIEGEL")?.id, "spiegel")
        XCTAssertEqual(cat.outlet(for: "ZDFheute")?.id, "zdf")
        XCTAssertEqual(cat.outlet(for: "DW (English)")?.id, "dw")
        XCTAssertEqual(cat.outlet(for: "BBC News")?.id, "bbc")
        XCTAssertEqual(cat.outlet(for: "The Guardian – The Long Read")?.id, "guardian")
        XCTAssertEqual(cat.outlet(for: "Wikipedia (de)")?.id, "wikipedia")
        XCTAssertNil(cat.outlet(for: "Kurzgesagt"))
    }

    func testBaseFromSurveyAndPresserat() {
        let orf = TrustScore.compute(.init(source: "ORF News", title: "Budget beschlossen", link: "https://orf.at/stories/1"))
        let krone = TrustScore.compute(.init(source: "Kronen Zeitung", title: "Budget beschlossen", link: "https://krone.at/1"))
        XCTAssertGreaterThan(orf.score, krone.score)
        XCTAssertFalse(orf.thinData)
        XCTAssertTrue(krone.reasons.contains { $0.text.contains("9 Verstöße") })
    }

    func testItemSignals() {
        let base = TrustScore.compute(.init(source: "tagesschau", title: "Wahl in X", link: "https://tagesschau.de/a")).score
        let wide = TrustScore.compute(.init(source: "tagesschau", title: "Wahl in X", link: "https://tagesschau.de/a", outletsReporting: 4)).score
        let alone = TrustScore.compute(.init(source: "tagesschau", title: "Wahl in X", link: "https://tagesschau.de/a", outletsReporting: 1)).score
        let opinion = TrustScore.compute(.init(source: "tagesschau", title: "Kommentar: Wahl in X", link: "https://tagesschau.de/kommentar/a"))
        let study = TrustScore.compute(.init(source: "tagesschau", title: "Wahl in X", link: "https://tagesschau.de/a", primaryLinks: ["https://doi.org/10.1/x"])).score
        XCTAssertGreaterThan(wide, base)
        XCTAssertLessThan(alone, base)
        XCTAssertEqual(opinion.kind, .opinion)
        XCTAssertLessThan(opinion.score, base)
        XCTAssertGreaterThan(study, base)
        XCTAssertEqual(PieceKind.of(title: "Regierung tritt zurück", link: "https://x.at/a", summary: "Wien (APA) – Die Regierung"), .agency)
    }

    func testMyRatingsPullTheScore() {
        let unknown = TrustScore.compute(.init(source: "Kurzgesagt", title: "Black holes", link: "https://youtube.com/x"))
        XCTAssertTrue(unknown.thinData)
        XCTAssertEqual(unknown.score, 3, accuracy: 0.01)
        let rated = TrustScore.compute(.init(source: "Kurzgesagt", title: "Black holes", link: "https://youtube.com/x", myAverage: 5, myCount: 6))
        XCTAssertGreaterThan(rated.score, 3.9)
        XCTAssertFalse(rated.thinData)
        XCTAssertEqual(rated.dots, 4)
        XCTAssertTrue(TrustScore.compute(.init(source: "Bild", title: "X", link: "https://bild.de/x")).isLow)
    }

    func testLeaning() {
        if case let .rated(v, label, basis) = TrustScore.leaning(source: "The Guardian", topicId: "news") {
            XCTAssertLessThan(v, -0.4); XCTAssertEqual(label, "links"); XCTAssertNotNil(basis)
        } else { XCTFail() }
        XCTAssertEqual(TrustScore.leaning(source: "Quanta Magazine", topicId: "science"), .unpolitical)
        XCTAssertEqual(TrustScore.leaning(source: "Kurzgesagt", topicId: "science"), .unpolitical)
        XCTAssertEqual(TrustScore.leaning(source: "Irgendein Blog", topicId: "news"), .unrated)
        XCTAssertEqual(TrustScore.germanLabel(0), "Mitte")
        if case let .rated(v, _, b) = TrustScore.leaning(source: "Der Standard – International", topicId: "news") {
            XCTAssertLessThan(v, 0); XCTAssertEqual(b?.url, "https://www.eurotopics.net/en/142186/media")
        } else { XCTFail() }
        XCTAssertEqual(TrustScore.leaning(source: "Kronen Zeitung", topicId: "news"), .unrated)
    }

    func testPrimarySourceLinks() {
        let l = PrimarySource.links(in: ["https://www.nature.com/articles/x", "https://www.bmi.gv.at/a", "https://example.com/b", "https://www.parlament.gv.at/x"])
        XCTAssertEqual(l.count, 3)
    }
}

final class NewsTopicTests: XCTestCase {
    func testMusicDeathIsCultureNotPolitics() {
        XCTAssertEqual(NewsTopic.fallback(title: "Beach Boys singer Mike Love dies", summary: "The band's co-founder wrote many of their hits."), "Kultur")
        XCTAssertEqual(NewsTopic.fallback(title: "Beach-Boys-Sänger Mike Love gestorben", summary: ""), "Kultur")
    }
    func testPoliticsNeedsKeywords() {
        XCTAssertEqual(NewsTopic.fallback(title: "Bundestag stimmt über Haushalt ab", summary: "Die Regierung …"), "Politik")
        XCTAssertEqual(NewsTopic.fallback(title: "Waffenruhe in der Ukraine", summary: ""), "Politik")
    }
    func testOtherwisePanorama() {
        XCTAssertEqual(NewsTopic.fallback(title: "Lawine verschüttet Wanderer in Tirol", summary: ""), "Panorama")
    }
}

final class SyncShardsTests: XCTestCase {
    func item(_ id: String, status: ItemStatus = .queued, added: String = "2026-11-20", topic: String? = "news", t: Double = 10) -> LearnItem {
        LearnItem(id: id, title: id, source: "ORF", sourceKind: "feed", format: .article, url: "https://x/\(id)",
                  topicId: topic, status: status, addedAt: added, updatedAt: t)
    }

    func testHashIsStable() {
        // the same values are checked on Android (SyncShards.kt)
        XCTAssertEqual(SyncShards.shard(""), 0x811C9DC5 % 16)
        XCTAssertEqual(SyncShards.shard("a"), Int(UInt32(0xE40C292C) % 16))
        XCTAssertTrue(SyncShards.isShard("items-f"))
        XCTAssertFalse(SyncShards.isShard("probe"))
    }

    func testMigrationWritesEverythingThenNothing() {
        var p = LearnProgress()
        for i in 0..<40 { p.items["i\(i)"] = item("i\(i)") }
        let first = SyncShards.changes(p, remote: [:])
        let back = SyncShards.apply(first, to: LearnProgress())
        XCTAssertEqual(back.items, p.items)
        XCTAssertTrue(SyncShards.changes(p, remote: first).isEmpty)
    }

    func testShardsKeepCloudEntriesAndUnknownFields() {
        let remote = ["items-\(String(SyncShards.shard("x"), radix: 16))":
            #"{"x":{"id":"x","title":"X","status":"queued","updatedAt":50,"fromPhone":"keep"}}"#]
        var p = LearnProgress()
        var x = item("x", t: 60); x.status = .done
        p.items["x"] = x
        let out = SyncShards.changes(p, remote: remote)
        let e = SyncShards.entries(out.values.first)["x"] as? [String: Any]
        XCTAssertEqual(e?["status"] as? String, "done")
        XCTAssertEqual(e?["fromPhone"] as? String, "keep")
        // an entry missing here (pruned) stays in the cloud
        XCTAssertTrue(SyncShards.changes(LearnProgress(), remote: remote).isEmpty)
    }

    func testBlobKeepsUnknownFields() throws {
        var p = LearnProgress()
        p.items["x"] = item("x")
        let remote = #"{"phoneOnly":{"a":1},"items":{"x":{"id":"x","extra":true}}}"#
        let data = SyncShards.preservingUnknown(try JSONEncoder().encode(p), remote: remote)
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertNotNil(obj?["phoneOnly"])
        XCTAssertEqual(((obj?["items"] as? [String: Any])?["x"] as? [String: Any])?["extra"] as? Bool, true)
        XCTAssertNotNil(try? JSONDecoder().decode(LearnProgress.self, from: data))
    }

    func testNewsExpiresAfterSevenDaysUnlessPinned() {
        var p = LearnProgress()
        p.items["old"] = item("old", added: "2026-11-20")
        p.items["fresh"] = item("fresh", added: "2026-11-25")
        p.items["wiki"] = item("wiki", added: "2026-11-01", topic: "science")
        p.items["kept"] = item("kept", added: "2026-11-01")
        p.setPinned(p.items["kept"]!, true, day: "2026-11-01")
        XCTAssertEqual(p.expireNews(today: "2026-11-27"), 1)
        XCTAssertEqual(p.items["old"]?.status, .archived)
        XCTAssertEqual(p.items["fresh"]?.status, .queued)
        XCTAssertEqual(p.items["wiki"]?.status, .queued)
        XCTAssertEqual(p.items["kept"]?.status, .queued)
    }
}

final class MarketsTests: XCTestCase {
    func testTermsInHeadlines() {
        XCTAssertEqual(Markets.terms(in: "EZB senkt den Leitzins erneut").map(\.name), ["Leitzins", "EZB"])
        XCTAssertEqual(Markets.terms(in: "Fed weighs rate cut as inflation cools").map(\.name), ["Leitzins", "Inflation", "Fed"])
        XCTAssertTrue(Markets.lookupURLIsLexiconOrWiki)
        // all-caps aliases match only in capitals; "fed up" is not the Fed
        XCTAssertTrue(Markets.terms(in: "Investors are fed up with waiting").isEmpty)
        XCTAssertEqual(Markets.terms(in: "Apple kündigt Aktienrückkauf an").map(\.name), ["Aktienrückkauf"])
        XCTAssertEqual(Markets.terms(in: "DAX legt vor Inflationsdaten zu").map(\.name), ["Aktienindex"])
        // whole words only
        XCTAssertTrue(Markets.terms(in: "Goldene Zeiten für Bäcker").isEmpty)
    }

    func testEveryTermBelongsToAModuleAndIDsAreUnique() {
        for t in Markets.terms { XCTAssertNotNil(Markets.module(t.module), t.name) }
        let ids = Markets.allReadings.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(Markets.modules.map(\.number), Array(1...Markets.modules.count))
        // investor.gov glossary slugs render an empty page (seen on the phone, 30 Nov)
        XCTAssertFalse(Markets.modules.flatMap(\.readings).contains { $0.url.contains("/glossary/") })
        XCTAssertEqual(Markets.modules.flatMap(\.readings).filter(\.isVideo).count, 9)
        XCTAssertFalse(Topics.byID(Markets.topicId)!.hasDiscovery, "no Wikipedia rotation on Heute")
    }

    func testPathProgress() {
        let first = Markets.modules[0].readings
        var p = Markets.progress { _ in false }
        XCTAssertEqual(p.done, 0)
        XCTAssertEqual(p.nextReading, first[0])
        let done = Set(first.map(\.id))
        p = Markets.progress { done.contains($0) }
        XCTAssertEqual(p.done, first.count)
        XCTAssertEqual(p.nextModule, Markets.modules[1].id)
        XCTAssertEqual(Markets.cleanTitle("Stocks rally - Reuters"), "Stocks rally")
    }
}

final class PDFTextTests: XCTestCase {
    func testParagraphsFromPrintedLines() {
        let raw = """
        Die Aktie ist ein Wertpapier, das einen Anteil am Grund-
        kapital einer Aktiengesellschaft verbrieft und dem Inhaber
        Rechte gibt.

        12
        Ein zweiter Absatz beginnt hier und läuft über mehrere Zeilen
        weiter, bis er endet.
        """
        let p = PDFText.paragraphs(raw)
        XCTAssertEqual(p.count, 2)
        XCTAssertTrue(p[0].contains("Grundkapital"))
        XCTAssertTrue(p[1].hasPrefix("Ein zweiter Absatz"))
        XCTAssertTrue(PDFText.isPDF("https://www.berkshirehathaway.com/ownman.pdf"))
        XCTAssertFalse(PDFText.isPDF("https://www.ecb.europa.eu/x.html"))
    }
}
