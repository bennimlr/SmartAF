package at.bennimlr.smartaf.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

class PackTest {
    @Test
    fun boersePack() {
        val text = "Hier ist dein Paket:\n```json\n" + TestData.read("pakete/boerse.json") + "\n```"
        val p = Pack.parse(text)
        assertEquals("boerse", p.id)
        assertTrue(p.steps.isNotEmpty())
        assertTrue(p.newsFeeds.all { it.id.startsWith("pack-boerse-") })
        assertEquals("boerse.json", Pack.fileName(p.id))
        assertEquals(0 to p.steps.sumOf { it.resources.size }, PackProgress.progress(p, emptySet()))
        val again = Pack.parse(Pack.pretty.encodeToString(Pack.serializer(), p))
        assertEquals(p, again)
    }

    @Test
    fun errors() {
        assertTrue(assertFailsWith<Pack.ParseError> { Pack.parse("kein json") }.message!!.contains("kein JSON"))
        assertTrue(assertFailsWith<Pack.ParseError> { Pack.parse("""{"format":"x","id":"a","title":"t","steps":[]}""") }.message!!.contains("format"))
        assertTrue(assertFailsWith<Pack.ParseError> { Pack.parse("""{"format":"smartaf-paket","id":"a","title":"t","steps":[]}""") }.message!!.contains("keine Quellen"))
        val insecure = """{"format":"smartaf-paket","id":"a","title":"t","steps":[{"title":"s","resources":[{"title":"x","source":"y","kind":"artikel","url":"http://x.at"}]}]}"""
        assertTrue(assertFailsWith<Pack.ParseError> { Pack.parse(insecure) }.message!!.contains("https"))
        val missing = """{"format":"smartaf-paket","id":"a","steps":[]}"""
        assertTrue(assertFailsWith<Pack.ParseError> { Pack.parse(missing) }.message!!.contains("JSON-Fehler"))
        assertEquals("Lernpaket zu Rom", PackPrompt.text(" Rom ", "Lernpaket zu <THEMA>"))
    }
}
