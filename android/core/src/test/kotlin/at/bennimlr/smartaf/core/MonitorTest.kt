package at.bennimlr.smartaf.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class MonitorTest {
    private fun art(id: String, title: String, outlet: String, t: Long, topic: Topic = Topic.POLITIK) =
        Article(id, title, "", "https://x/$id", t, null, "f", outlet, topic, "de", null)

    @Test
    fun statesAndColumns() {
        TestData.shared
        val now = 100L * 3_600_000
        val a = Story("a", listOf(art("1", "Selenskyj in Kiew", "orf", now - 1000), art("2", "Kiew", "bbc", now - 2000)))
        val b = Story("b", listOf(art("3", "Wahl in Österreich", "orf", now - 5000)))
        val old = Story("c", listOf(art("4", "Alt", "orf", now - 60 * 3_600_000L)))
        val info = mapOf("a" to StoryInfo(listOf("UA")), "b" to StoryInfo(listOf("AT")), "c" to StoryInfo(listOf("AT")))
        val s = Monitor.states(listOf(a, b, old), info, Monitor.Layer.ALLE, Monitor.Period.DAY, now)
        assertEquals(listOf("UA", "AT"), s.map { it.id })
        assertEquals(2, s.first().reports)
        assertEquals(1, s.first { it.id == "AT" }.stories.size)
        val cols = Monitor.columns(s)
        assertEquals(listOf("a", "b"), cols.first { it.id == "europa" }.stories.map { it.id })
        assertTrue(Monitor.countryGeoJson(s).contains("\"id\":\"UA\""))
        assertEquals(0, Monitor.states(listOf(b), info, Monitor.Layer.KLIMA, Monitor.Period.WEEK, now).size)
    }

    @Test
    fun dataFiles() {
        val c = ConflictFile.load(TestData.read("conflicts.json"))
        assertTrue(c.conflicts.isNotEmpty() && c.asOf.isNotEmpty())
        assertTrue(Monitor.conflictGeoJson(c.conflicts).contains("cid"))
        assertEquals(10, Markets.load(TestData.read("markets.json")).items.size)
    }

    @Test
    fun yahoo() {
        val json = """{"chart":{"result":[{"meta":{"regularMarketPrice":110.0,"chartPreviousClose":90.0,"currency":"USD","gmtoffset":0},
            "timestamp":[0,3600,86400,90000],"indicators":{"quote":[{"close":[100.0,null,105.0,110.0]}]}}]}}"""
        val q = Markets.parse(json, Markets.Item("^X", "X", "index"))!!
        assertEquals(100.0, q.previousClose)
        assertEquals(10.0, q.change, 0.0001)
        assertEquals(listOf(100.0, 105.0, 110.0), q.closes)
        assertEquals("18.235", Markets.format(18234.6))
    }
}
