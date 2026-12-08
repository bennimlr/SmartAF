package at.bennimlr.smartaf.core

import java.text.Normalizer
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Fasst Berichte über dasselbe Ereignis zusammen. Klassischer Wortvergleich, keine KI:
 * zwei Titel gehören zusammen, wenn sie mehrere seltene Wörter teilen und zeitlich nah sind. (Wie `Clusterer.swift`.)
 */
object Clusterer {
    const val WINDOW_MS = 36L * 3600 * 1000

    fun stories(input: List<Article>, trust: (String) -> Int = { 0 }): List<Story> {
        // 1. Gleicher Link = gleicher Bericht; die spezifischere Rubrik behalten
        val byId = LinkedHashMap<String, Article>()
        for (a in input) {
            val old = byId[a.id]
            if (old == null || (old.topic == Topic.ALLGEMEIN && a.topic != Topic.ALLGEMEIN)) byId[a.id] = a
        }
        val articles = byId.values.sortedByDescending { it.published }
        val tokens = articles.map { keywords(it.title) }

        // 2. Kandidaten über gemeinsame Wörter finden; sehr häufige Wörter überspringen
        val index = HashMap<String, MutableList<Int>>()
        tokens.forEachIndexed { i, t -> for (w in t) index.getOrPut(w) { mutableListOf() }.add(i) }
        val uf = UnionFind(articles.size)
        val checked = HashSet<Long>()
        for (list in index.values) {
            if (list.size <= 1 || list.size > 60) continue
            for (x in list.indices) for (y in x + 1 until list.size) {
                val i = list[x]; val j = list[y]
                val key = (min(i, j).toLong() shl 32) or max(i, j).toLong()
                if (!checked.add(key)) continue
                if (same(articles[i], tokens[i], articles[j], tokens[j])) uf.union(i, j)
            }
        }

        // 3. Gruppen bilden; Hauptbericht = vertrauenswürdigstes Medium, bei Gleichstand der früheste
        val groups = HashMap<Int, MutableList<Int>>()
        for (i in articles.indices) groups.getOrPut(uf.find(i)) { mutableListOf() }.add(i)
        return groups.values.map { members ->
            val sorted = members.map { articles[it] }.sortedWith(
                compareByDescending<Article> { trust(it.outletId) }.thenBy { it.published }
            )
            Story(sorted.minOf { it.id }, sorted)
        }.sortedByDescending { it.latest }
    }

    fun same(a: Article, ta: Set<String>, b: Article, tb: Set<String>): Boolean {
        if (abs(a.published - b.published) > WINDOW_MS) return false
        val shared = ta.count { it in tb }
        if (shared < 2) return false
        val ratio = shared.toDouble() / max(1, min(ta.size, tb.size))
        return ratio >= 0.5 || shared >= 4
    }

    private val marks = Regex("\\p{Mn}+")

    /** Kleinschreibung ohne Akzente (für Suche) */
    fun fold(text: String): String = marks.replace(Normalizer.normalize(text.lowercase(), Normalizer.Form.NFD), "")

    /** Bedeutungstragende Wörter eines Titels, auf 6 Zeichen gekürzt (fängt Endungen ab: „Selenskyjs“ = „Selenskyj“). */
    fun keywords(title: String): Set<String> {
        val folded = marks.replace(Normalizer.normalize(title.lowercase(), Normalizer.Form.NFD), "")
        val out = HashSet<String>()
        val sb = StringBuilder()
        fun flush() {
            if (sb.isEmpty()) return
            val w = sb.toString(); sb.setLength(0)
            if (w.length < 3 || w in Themen.stopwords) return
            if (w.all { it.isDigit() } && w.length != 4) return
            out.add(w.take(6))
        }
        for (ch in folded) if (ch.isLetterOrDigit()) sb.append(ch) else flush()
        flush()
        return out
    }
}

class UnionFind(n: Int) {
    private val parent = IntArray(n) { it }
    fun find(x: Int): Int {
        var r = x
        while (parent[r] != r) r = parent[r]
        var c = x
        while (parent[c] != r) { val n = parent[c]; parent[c] = r; c = n }
        return r
    }
    fun union(a: Int, b: Int) { val ra = find(a); val rb = find(b); if (ra != rb) parent[rb] = ra }
}
