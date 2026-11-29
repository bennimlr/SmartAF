package de.bennimlr.smartaf

import org.json.JSONObject
import java.util.Locale

/**
 * Trust score 1–5 and left/right leaning per outlet – the same rules as the Mac (SmartAFCore/TrustScore.swift).
 * The outlet list is assets/outlets.json, a copy of data/outlets.json (scripts/gen-outlets.py). Nothing is AI-generated.
 */
object Trust {
    data class Basis(val label: String, val url: String)
    data class Survey(val trust: Int, val neither: Int, val distrust: Int, val brand: String, val basis: String)
    data class Reprimands(val count: Int, val cases: Int?, val year: Int, val basis: String)
    data class Leaning(val value: Double, val label: String, val basis: String)
    data class Outlet(
        val id: String, val name: String, val match: List<String>, val country: String, val type: String, val political: Boolean,
        val survey: Survey?, val reprimands: Reprimands?, val leaning: Leaning?,
    )
    data class Reason(val text: String, val delta: Double, val basis: Basis?)

    enum class Kind { REPORT, OPINION, AGENCY }

    data class Result(val score: Double, val reasons: List<Reason>, val thinData: Boolean, val outlet: Outlet?, val kind: Kind) {
        val dots get() = Math.round(score).toInt().coerceIn(1, 5)
        val isLow get() = score < 2.5
        val label get() = label(score)
    }

    sealed class LeaningState {
        data class Rated(val value: Double, val label: String, val basis: Basis?) : LeaningState()
        object Unrated : LeaningState()
        object Unpolitical : LeaningState()
    }

    var outlets: List<Outlet> = emptyList(); private set
    var basis: Map<String, Basis> = emptyMap(); private set

    fun load(json: String) {
        val j = JSONObject(json)
        val b = j.getJSONObject("basis")
        basis = b.keys().asSequence().associateWith { k -> b.getJSONObject(k).let { Basis(it.getString("label"), it.getString("url")) } }
        val a = j.getJSONArray("outlets")
        outlets = (0 until a.length()).map { i ->
            val o = a.getJSONObject(i)
            val m = o.getJSONArray("match")
            Outlet(
                o.getString("id"), o.getString("name"), (0 until m.length()).map { m.getString(it) }, o.optString("country"),
                o.optString("type"), o.optBoolean("political", true),
                o.optJSONObject("survey")?.let { Survey(it.getInt("trust"), it.getInt("neither"), it.getInt("distrust"), it.getString("brand"), it.getString("basis")) },
                o.optJSONObject("reprimands")?.let { Reprimands(it.getInt("count"), if (it.has("cases")) it.getInt("cases") else null, it.getInt("year"), it.getString("basis")) },
                o.optJSONObject("leaning")?.let { Leaning(it.getDouble("value"), it.getString("label"), it.getString("basis")) },
            )
        }
    }

    /** "tagesschau – Ausland", "Der Standard – Wissenschaft", "ORF News" → the outlet */
    fun outlet(source: String): Outlet? {
        val key = Contrast.outlet(source)
        val full = source.lowercase()
        var best: Outlet? = null
        var len = 0
        for (o in outlets) for (m in o.match) {
            val hit = key == m || key.startsWith("$m ") || (m.length >= 4 && (key.startsWith(m) || full.startsWith(m)))
            if (hit && m.length > len) { best = o; len = m.length }
        }
        return best
    }

    private val opinionTitle = listOf("kommentar:", "kommentar –", "meinung:", "kolumne:", "leitartikel:", "gastkommentar", "gastbeitrag",
        "opinion:", "opinion |", "editorial:", "op-ed", "essay:", "pro & contra", "pro und contra")
    private val opinionPath = listOf("/meinung", "/kommentar", "/kommentare", "/kolumne", "/leitartikel", "/debatte/", "/opinion",
        "/commentisfree", "/leaders/", "/editorials", "/gastkommentar", "/standpunkt")
    private val agencyMarks = listOf("(dpa)", "dpa/", "(apa)", "apa/", "(afp)", "afp/", "(reuters)", "(ap)", "(kna)", "(epd)", "(sda)")

    fun kind(title: String, link: String, summary: String): Kind {
        val t = title.lowercase(); val l = link.lowercase(); val s = summary.lowercase()
        if (opinionTitle.any { t.startsWith(it) || t.contains(" $it") } || opinionPath.any { l.contains(it) }) return Kind.OPINION
        if (agencyMarks.any { s.startsWith(it) || s.contains(" $it") || s.contains("–$it") }) return Kind.AGENCY
        return Kind.REPORT
    }

