import XCTest
@testable import SmartAF

final class DistractionTests: XCTestCase {
    func testRulesPerSiteAndClear() {
        let d = UserDefaults(suiteName: "distractions-test")!
        d.removePersistentDomain(forName: "distractions-test")
        XCTAssertEqual(Distractions.host(URL(string: "https://www.spiegel.de/x")), "spiegel.de")
        Distractions.add("#newsletter", host: "spiegel.de", defaults: d)
        Distractions.add("#newsletter", host: "spiegel.de", defaults: d)
        Distractions.add("div.ad > a", host: "spiegel.de", defaults: d)
        Distractions.add(".banner", host: "orf.at", defaults: d)
        XCTAssertEqual(Distractions.rules(for: "spiegel.de", defaults: d), ["#newsletter", "div.ad > a"])
        Distractions.clear(host: "spiegel.de", defaults: d)
        XCTAssertTrue(Distractions.rules(for: "spiegel.de", defaults: d).isEmpty)
        XCTAssertEqual(Distractions.rules(for: "orf.at", defaults: d), [".banner"])
    }

    func testApplyScriptEscapes() {
        let js = Distractions.applyScript(["a[href=\"x\"]"])
        XCTAssertTrue(js.contains("smartaf-hide"))
        XCTAssertTrue(js.contains("display:none!important"))
    }
}
