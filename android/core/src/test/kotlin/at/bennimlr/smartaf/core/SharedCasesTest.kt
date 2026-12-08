package at.bennimlr.smartaf.core

import kotlinx.serialization.Serializable
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** Dieselben Testfälle wie in der Mac-App (`data/testfaelle.json`): beide Apps müssen gleich einordnen. */
class SharedCasesTest {
    @Serializable class Case(val text: String, val countries: List<String>, val concepts: List<String>)
    @Serializable class Cases(val cases: List<Case>)

    @Test fun listsAreLoaded() {
        TestData.shared
        assertEquals(38, Geo.countries.size)
        assertEquals(27, Themen.concepts.size)
        assertTrue("der" in Themen.stopwords)
        assertEquals(listOf("österreich", "wien"), Themen.countryTags["AT"])
    }

    @Test fun sharedCases() {
        TestData.shared
        val cases = DataJson.decodeFromString<Cases>(TestData.read("testfaelle.json")).cases
        assertTrue(cases.size >= 10)
        for (c in cases) {
            assertEquals(c.countries.toSet(), Geo.countries(c.text).toSet(), "Länder: ${c.text}")
            assertEquals(c.concepts, Themen.conceptsIn(c.text).map { it.label }, "Begriffe: ${c.text}")
        }
    }
}
