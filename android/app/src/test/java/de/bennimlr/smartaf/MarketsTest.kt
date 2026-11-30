package de.bennimlr.smartaf

import org.junit.Assert.*
import org.junit.BeforeClass
import org.junit.Test
import java.io.File

/** Same expectations as the Mac's MarketsTests, on the exported assets/markets.json */
class MarketsTest {
    companion object {
        @BeforeClass @JvmStatic fun load() { Markets.load(File("src/main/assets/markets.json").readText()) }
    }

    @Test fun termsInHeadlines() {
        assertEquals(listOf("Leitzins", "EZB"), Markets.termsIn("EZB senkt den Leitzins erneut").map { it.name })
        assertEquals(listOf("Leitzins", "Inflation", "Fed"), Markets.termsIn("Fed weighs rate cut as inflation cools").map { it.name })
        assertTrue(Markets.termsIn("Investors are fed up with waiting").isEmpty())
        assertEquals(listOf("Aktienindex"), Markets.termsIn("DAX legt vor Inflationsdaten zu").map { it.name })
        assertTrue(Markets.termsIn("Goldene Zeiten für Bäcker").isEmpty())
    }

    @Test fun modulesAndIdsMatchTheMac() {
        assertEquals(8, Markets.modules.size)
        assertEquals((1..8).toList(), Markets.modules.map { it.number })
        val ids = Markets.allReadings.map { it.id }
        assertEquals(ids.size, ids.toSet().size)
        assertTrue(ids.all { it.startsWith("lp:https://") })
        for (t in Markets.terms) assertNotNull(t.name, Markets.module(t.module))
        assertTrue(Markets.allReadings.count { it.isWikipedia } <= 4)
        assertTrue(Markets.allReadings.none { it.url.contains("/glossary/") })
        assertEquals(9, Markets.allReadings.count { it.isVideo })
    }

    @Test fun pathProgress() {
        val first = Markets.modules[0].readings
        assertEquals(first[0], Markets.progress { false }.nextReading)
        val done = first.map { it.id }.toSet()
        val p = Markets.progress { it in done }
        assertEquals(first.size, p.done)
        assertEquals(Markets.modules[1].id, p.nextModule)
        assertEquals("Stocks rally", Markets.cleanTitle("Stocks rally - Reuters"))
    }
}
