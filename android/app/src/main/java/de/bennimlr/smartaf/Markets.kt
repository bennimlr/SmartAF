package de.bennimlr.smartaf

import org.json.JSONObject

/**
 * "Börse & Wirtschaft": the learning path of the Mac app (Sources/SmartAFCore/Markets.swift), exported to
 * assets/markets.json by scripts/android-topics.py. Readings are real pages from specialist sources; their ids
 * ("lp:<url>") are the same on both devices, so progress syncs through the normal item shards.
 */
object Markets {
    const val TOPIC = "markets"

    data class Reading(val title: String, val source: String, val url: String, val minutes: Int) {
        val id get() = "lp:$url"
        val isWikipedia get() = url.contains("wikipedia.org/wiki/")
        val isVideo get() = url.startsWith("https://www.youtube.com/watch?v=")
    }

    data class Term(val name: String, val wiki: String, val module: String, val aliases: List<String>) {
        val wikiURL get() = "https://de.wikipedia.org/wiki/" + wiki.replace(" ", "_")
        val lookupURL get() = lexicon[name] ?: wikiURL
        val lookupSource get() = if (lexicon[name] == null) "Wikipedia" else "Wiener Börse"
    }

    data class Module(val id: String, val number: Int, val title: String, val blurb: String, val readings: List<Reading>) {
        val terms get() = Markets.terms.filter { it.module == id }
    }

    var modules: List<Module> = emptyList(); private set
    var terms: List<Term> = emptyList(); private set
    var lexicon: Map<String, String> = emptyMap(); private set

    fun load(text: String) {
        val j = JSONObject(text)
        val ms = j.getJSONArray("modules")
        modules = (0 until ms.length()).map { i ->
            val m = ms.getJSONObject(i)
            val rs = m.getJSONArray("readings")
            Module(m.getString("id"), m.getInt("number"), m.getString("title"), m.getString("blurb"),
                (0 until rs.length()).map { k -> rs.getJSONObject(k).let { Reading(it.getString("title"), it.getString("source"), it.getString("url"), it.getInt("minutes")) } })
        }
        val ts = j.getJSONArray("terms")
        terms = (0 until ts.length()).map { i ->
            val t = ts.getJSONObject(i)
            val a = t.getJSONArray("aliases")
            Term(t.getString("name"), t.getString("wiki"), t.getString("module"), (0 until a.length()).map { a.getString(it) })
        }
        val lx = j.getJSONObject("lexicon")
        lexicon = lx.keys().asSequence().associateWith { lx.getString(it) }
    }

    fun module(id: String) = modules.firstOrNull { it.id == id }
    val allReadings get() = modules.flatMap { it.readings }

    /** Terms that occur as whole words. Short all-caps aliases (KGV, ECB, …) and "Fed" match case-sensitively. Same rule as the Mac. */
    fun termsIn(text: String, limit: Int = 3): List<Term> {
        if (text.isEmpty()) return emptyList()
        val out = mutableListOf<Term>()
        for (t in terms) {
            if (out.size >= limit) break
            if (t.aliases.any { matches(it, text) }) out += t
        }
        return out
    }

    fun matches(alias: String, text: String): Boolean {
        val letters = alias.filter { it.isLetter() }
        val caseSensitive = (letters.length <= 5 && letters == letters.uppercase()) || alias == "Fed"
        val pattern = "(?<![\\p{L}\\p{N}])" + Regex.escape(alias) + "(?![\\p{L}\\p{N}])"
        val re = if (caseSensitive) Regex(pattern) else Regex(pattern, RegexOption.IGNORE_CASE)
        return re.containsMatchIn(text)
    }

    data class PathProgress(val done: Int, val total: Int, val nextModule: String?, val nextReading: Reading?)

    fun progress(isDone: (String) -> Boolean): PathProgress {
        val all = allReadings
        val done = all.count { isDone(it.id) }
        for (m in modules) m.readings.firstOrNull { !isDone(it.id) }?.let { return PathProgress(done, all.size, m.id, it) }
        return PathProgress(done, all.size, null, null)
    }

    /** "Titel - Reuters" (Google News) → "Titel" */
    fun cleanTitle(title: String): String {
        for (s in listOf(" - Reuters", " – Reuters", " | Reuters")) if (title.endsWith(s)) return title.dropLast(s.length)
        return title
    }
}
