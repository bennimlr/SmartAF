import XCTest
@testable import SmartAF

final class ImageSizeTests: XCTestCase {
    func testFeedPicksLargestImage() {
        let rss = """
        <rss xmlns:media="http://search.yahoo.com/mrss/"><channel><item><title>T</title><link>https://x.org/a</link>
        <media:thumbnail url="https://x.org/small.jpg" width="140"/>
        <media:content url="https://x.org/big.jpg" width="1200" medium="image"/>
        <media:content url="https://x.org/mid.jpg" width="460" medium="image"/>
        </item></channel></rss>
        """
        XCTAssertEqual(FeedParser.parse(Data(rss.utf8)).first?.image, "https://x.org/big.jpg")
    }

    func testBBCThumbnailsAreEnlarged() {
        let u = URL(string: "https://ichef.bbci.co.uk/ace/standard/240/cpsprodpb/abc/live/x.jpg")!
        XCTAssertEqual(ImageSize.larger(u).absoluteString, "https://ichef.bbci.co.uk/ace/standard/976/cpsprodpb/abc/live/x.jpg")
        let other = URL(string: "https://example.org/standard/240/x.jpg")!
        XCTAssertEqual(ImageSize.larger(other), other, "nur bekannte Bildserver")
    }

    func testPageImageFromMetaTags() {
        let base = URL(string: "https://news.example.org/world/1")!
        let a = #"<head><meta property="og:image" content="https://img.example.org/1200.jpg?a=1&amp;b=2"></head>"#
        XCTAssertEqual(ImageSize.pageImage(in: a, base: base)?.absoluteString, "https://img.example.org/1200.jpg?a=1&b=2")
        let b = #"<meta content="/i/big.jpg" name="twitter:image">"#
        XCTAssertEqual(ImageSize.pageImage(in: b, base: base)?.absoluteString, "https://news.example.org/i/big.jpg")
        XCTAssertNil(ImageSize.pageImage(in: "<head></head>", base: base))
    }
}
