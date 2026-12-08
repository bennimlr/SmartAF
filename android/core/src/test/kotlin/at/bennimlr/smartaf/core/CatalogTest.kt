package at.bennimlr.smartaf.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class CatalogTest {
    @Test fun loadsOutletsAndFeeds() {
        val c = TestData.catalog
        assertTrue(c.feeds.size > 50, "Feeds aus data/feeds.json")
        assertTrue(c.outlets.size > 30)
        // Jeder Feed gehört zu einem bekannten Medium
        for (f in c.feeds) assertTrue(c.outlet(f.outlet) != null, "Medium fehlt für ${f.id}")
        assertEquals(66, c.outlet("orf")?.trust)
    }

    @Test fun sourceSelectionFollowsAccessFilter() {
        val c = TestData.catalog
        val premium = c.outlets.values.first { it.accessLevel == AccessLevel.ABO }
        val free = c.outlets.values.first { it.accessLevel == AccessLevel.FREI }
        var s = SourceSelection()
        assertTrue(s.shows(premium.id, c))
        s = s.copy(access = SourceSelection.AccessFilter.NUR_GRATIS)
        assertFalse(s.shows(premium.id, c))
        assertTrue(s.shows(free.id, c))
        s = s.set(free.id, on = false)
        assertFalse(s.shows(free.id, c))
        // Unbekannte Medien (Lernpakete) bleiben an
        assertTrue(s.shows("paket-feed", c))
    }

    @Test fun outletsWithFeedsSortedByCountry() {
        val list = TestData.catalog.outletsWithFeeds()
        assertEquals(list.sortedWith(compareBy({ it.country }, { it.name })), list)
    }
}

class LookupTest {
    @Test
    fun sitesAndTerm() {
        TestData.shared
        val sites = Lookup.load(TestData.read("learning.json"))
        kotlin.test.assertTrue(sites.any { it.name == "Britannica" })
        kotlin.test.assertTrue(sites.first().url("Kalter Krieg").contains("Kalter+Krieg"))
        kotlin.test.assertEquals("Frankreich", Lookup.term("Wahl in Paris", listOf("FR")))
        kotlin.test.assertEquals("Zentralbank", Lookup.term("Die Zentralbank senkt Zinsen", emptyList()))
    }
}
