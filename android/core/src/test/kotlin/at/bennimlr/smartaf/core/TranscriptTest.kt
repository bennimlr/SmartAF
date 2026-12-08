package at.bennimlr.smartaf.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class TranscriptTest {
    @Test
    fun json3() {
        val lines = Transcript.parse("""{"events":[{"tStartMs":0,"segs":[{"utf8":"Hallo"}]},{"tStartMs":1500,"segs":[{"utf8":"Welt."}]},{"tStartMs":4000,"segs":[{"utf8":"Neu"}]}]}""")
        assertEquals(listOf(TranscriptLine(0.0, "Hallo Welt."), TranscriptLine(4.0, "Neu")), lines)
    }

    @Test
    fun vttAndXml() {
        val vtt = "WEBVTT\n\n00:00:01.000 --> 00:00:03.000\n<v Anna>Guten Tag.\n\n00:01:02.500 --> 00:01:04.000\nZweite Zeile."
        assertEquals(listOf(TranscriptLine(1.0, "Guten Tag."), TranscriptLine(62.5, "Zweite Zeile.")), Transcript.parse(vtt))
        val xml = "<transcript><text start=\"2.5\" dur=\"1\">Eins &amp; zwei.</text></transcript>"
        assertEquals("Eins & zwei.", Transcript.parse(xml).single().text)
        assertEquals("1:02:03", Transcript.clock(3723.0))
        assertEquals("4:05", Transcript.clock(245.0))
    }

    @Test
    fun youtubeAndKind() {
        assertEquals("abc123", Transcript.youtubeId("https://www.youtube.com/watch?v=abc123&t=4"))
        assertEquals("xyz", Transcript.youtubeId("https://youtu.be/xyz"))
        assertEquals("s1", Transcript.youtubeId("https://www.youtube.com/shorts/s1"))
        assertNull(Transcript.youtubeId("https://orf.at/stories/1/"))
        assertEquals(ReaderKind.VIDEO, ReaderKind.guess("https://youtu.be/xyz"))
        assertEquals(ReaderKind.PDF, ReaderKind.guess("https://example.org/a/Bericht.PDF"))
        assertEquals(ReaderKind.AUDIO, ReaderKind.guess("https://cdn.example.org/ep1.mp3?x=1"))
        assertEquals(ReaderKind.ARTICLE, ReaderKind.guess("https://orf.at/stories/1/"))
        assertEquals("orf.at", ReaderKind.host("https://www.ORF.at/x"))
    }
}
