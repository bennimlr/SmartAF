package at.bennimlr.smartaf.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class FeedTest {
    private val rss = """<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:media="http://search.yahoo.com/mrss/" xmlns:content="http://purl.org/rss/1.0/modules/content/">
<channel><title>Test</title>
<item>
  <title><![CDATA[Nationalrat beschließt Budget &amp; mehr]]></title>
  <link>http://example.org/a?utm_source=x&amp;id=5#top</link>
  <description><![CDATA[<p>Der <b>Anriss</b> mit Bild <img src="https://img.example/a.jpg"></p>]]></description>
  <pubDate>Mon, 07 Dec 2026 14:05:00 +0100</pubDate>
  <media:thumbnail url="https://img.example/small.jpg" width="120"/>
  <media:content url="https://img.example/big.jpg" width="1200" medium="image"/>
</item>
<item>
  <title>Ohne Link</title>
</item>
</channel></rss>"""

    private val atom = """<?xml version="1.0" encoding="utf-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
 <entry>
  <title>Atom-Meldung</title>
  <link rel="alternate" href="https://example.org/b"/>
  <link rel="enclosure" href="https://example.org/b.mp3"/>
  <published>2026-12-07T10:00:00Z</published>
  <summary>Kurz</summary>
 </entry>
</feed>"""

    @Test fun parsesRss() {
        val e = FeedParser.parse(rss.reader(), TestData::parser)
        assertEquals(2, e.size)
        assertEquals("https://img.example/big.jpg", e[0].image, "größtes Bild")
        assertNotNull(e[0].date)
        val feed = Feed("t", "Test", "orf", "https://example.org/rss")
        val now = e[0].date!! + 3_600_000
        val a = FeedParser.articles(e, feed, now)
        assertEquals(1, a.size, "Eintrag ohne Link fällt weg")
        assertEquals("https://example.org/a?id=5", a[0].id)
        assertEquals("Nationalrat beschließt Budget & mehr", a[0].title)
        assertEquals("Der Anriss mit Bild", a[0].summary)
    }

    @Test fun parsesAtom() {
        val e = FeedParser.parse(atom.reader(), TestData::parser)
        assertEquals(1, e.size)
        assertEquals("https://example.org/b", e[0].link)
        assertEquals(java.time.Instant.parse("2026-12-07T10:00:00Z").toEpochMilli(), e[0].date)
    }

    @Test fun dates() {
        val ref = java.time.Instant.parse("2026-12-07T13:05:00Z").toEpochMilli()
        assertEquals(ref, FeedParser.date("Mon, 07 Dec 2026 14:05:00 +0100"))
        assertEquals(ref, FeedParser.date("Mon, 7 Dec 2026 13:05:00 GMT"))
        // falscher Wochentag stört nicht
        assertEquals(ref, FeedParser.date("Fri, 07 Dec 2026 13:05:00 +0000"))
        assertEquals(ref, FeedParser.date("2026-12-07T14:05:00+01:00"))
        assertEquals(ref, FeedParser.date("2026-12-07T13:05:00.000Z"))
        assertNotNull(FeedParser.date("Mon, 07 Dec 2026 08:05:00 EST"))
        assertNull(FeedParser.date("irgendwann"))
    }

    @Test fun imagesAndText() {
        assertEquals("https://ichef.bbci.co.uk/ace/standard/976/x.jpg", ImageSize.larger("https://ichef.bbci.co.uk/ace/standard/240/x.jpg"))
        assertEquals(
            "https://example.org/og.jpg",
            ImageSize.pageImage("""<meta property="og:image" content="/og.jpg">""", "https://example.org/a/b"),
        )
        assertEquals("a – b", Plain.plain("a &#8211; b"))
        assertTrue(Plain.plain("x ".repeat(400), limit = 20).endsWith("…"))
    }
}
