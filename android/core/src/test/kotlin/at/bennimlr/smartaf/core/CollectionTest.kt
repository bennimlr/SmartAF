package at.bennimlr.smartaf.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class CollectionTest {
    @Test
    fun glossary() {
        val g = Glossary()
        assertEquals("Leitzins", g.add("  „Leitzins“, ", 1)!!.term)
        g.add("leitzins", 2)
        assertEquals(1, g.terms.size)
        assertNull(Glossary.clean("eins zwei drei vier fünf sechs sieben"))
        g.add("Österreich", 3); g.add("Inflation", 4)
        assertEquals(listOf("I", "L", "O"), g.grouped().map { it.first })
        assertTrue(g.contains("ÖSTERREICH"))
    }

    @Test
    fun timelineAndStats() {
        val data = LibraryData(
            saved = listOf(SavedItem("https://orf.at/a", "Ukraine Gipfel", "ORF", ReaderKind.ARTICLE, 1_000)),
            highlights = listOf(Highlight(url = "u", itemTitle = "x", quote = "Zitat Ukraine", createdAt = 2_000)),
            notes = listOf(Note(body = "Frankreich", createdAt = 3_000)),
        )
        assertEquals(listOf(Timeline.Kind.NOTE, Timeline.Kind.HIGHLIGHT, Timeline.Kind.SAVED), Timeline.events(data).map { it.kind })
        assertEquals(2, Timeline.events(data, "ukraine").size)
        val cat = TestData.catalog
        val anyRated = cat.outlets.values.first { it.leaning != null && cat.feeds.any { f -> f.outlet == it.id } }
        val entries = mapOf(
            "https://example.org/1" to ReadHistory.Entry(1.0, true, null, 10, ReaderKind.ARTICLE, anyRated.name),
            "https://youtu.be/x" to ReadHistory.Entry(0.2, false, 30.0, 10, ReaderKind.VIDEO, null),
        )
        val s = ReadingStats.compute(entries, cat)
        assertEquals(2, s.total); assertEquals(1, s.finished); assertEquals(1, s.rated)
        assertEquals(anyRated.id, s.outlets.first { it.outlet != null }.outlet!!.id)
        assertEquals(0, ReadingStats.compute(entries, cat, since = 11).total)
    }
}
