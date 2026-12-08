package at.bennimlr.smartaf.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class LibraryTest {
    @Test
    fun saveHighlightNotes() {
        val lib = Library()
        assertTrue(lib.toggleSaved("https://orf.at/a", "", null, ReaderKind.ARTICLE, 1))
        assertEquals("orf.at", lib.data.saved.single().title)
        assertFalse(lib.toggleSaved("https://orf.at/a", "x", null, ReaderKind.ARTICLE, 2))
        assertNull(lib.highlight("u", "t", null, ReaderKind.ARTICLE, "   ", 1))
        val h = lib.highlight("u", "t", null, ReaderKind.ARTICLE, " Zitat ", 1)!!
        assertEquals("Zitat", h.quote)
        lib.updateHighlight(h.copy(note = "n"))
        assertEquals("n", lib.highlights("u").single().note)
        val a = lib.newNote(5, body = "Erste Zeile\nmehr")
        val b = lib.newNote(6)
        lib.updateNote(a.copy(pinned = true))
        assertEquals(listOf(a.id, b.id), lib.board().map { it.id })
        assertEquals("Erste Zeile", lib.note(a.id)!!.displayTitle)
        assertEquals("Neue Notiz", b.displayTitle)
    }

    @Test
    fun history() {
        val h = ReadHistory()
        assertEquals("https://orf.at/a?x=1", ReadHistory.key("http://orf.at/a/?x=1&utm_source=y#top".replace("/?", "?")))
        h.opened("https://orf.at/a", ReaderKind.ARTICLE, "ORF", 1)
        assertEquals("Geöffnet", ReadHistory.partText(ReaderKind.ARTICLE, h.entry("https://orf.at/a/")!!.progress))
        assertTrue(h.progress("https://orf.at/a", ReaderKind.ARTICLE, 0.85, 2))
        assertTrue(h.entry("https://orf.at/a")!!.done)
        h.setDone("https://orf.at/a", ReaderKind.ARTICLE, false, 3)
        assertFalse(h.entry("https://orf.at/a")!!.done)
        assertEquals("ORF", h.entry("https://orf.at/a")!!.source)
    }

    @Test
    fun hiddenAndShare() {
        val a = Article("1", "Titel", "", "https://x.at/1", 0, null, "f", "o", Topic.ALLGEMEIN, "de", null)
        val s = Story("1", listOf(a))
        val hidden = HiddenStories()
        hidden.hide(s, 0)
        assertTrue(hidden.isHidden(s))
        hidden.prune(HiddenStories.KEEP_MS + 1)
        assertFalse(hidden.isHidden(s))
        assertEquals("https://orf.at/s/1" to "Ein Titel", ReadLater.fromShare("Ein Titel https://orf.at/s/1", null))
        assertEquals("https://a.b/c?d=1&e=2" to "T & U", ReadLater.parse("smartaf://save?url=https%3A%2F%2Fa.b%2Fc%3Fd%3D1%26e%3D2&title=T%20%26%20U"))
        assertNull(ReadLater.parse("smartaf://save?url=javascript%3Aalert(1)"))
    }
}