    fun base(o: Outlet): Pair<Double, List<Reason>>? {
        val reasons = mutableListOf<Reason>()
        var value: Double? = null
        o.survey?.let { s ->
            value = 1 + 4 * s.trust.toDouble() / maxOf(1, s.trust + s.distrust)
            reasons += Reason("${s.trust} % vertrauen ${s.brand}, ${s.distrust} % nicht (Umfrage)", 0.0, basis[s.basis])
        }
        o.reprimands?.let { r ->
            val minus = minOf(1.0, r.count * 0.15)
            value = (value ?: 3.0) - minus
            val text = if (r.count == 0) "Presserat ${r.year}: kein Verstoß" + (r.cases?.let { " bei $it Beschwerden" } ?: "")
                else "Presserat ${r.year}: ${r.count} Verstoß${if (r.count == 1) "" else "e"} gegen den Ehrenkodex"
            reasons += Reason(text, -minus, basis[r.basis])
        }
        return value?.let { it to reasons }
    }

    /**
     * @param outletsReporting distinct outlets with the same story (news only), null = unknown
     * @param myAverage / myCount your stars for this source
     */
    fun compute(source: String, title: String, link: String, summary: String = "", outletsReporting: Int? = null,
                primaryLinks: List<String>? = null, myAverage: Double? = null, myCount: Int = 0): Result {
        val o = outlet(source)
        val reasons = mutableListOf<Reason>()
        var score = 3.0
        var thin = true
        val b = o?.let { base(it) }
        if (b != null) { score = b.first; reasons += b.second; thin = false }
        else reasons += Reason("Für diese Quelle gibt es noch keine Umfrage oder Presserat-Daten", 0.0, null)

        val k = kind(title, link, summary)
        when (k) {
            Kind.OPINION -> { score -= 0.3; reasons += Reason("Meinungsbeitrag: Einschätzung, kein Bericht", -0.3, null) }
            Kind.AGENCY -> { score += 0.2; reasons += Reason("Agenturmeldung: geprüfte Nachrichtenagentur", 0.2, null) }
            Kind.REPORT -> {}
        }
        outletsReporting?.let { n ->
            when {
                n >= 3 -> { score += 0.4; reasons += Reason("$n unabhängige Medien berichten dasselbe", 0.4, null) }
                n == 2 -> { score += 0.2; reasons += Reason("Ein weiteres Medium berichtet dasselbe", 0.2, null) }
                else -> { score -= 0.2; reasons += Reason("Bisher berichtet nur diese Quelle", -0.2, null) }
            }
        }
        if (!primaryLinks.isNullOrEmpty()) {
            score += 0.3
            val host = runCatching { java.net.URI(primaryLinks[0]).host?.removePrefix("www.") }.getOrNull() ?: ""
            reasons += Reason("Verlinkt eine Primärquelle ($host${if (primaryLinks.size > 1) " und ${primaryLinks.size - 1} weitere" else ""})", 0.3, null)
        }
        if (myAverage != null && myCount > 0) {
            val w = minOf(0.5, myCount.toDouble() / (myCount + 4))
            val before = score
            score = score * (1 - w) + myAverage * w
            reasons += Reason("Deine Bewertung: Ø ${label(myAverage)} aus $myCount", score - before, null)
            if (myCount >= 3) thin = false
        }
        return Result(score.coerceIn(1.0, 5.0), reasons, thin, o, k)
    }

    private val politicalTopics = setOf("news", "society")

    fun leaning(source: String, topicId: String?): LeaningState {
        val o = outlet(source)
        if (o != null) {
            if (!o.political) return LeaningState.Unpolitical
            o.leaning?.let { return LeaningState.Rated(it.value.coerceIn(-1.0, 1.0), germanLabel(it.value), basis[it.basis]) }
            return LeaningState.Unrated
        }
        if (topicId != null && topicId !in politicalTopics) return LeaningState.Unpolitical
        return LeaningState.Unrated
    }

    fun germanLabel(v: Double) = when {
        v < -0.5 -> "links"
        v < -0.17 -> "mitte-links"
        v <= 0.17 -> "Mitte"
        v <= 0.5 -> "mitte-rechts"
        else -> "rechts"
    }

    fun label(v: Double): String = String.format(Locale.GERMANY, "%.1f", v)
}
