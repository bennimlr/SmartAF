import XCTest
@testable import SmartAF

final class PeopleTests: XCTestCase {
    private func b(_ d: [String: String]) -> String {
        "{" + d.map { "\"\($0.key)\":{\"type\":\"literal\",\"value\":\"\($0.value)\"}" }.joined(separator: ",") + "}"
    }
    private func results(_ rows: [[String: String]]) -> Data {
        Data(("{\"head\":{\"vars\":[]},\"results\":{\"bindings\":[" + rows.map(b).joined(separator: ",") + "]}}").utf8)
    }

    func testListLoadsAndQueriesAreBuilt() {
        XCTAssertEqual(People.file.groups.flatMap(\.names).count, 100)
        let q = People.historyQuery(names: ["Albert Einstein", "Simón Bolívar"])
        XCTAssertTrue(q.contains("\"Albert Einstein\"@en \"Simón Bolívar\"@en"))
        XCTAssertTrue(People.leadersQuery.contains("P35") && People.leadersQuery.contains("P6"))
    }

    func testHistoryPicksBestMatchAndParsesDates() throws {
        let data = results([
            ["name": "Julius Caesar", "p": "http://www.wikidata.org/entity/Q1048", "label": "Gaius Iulius Caesar", "desc": "römischer Staatsmann",
             "birth": "-0099-07-12T00:00:00Z", "death": "-0043-03-15T00:00:00Z", "sl": "250", "brit": "biography/Julius-Caesar-Roman-ruler"],
            ["name": "Julius Caesar", "p": "http://www.wikidata.org/entity/Q999", "label": "Julius Caesar (Film)", "sl": "3"],
            ["name": "Charlemagne", "p": "http://www.wikidata.org/entity/Q555", "label": "Charlemagne", "desc": "Architekt", "sl": "2"],
            ["name": "Albert Einstein", "p": "http://www.wikidata.org/entity/Q937", "label": "Albert Einstein",
             "birth": "1879-03-14T00:00:00Z", "death": "1955-04-18T00:00:00Z", "sl": "300", "image": "http://commons.wikimedia.org/wiki/Special:FilePath/Einstein.jpg"],
        ])
        let h = People.parseHistory(data)
        let caesar = try XCTUnwrap(h["Julius Caesar"])
        XCTAssertEqual(caesar.id, "Q1048", "der Eintrag mit den meisten Sprachversionen")
        XCTAssertEqual(caesar.lifeText, "100 v. Chr. – 44 v. Chr.")
        XCTAssertEqual(caesar.britannicaURL?.absoluteString, "https://www.britannica.com/biography/Julius-Caesar-Roman-ruler")
        XCTAssertNil(h["Charlemagne"], "Namensvetter mit 2 Sprachversionen ist nicht gemeint")
        let einstein = try XCTUnwrap(h["Albert Einstein"])
        XCTAssertEqual(einstein.lifeText, "1879 – 1955")
        XCTAssertEqual(einstein.thumbnail?.absoluteString, "https://commons.wikimedia.org/wiki/Special:FilePath/Einstein.jpg?width=240")

        var march14 = DateComponents(); march14.year = 2026; march14.month = 3; march14.day = 14; march14.hour = 12
        let hits = People.onThisDay(Array(h.values), date: Calendar.current.date(from: march14)!)
        XCTAssertEqual(hits.map(\.person.id), ["Q937"]); XCTAssertEqual(hits.first?.born, true)
    }

    func testLeadersPreferCurrentAndMatchHeadlines() {
        let data = results([
            ["iso": "AT", "office": "staat", "rank": "http://wikiba.se/ontology#NormalRank", "p": "http://www.wikidata.org/entity/Q78869",
             "label": "Alexander Van der Bellen", "labelEn": "Alexander Van der Bellen", "start": "2017-01-26T00:00:00Z", "sl": "60"],
            ["iso": "DE", "office": "regierung", "rank": "http://wikiba.se/ontology#PreferredRank", "p": "http://www.wikidata.org/entity/Q1",
             "label": "Friedrich Merz", "labelEn": "Friedrich Merz", "start": "2025-05-06T00:00:00Z", "sl": "70"],
            ["iso": "DE", "office": "regierung", "rank": "http://wikiba.se/ontology#NormalRank", "p": "http://www.wikidata.org/entity/Q2",
             "label": "Olaf Scholz", "labelEn": "Olaf Scholz", "start": "2021-12-08T00:00:00Z", "sl": "80"],
        ])
        let leaders = People.parseLeaders(data)
        XCTAssertEqual(Set(leaders.map(\.name)), ["Alexander Van der Bellen", "Friedrich Merz"], "Vorgänger ohne Enddatum fällt weg, wenn es eine bevorzugte Angabe gibt")
        XCTAssertEqual(leaders.first { $0.country == "AT" }?.officeText, "Staatsoberhaupt seit 2017")
        let hit = People.mentioned(in: ["Merz trifft Macron in Paris"], leaders: leaders)
        XCTAssertEqual(hit.map(\.name), ["Friedrich Merz"])
        XCTAssertTrue(People.mentioned(in: ["Merzig feiert Stadtfest"], leaders: leaders).isEmpty, "nur ganze Wörter")
    }

    func testHeadOfStateAndGovernmentAppearsOnce() {
        let data = results([
            ["iso": "NG", "office": "staat", "rank": "http://wikiba.se/ontology#NormalRank", "p": "http://www.wikidata.org/entity/Q3233",
             "label": "Bola Tinubu", "labelEn": "Bola Tinubu", "start": "2023-05-29T00:00:00Z", "sl": "60"],
            ["iso": "NG", "office": "regierung", "rank": "http://wikiba.se/ontology#NormalRank", "p": "http://www.wikidata.org/entity/Q3233",
             "label": "Bola Tinubu", "labelEn": "Bola Tinubu", "start": "2023-05-29T00:00:00Z", "sl": "60"],
        ])
        let leaders = People.parseLeaders(data)
        XCTAssertEqual(leaders.count, 1)
        XCTAssertEqual(leaders.first?.officeText, "Staats- und Regierungschef/in seit 2023")
        XCTAssertEqual(People.mentioned(in: ["Tinubu visits Lagos"], leaders: leaders).count, 1)
    }

    func testListEntriesWithWikidataID() {
        XCTAssertEqual(People.entry("Marie Curie|Q7186").name, "Marie Curie")
        XCTAssertEqual(People.entry("Marie Curie|Q7186").qid, "Q7186")
        XCTAssertNil(People.entry("Napoleon").qid)
        let q = People.historyQuery(names: ["Napoleon", "Elizabeth I|Q7207"])
        XCTAssertTrue(q.contains(#"("Elizabeth I"@en wd:Q7207)"#))
        XCTAssertTrue(q.contains(#"VALUES ?name { "Napoleon"@en }"#))
        XCTAssertFalse(q.contains("|Q"))
        XCTAssertEqual(People.stableHash(q), People.stableHash(q))
        XCTAssertNotEqual(People.stableHash(q), People.stableHash(q + " "))
    }
}
