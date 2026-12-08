package at.bennimlr.smartaf.core

import java.time.LocalDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class LearningTest {
    private val catalog by lazy { TestData.shared; LearningCatalog.load(TestData.read("learning.json")) }

    @Test
    fun catalogLoads() {
        assertEquals(12, catalog.categories.size)
        assertTrue(catalog.allResources.size > 150)
        assertEquals(3, catalog.onThisDay.size)
        assertTrue(catalog.search("rom").isNotEmpty())
        val d = LocalDate.of(2026, 12, 8)
        assertEquals(catalog.daily(5, d), catalog.daily(5, d))
        assertEquals(5, catalog.daily(5, d).size)
    }

    @Test
    fun background() {
        val m = Background.matches("EZB senkt den Leitzins", "Inflation sinkt", emptyList(), Topic.WIRTSCHAFT, catalog)
        assertTrue(m.isNotEmpty())
        assertEquals("Zinsen & Notenbanken", m.first().reason)
        assertTrue(m.groupBy { it.resource.source }.values.all { it.size <= 2 })
        assertTrue(Background.matches("Neue Studie zu Kaffee", "", emptyList(), Topic.ALLGEMEIN, catalog).size <= 5)
    }
}
