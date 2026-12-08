package at.bennimlr.smartaf.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class ClustererTest {
    private val now = 1_800_000_000_000L
    private fun art(id: String, title: String, outlet: String, minutesAgo: Long = 10, topic: Topic = Topic.ALLGEMEIN) =
        Article(id, title, "", id, now - minutesAgo * 60_000, null, "f-$outlet", outlet, topic)

    @Test fun groupsSameEvent() {
        TestData.shared
        val list = listOf(
            art("a", "Nationalrat beschließt Budget für 2027", "orf", topic = Topic.POLITIK),
            art("b", "Budget 2027: Nationalrat beschließt Doppelbudget", "derstandard"),
            art("c", "Neue Studie zu Kaffee und Schlaf", "bbc"),
            art("a", "Nationalrat beschließt Budget für 2027", "orf"),
        )
        val stories = Clusterer.stories(list) { if (it == "orf") 66 else 10 }
        assertEquals(2, stories.size)
        val budget = stories.first { it.articles.size == 2 }
        assertEquals("orf", budget.lead.outletId, "vertrauenswürdigstes Medium vorne")
        assertEquals(Topic.POLITIK, budget.topic)
    }

    @Test fun keywordsFoldAndShorten() {
        TestData.shared
        val k = Clusterer.keywords("Selenskyjs Rede über die Ukraine")
        assertTrue("selens" in k)
        assertTrue("rede" in k)
        assertTrue("uber" !in k && "die" !in k)
    }

    @Test fun deskInfoAndScore() {
        TestData.shared
        val c = TestData.catalog
        val s = Story("x", listOf(art("x", "Selenskyj trifft Trump in Washington", "orf")))
        assertEquals(setOf("UA", "US"), Desk.info(s, c).countries.toSet())
        val home = Story("y", listOf(art("y", "Budget beschlossen", "orf")))
        assertEquals(listOf("AT"), Desk.info(home, c).countries, "Inlandsmeldung: Land des Mediums")
        val big = Story("z", listOf("orf", "derstandard", "bbc").map { art("z$it", "Gipfel", it) })
        assertTrue(Desk.score(big, now) > Desk.score(home, now))
        assertEquals(LeaningBucket.MITTE_LINKS, LeaningBucket.of(-0.33))
    }
}

class StoryArchiveTest {
    private val day = 86_400_000L
    private val now = 1_800_000_000_000L
    private fun story(id: String, title: String, at: Long) =
        Story(id, listOf(Article(id, title, "", id, at, null, "f", "orf")))

    @Test fun findsEarlierReports() {
        TestData.shared
        val arch = StoryArchive()
        // viele andere Meldungen, damit Stichwörter selten sind
        val filler = (1..200).map { story("f$it", "Allerlei Meldung Nummer$it Wetter$it", now - 5 * day) }
        arch.record(filler + story("old", "Pflegereform: Länder streiten über Finanzierung", now - 3 * day), now - 3 * day)
        val h = arch.history(story("new", "Pflegereform beschlossen, Finanzierung bleibt offen", now), limit = 5)
        assertEquals(listOf("old"), h.map { it.id })
    }
}
