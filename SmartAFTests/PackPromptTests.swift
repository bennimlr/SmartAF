import XCTest
@testable import SmartAF

final class PackPromptTests: XCTestCase {
    func testBundledPromptHasPlaceholderAndRules() {
        let t = PackPrompt.template
        XCTAssertTrue(t.contains("<THEMA>"))
        XCTAssertTrue(t.contains("smartaf-paket"))
        XCTAssertTrue(t.contains("Wikipedia nur"))
    }

    func testTopicIsInserted() {
        let s = PackPrompt.text(topic: "  Habsburger \n")
        XCTAssertTrue(s.contains("**Habsburger**"))
        XCTAssertFalse(s.contains("<THEMA>"))
    }

    func testDocsMatchApp() throws {
        // Die Vorlage in docs/ zeigt denselben Text wie die App
        let docs = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/paket-prompt.md"), encoding: .utf8)
        XCTAssertTrue(docs.contains(PackPrompt.template.trimmingCharacters(in: .whitespacesAndNewlines)))
    }
}
