package de.bennimlr.smartaf

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ProgressTest {
    private val mac = """{"seen":{"a":"2026-11-27"},"done":{"a":"2026-11-27"},"perDay":{"2026-11-27":3},
        "addedSources":{"history":[{"kind":"podcast","value":"https://x/feed.xml","name":"X","language":"de"}]},
        "hiddenSources":["feed:https://h"],"enabledSources":[],"glossary":{"g1":{"id":"g1","updatedAt":5}},
        "items":{"https://i":{"id":"https://i","title":"I","status":"queued","updatedAt":100,"addedAt":"2026-11-27","progress":0}},
        "highlights":{"h1":{"id":"h1","itemId":"https://i","quote":"q","note":"old","updatedAt":100,"deleted":false}},
        "resurface":{"h:h1":{"stage":1,"due":"2026-12-08"}},"updatedAt":200}"""

    @Test fun mergeKeepsEverythingFromBothSides() {
        val phone = Progress.parse("""{"seen":{"b":"2026-11-28"},"perDay":{"2026-11-27":1,"2026-11-28":2},
            "items":{"https://i":{"id":"https://i","title":"I","status":"done","updatedAt":300}},
            "highlights":{"h1":{"id":"h1","itemId":"https://i","quote":"q","note":"new","updatedAt":50}},
            "resurface":{"h:h1":{"stage":0,"due":"2026-11-30"}},"updatedAt":100}""")
        val m = Progress.merged(phone, Progress.parse(mac))
        assertEquals(setOf("a", "b"), m.json.getJSONObject("seen").keys().asSequence().toSet())
        assertEquals(3, m.json.getJSONObject("perDay").getInt("2026-11-27"))
        assertEquals(2, m.json.getJSONObject("perDay").getInt("2026-11-28"))
        // newer item wins, older highlight loses
        assertEquals("done", m.item("https://i")!!.status.raw)
        assertEquals("old", m.highlights().first().note)
        // sources from the newer copy (the Mac's), unknown fields survive
        assertEquals(1, m.addedSources().size)
        assertTrue(m.json.has("glossary"))
        assertEquals(1, m.json.getJSONObject("resurface").getJSONObject("h:h1").getInt("stage"))
        assertEquals(200L, m.json.getLong("updatedAt"))
    }

    @Test fun canonicalIgnoresKeyOrder() {
        assertEquals(Progress.canonical(JSONObject("""{"b":1,"a":{"y":2.0,"x":"s"}}""")), Progress.canonical(JSONObject("""{"a":{"x":"s","y":2},"b":1}""")))
    }

    @Test fun highlightMustBeVerbatim() {
        assertEquals(null, Highlights.problem("the “quick” fox", "weil", null, "The the \"quick\"   fox jumps"))
        assertTrue(Highlights.problem("slow fox", "weil", null, "the quick fox") != null)
    }
}
