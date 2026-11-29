package de.bennimlr.smartaf

import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import java.io.File

/** Same expectations as TrustScoreTests on the Mac */
class TrustTest {
    @Before fun load() {
        val f = listOf("src/main/assets/outlets.json", "app/src/main/assets/outlets.json").map(::File).first { it.exists() }
        Trust.load(f.readText())
    }

    @Test fun matchesSourceNames() {
        assertEquals("orf", Trust.outlet("ORF News")?.id)
        assertEquals("orf", Trust.outlet("science.ORF.at")?.id)
        assertEquals("derstandard", Trust.outlet("Der Standard – Wissenschaft")?.id)
        assertEquals("spiegel", Trust.outlet("DER SPIEGEL")?.id)
        assertEquals("zdf", Trust.outlet("ZDFheute")?.id)
        assertEquals("dw", Trust.outlet("DW (English)")?.id)
        assertEquals("guardian", Trust.outlet("The Guardian – The Long Read")?.id)
        assertNull(Trust.outlet("Kurzgesagt"))
    }

    @Test fun scores() {
        val orf = Trust.compute("ORF News", "Budget beschlossen", "https://orf.at/1")
        val krone = Trust.compute("Kronen Zeitung", "Budget beschlossen", "https://krone.at/1")
        assertTrue(orf.score > krone.score)
        assertTrue(Trust.compute("Bild", "X", "https://bild.de/x").isLow)
        val base = Trust.compute("tagesschau", "Wahl", "https://tagesschau.de/a").score
        assertTrue(Trust.compute("tagesschau", "Wahl", "https://tagesschau.de/a", outletsReporting = 4).score > base)
        assertEquals(Trust.Kind.OPINION, Trust.compute("tagesschau", "Kommentar: Wahl", "https://tagesschau.de/kommentar/a").kind)
        assertEquals(Trust.Kind.AGENCY, Trust.kind("Regierung tritt zurück", "https://x.at/a", "Wien (APA) – Die Regierung"))
        val rated = Trust.compute("Kurzgesagt", "Black holes", "https://youtube.com/x", myAverage = 5.0, myCount = 6)
        assertEquals(4, rated.dots)
        assertFalse(rated.thinData)
    }

    @Test fun leaning() {
        val g = Trust.leaning("The Guardian", "news")
        assertTrue(g is Trust.LeaningState.Rated && g.value < -0.4 && g.label == "links")
        assertEquals(Trust.LeaningState.Unpolitical, Trust.leaning("Quanta Magazine", "science"))
        assertEquals(Trust.LeaningState.Unpolitical, Trust.leaning("Kurzgesagt", "science"))
        assertEquals(Trust.LeaningState.Unrated, Trust.leaning("Irgendein Blog", "news"))
        val st = Trust.leaning("Der Standard – International", "news")
        assertTrue(st is Trust.LeaningState.Rated && st.value < 0)
        assertEquals(Trust.LeaningState.Unrated, Trust.leaning("Kronen Zeitung", "news"))
    }
}
