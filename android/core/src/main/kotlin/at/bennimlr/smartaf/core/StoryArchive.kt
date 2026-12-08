package at.bennimlr.smartaf.core

import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.ZoneId
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min

/**
 * Story-Verlauf: merkt sich vergangene Meldungen (Titel, Medium, Link, Stichwörter) für 30 Tage, damit eine neue
 * Meldung ihre Vorgeschichte zeigen kann. Zuordnung über gemeinsame seltene Stichwörter, keine KI. (Wie `StoryArchive.swift`.)
 */
class StoryArchive(list: List<Record> = emptyList()) {
    @Serializable
    data class Record(
        val id: String,
        val title: String,
        val link: String,
        val outletId: String,
        val first: Long,
        val last: Long,
        val outlets: Int,
        val keywords: List<String>,
        /** Einige Berichts-IDs, um dieselbe Meldung später wiederzuerkennen */
        val articleIds: List<String>,
    )

    var records: Map<String, Record> = list.groupBy { it.id }.mapValues { (_, v) -> v.maxBy { it.last } }
        private set
    private var df: Map<String, Int> = emptyMap()
    private var byArticle: Map<String, String> = emptyMap()

    init { reindex() }

    private fun reindex() {
        val d = HashMap<String, Int>(); val b = HashMap<String, String>()
        for (r in records.values) {
            for (k in r.keywords) d[k] = (d[k] ?: 0) + 1
            for (a in r.articleIds) b[a] = r.id
        }
        df = d; byArticle = b
    }

    /** Nach jedem Laden: aktuelle Meldungen aufnehmen bzw. aktualisieren, Altes entfernen. */
    fun record(stories: List<Story>, now: Long = System.currentTimeMillis()) {
        val m = records.toMutableMap()
        for (s in stories) {
            val key = s.articles.firstNotNullOfOrNull { byArticle[it.id] } ?: s.id
            val old = m[key]
            m[key] = Record(
                id = key, title = s.lead.title, link = s.lead.link, outletId = s.lead.outletId,
                first = min(old?.first ?: s.first, s.first), last = max(old?.last ?: s.latest, s.latest),
                outlets = max(old?.outlets ?: 0, s.outletIds.size),
                keywords = core(s).sorted(),
                articleIds = ((old?.articleIds ?: emptyList()) + s.articles.take(5).map { it.id }).toSortedSet().toList().takeLast(8),
            )
        }
        val cutoff = now - KEEP_DAYS * 86_400_000L
        var kept = m.filterValues { it.last >= cutoff }
        if (kept.size > MAX_RECORDS) kept = kept.values.sortedByDescending { it.last }.take(MAX_RECORDS).associateBy { it.id }
        records = kept
        reindex()
    }

    /** Frühere Meldungen zum selben Thema, neueste zuerst. */
    fun history(story: Story, limit: Int = 12): List<Record> {
        val core = core(story)
        if (core.size < 2) return emptyList()
        val own = story.articles.map { it.id }.toSet()
        val n = max(records.size, 50).toDouble()
        // Stichwort gilt als selten, wenn es in höchstens 1,5 % der Meldungen vorkommt
        val rare = max(3, (n * 0.015).toInt())
        val before = story.first - 3 * 3_600_000L
        val scored = ArrayList<Pair<Record, Double>>()
        for (r in records.values) {
            if (r.first >= before || r.articleIds.any { it in own }) continue
            val shared = core.filter { it in r.keywords }
            if (shared.size < 2) continue
            if (shared.none { (df[it] ?: 1) <= rare }) continue
            val score = shared.sumOf { ln(n / max(1, df[it] ?: 1)) }
            val ratio = shared.size.toDouble() / max(1, min(core.size, r.keywords.size))
            // Zwei zufällig gleiche Wörter in einem langen Titel reichen nicht: auch der Anteil muss passen
            if (!((score >= 6 && ratio >= 0.3) || ratio >= 0.6)) continue
            scored.add(r to score)
        }
        // Höchstens zwei Einträge pro Tag (die passendsten), dann zeitlich absteigend
        val perDay = HashMap<java.time.LocalDate, Int>()
        val out = ArrayList<Record>()
        for ((r, _) in scored.sortedByDescending { it.second }) {
            val day = Instant.ofEpochMilli(r.first).atZone(ZoneId.systemDefault()).toLocalDate()
            if ((perDay[day] ?: 0) >= 2) continue
            perDay[day] = (perDay[day] ?: 0) + 1
            out.add(r)
        }
        return out.sortedByDescending { it.first }.take(limit)
    }

    companion object {
        const val KEEP_DAYS = 30L
        const val MAX_RECORDS = 8000

        /** Stichwörter, die die Meldung ausmachen: bei mehreren Berichten die, die in mindestens zwei Titeln stehen */
        fun core(s: Story): Set<String> {
            val sets = s.articles.take(12).map { Clusterer.keywords(it.title) }
            if (sets.size < 2) return sets.firstOrNull() ?: emptySet()
            val count = HashMap<String, Int>()
            for (set in sets) for (k in set) count[k] = (count[k] ?: 0) + 1
            val shared = count.filterValues { it >= 2 }.keys
            return if (shared.size >= 2) shared else Clusterer.keywords(s.lead.title)
        }
    }
}
