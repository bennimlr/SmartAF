import XCTest
import AppKit
@testable import SmartAF

final class MemoryTests: XCTestCase {
    func testLargeImagesAreDownsampled() throws {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 3000, pixelsHigh: 2000, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let data = try XCTUnwrap(rep.representation(using: .jpeg, properties: [:]))
        let cg = try XCTUnwrap(ImageMemory.downsample(data))
        XCTAssertEqual(max(cg.width, cg.height), ImageMemory.maxPixel)
        XCTAssertEqual(cg.width, 1200); XCTAssertEqual(cg.height, 800, "Seitenverhältnis bleibt")
    }
}

@MainActor
final class ReaderReleaseTests: XCTestCase {
    /// Ein geschlossener Artikel muss samt WebView freigegeben werden, auch wenn Rückrufe ihn festhalten
    func testClosedArticleIsReleased() {
        weak var weakController: ArticleController?
        autoreleasepool {
            let c = ArticleController(url: URL(string: "about:blank")!)
            // Wie in der Ansicht: Rückrufe, die den Controller festhalten (Kreis)
            c.webView.onMarkRequest = { _ in _ = c.title }
            c.onProgress = { _ in _ = c.title }
            c.savedQuotes = { [c.title] }
            weakController = c
            c.teardown()
        }
        XCTAssertNil(weakController, "Controller bleibt nach dem Schließen nicht im Speicher")
    }
}
