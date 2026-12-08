package at.bennimlr.smartaf.core

import java.time.LocalDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class PeopleTest {
    private fun b(vararg kv: Pair<String, String>) = kv.joinToString(",", "{", "}") { (k, v) -> "\"$k\":{\"value\":\"$v\"}" }
    private fun result(vararg rows: String) = """{"results":{"bindings":[${rows.joinToString(",")}]}}"""

    @Test
    fun dates() {
        assertEquals(WDate(1879, 3, 14), People.date("1879-03-14T00:00:00Z"))
        assertEquals("100 v. Chr.", People.date("-0099-07-12T00:00:00Z")!!.yearText)
        assertEquals("Julius Caesar" to null, People.entry("Julius Caesar"))
        assertEquals("Charlemagne" to "Q3044", People.entry("Charlemagne|Q3044"))
        assertEquals(People.stableHash("abc"), People.stableHash("abc"))
    }

    @Test
    fun parse() {
        val hist = People.parseHistory(result(
            b("name" to "Albert Einstein", "p" to "http://www.wikidata.org/entity/Q937", "label" to "Albert Einstein", "sl" to "250", "birth" to "1879-03-14T00:00:00Z", "death" to "1955-04-18T00:00:00Z"),
            b("name" to "Albert Einstein", "p" to "http://www.wikidata.org/entity/Q999", "sl" to "3"),
            b("name" to "Albert Einstein", "p" to "http://www.wikidata.org/entity/Q937", "sl" to "250", "brit" to "biography/Albert-Einstein"),
        ))
        val e = hist["Albert Einstein"]!!
        assertEquals("Q937", e.id); assertEquals("1879 – 1955", e.lifeText); assertEquals("biography/Albert-Einstein", e.britannica)
        val leaders = People.parseLeaders(result(
            b("iso" to "US", "office" to "staat", "p" to "x/Q1", "labelEn" to "Donald Trump", "label" to "Donald Trump", "rank" to "x#PreferredRank", "start" to "2025-01-20T00:00:00Z"),
            b("iso" to "US", "office" to "regierung", "p" to "x/Q1", "labelEn" to "Donald Trump", "label" to "Donald Trump", "rank" to "x#PreferredRank", "start" to "2025-01-20T00:00:00Z"),
            b("iso" to "AT", "office" to "staat", "p" to "x/Q2", "labelEn" to "Alexander Van der Bellen", "label" to "Alexander Van der Bellen", "rank" to "x#NormalRank"),
        ))
        assertEquals(2, leaders.size)
        assertEquals(Person.Office.BEIDES, leaders.first { it.country == "US" }.office)
        assertTrue(People.mentioned(listOf("Trump trifft Selenskyj"), leaders).any { it.id == "Q1" })
        assertTrue(People.mentioned(listOf("Trumpf im Ärmel"), leaders).isEmpty())
        assertEquals(listOf(true), People.onThisDay(listOf(e), LocalDate.of(2026, 3, 14)).map { it.second })
        val file = People.loadFile(TestData.read("persoenlichkeiten.json"))
        assertTrue(file.groups.sumOf { it.names.size } >= 100)
    }
}
