import XCTest
@testable import SmartAF

@MainActor
final class UsageLogTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func fileURL() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("usage-\(UUID().uuidString).json") }

    func testScreenTimeIsCappedAndPausedWhileInactive() {
        let log = UsageLog(file: nil, now: t0)
        log.enter("News", now: t0)
        log.enter("Heute", now: t0 + 90)
        XCTAssertEqual(log.data.screens["News"]?.seconds, 90)
        // App lange offen herumstehen lassen: höchstens 20 Minuten am Stück
        log.enter("News", now: t0 + 90 + 5 * 3600)
        XCTAssertEqual(log.data.screens["Heute"]?.seconds, UsageLog.maxStretch)
        // Im Hintergrund zählt nichts
        log.pause(now: t0 + 90 + 5 * 3600 + 10)
        log.resume(now: t0 + 30_000)
        log.enter("Heute", now: t0 + 30_050)
        XCTAssertEqual(log.data.screens["News"]?.count, 2)
        XCTAssertEqual(log.data.screens["News"]!.seconds, 90 + 10 + 50, accuracy: 0.001)
    }

    func testSectionsCountOncePerVisitAndNormalizeNumbers() {
        let log = UsageLog(file: nil, now: t0)
        log.enter("Lernen", now: t0)
        log.seen("12 Treffer", now: t0)
        log.seen("12 Treffer", now: t0 + 1)
        log.seen("3 Treffer", now: t0 + 2)
        XCTAssertEqual(log.data.sections["Lernen › # Treffer"]?.count, 1)
        log.enter("News", now: t0 + 3)
        log.enter("Lernen", now: t0 + 4)
        log.seen("5 Treffer", now: t0 + 5)
        XCTAssertEqual(log.data.sections["Lernen › # Treffer"]?.count, 2)
        log.seen("Hintergrund", on: "News › Meldung", now: t0 + 6)
        XCTAssertNotNil(log.data.sections["News › Meldung › Hintergrund"])
    }

    func testProbeDiffCountsActions() {
        let log = UsageLog(file: nil, now: t0)
        let a = UsageProbe(screen: "Heute")
        log.observe(nil, a, now: t0)
        var b = UsageProbe(screen: "News › Meldung", story: "s1")
        log.observe(a, b, now: t0 + 1)
        XCTAssertEqual(log.data.actions["Meldung öffnen (aus Heute)"]?.count, 1)
        var c = b
        c.screen = "Leser › Artikel"; c.readers = 1; c.readerKind = "Artikel"
        log.observe(b, c, now: t0 + 2)
        XCTAssertEqual(log.data.actions["Öffnen: Artikel (aus News)"]?.count, 1)
        b.filter.topic = .politik
        b.filter.outlet = "orf"
        log.observe(c, b, now: t0 + 3)
        XCTAssertEqual(log.data.actions["News-Filter: Thema"]?.count, 1)
        XCTAssertEqual(log.data.actions["News-Filter: Zeitung"]?.count, 1)
        // Zurück aus dem Leser ist kein neues Öffnen der Meldung
        XCTAssertNil(log.data.actions["Meldung öffnen (aus Leser)"])
        XCTAssertEqual(log.data.screens["News › Meldung"]?.count, 2)
    }

    func testReportListsAreasAndNeverOpened() {
        let report = UsageLog.report(UsageLog.demo(now: t0), now: t0)
        XCTAssertTrue(report.hasPrefix("# SmartAF Nutzungsbericht"))
        for heading in ["## Bereiche", "## Seiten", "## Abschnitte", "## Funktionen"] { XCTAssertTrue(report.contains(heading), heading) }
        XCTAssertTrue(report.contains("| Leser |"))
        XCTAssertTrue(report.contains("| Öffnen: Artikel (aus News) | 85 |"))
        XCTAssertFalse(report.contains("Nie geöffnet"))
        let empty = UsageLog.report(UsageLog.Stats(since: t0), now: t0)
        XCTAssertTrue(empty.contains("Nie geöffnet: Heute, News, Lernen, Bibliothek, Monitor"))
        let shares = UsageLog.areas(UsageLog.demo(now: t0)).map(\.share).reduce(0, +)
        XCTAssertTrue((99...101).contains(shares))
    }

    func testSavesLoadsAndResets() throws {
        let url = fileURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let log = UsageLog(file: url, now: t0)
        log.enter("Monitor", now: t0)
        log.action("Suche ⌘K", now: t0 + 1)
        log.saveNow(now: t0 + 30)
        let again = UsageLog(file: url, now: t0 + 60)
        XCTAssertEqual(again.data.actions["Suche ⌘K"]?.count, 1)
        XCTAssertEqual(again.data.screens["Monitor"]?.seconds, 30)
        XCTAssertEqual(again.data.since, t0)
        XCTAssertTrue(again.json().contains("\"activeDays\""))
        again.reset(now: t0 + 100)
        XCTAssertTrue(again.data.actions.isEmpty)
        XCTAssertEqual(UsageLog(file: url, now: t0 + 200).data.since, t0 + 100)
    }
}
