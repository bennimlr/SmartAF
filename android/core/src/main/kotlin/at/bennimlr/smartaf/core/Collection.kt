package at.bennimlr.smartaf.core

import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

/**
 * Eigenes Glossar: Begriffe, die man beim Lesen markiert. Erklärt wird nicht von der App, sondern über Links zu
 * Nachschlagewerken (Britannica, bpb). Wie `Glossary.swift`.
 */
class Glossary(list: List<Term> = emptyList()) {
    @Serializable
    data class Term(
        val id: String = UUID.randomUUID().toString(),
        val term: String,
        val added: Long,
        /** Seite, auf der der Begriff vorkam */
        val url: String? = null,
        val itemTitle: String? = null,
        /** Eigene Notiz (z. B. Merksatz) */
        val note: String = "",
    )

    var terms: List<Term> = list; private set

    /** Fügt hinzu (ohne Doppelte, Groß/Kleinschreibung und Akzente egal). Gibt den Eintrag zurück. */
    fun add(raw: String, now: Long, url: String? = null, itemTitle: String? = null): Term? {
        val t = clean(raw) ?: return null
        terms.firstOrNull { same(it.term, t) }?.let { return it }
        val term = Term(term = t, added = now, url = url, itemTitle = itemTitle)
        terms = terms + term
        return term
    }

    fun contains(raw: String): Boolean = clean(raw)?.let { t -> terms.any { same(it.term, t) } } ?: false
    fun setNote(id: String, note: String) { terms = terms.map { if (it.id == id) it.copy(note = note) else it } }
    fun remove(id: String) { terms = terms.filterNot { it.id == id } }

    /** Alphabetisch, nach Anfangsbuchstaben gruppiert (Umlaute bei ihrem Grundbuchstaben) */
    fun grouped(query: String = ""): List<Pair<String, List<Term>>> {
        val q = Clusterer.fold(query.trim())
        val list = terms.filter { q.isEmpty() || listOf(it.term, it.note, it.itemTitle ?: "").any { f -> Clusterer.fold(f).contains(q) } }
            .sortedBy { Clusterer.fold(it.term) }
        return list.groupBy { Clusterer.fold(it.term).take(1).uppercase() }.toSortedMap().map { it.key to it.value }
    }

    companion object {
        /** Begriff aus einer Auswahl: getrimmt, ohne Satzzeichen am Rand, höchstens 6 Wörter */
        fun clean(s: String): String? {
            val t = s.trim { it.isWhitespace() || !(it.isLetterOrDigit()) }.replace(Regex("\\s+"), " ")
            if (t.isEmpty() || t.length > 80 || t.split(" ").size > 6) return null
            return t
        }

        private fun same(a: String, b: String) = Clusterer.fold(a) == Clusterer.fold(b)
    }
}

/** Zeitleiste aus der eigenen Bibliothek. Mit Suchbegriff wird daraus die Chronik eines Themas. */
object Timeline {
    enum class Kind { SAVED, HIGHLIGHT, NOTE }

    data class Event(
        val id: String,
        val date: Long,
        val kind: Kind,
        /** Hauptzeile: Titel, Zitat oder Notiztext */
        val text: String,
        val itemTitle: String?,
        val source: String?,
        val url: String?,
        val readerKind: ReaderKind?,
    )

    fun events(data: LibraryData, query: String = ""): List<Event> {
        val out = ArrayList<Event>()
        data.saved.mapTo(out) { Event("s" + it.url, it.savedAt, Kind.SAVED, it.title, it.title, it.source, it.url, it.kind) }
        data.highlights.mapTo(out) { Event("h" + it.id, it.createdAt, Kind.HIGHLIGHT, it.quote, it.itemTitle, it.source, it.url, it.kind) }
        data.notes.mapTo(out) { Event("n" + it.id, it.createdAt, Kind.NOTE, it.body.ifEmpty { it.displayTitle }, it.itemTitle, null, it.url, null) }
        val q = Clusterer.fold(query.trim())
        val filtered = if (q.isEmpty()) out else out.filter { e -> listOf(e.text, e.itemTitle ?: "", e.source ?: "").any { Clusterer.fold(it).contains(q) } }
        return filtered.sortedByDescending { it.date }
    }

    /** Nach Tagen gruppiert, neuester Tag zuerst */
    fun byDay(events: List<Event>, zone: ZoneId = ZoneId.systemDefault()): List<Pair<LocalDate, List<Event>>> =
        events.groupBy { Instant.ofEpochMilli(it.date).atZone(zone).toLocalDate() }
            .toSortedMap(compareByDescending { it }).map { (d, e) -> d to e.sortedByDescending { it.date } }
}

/**
 * Lesestatistik: was gelesen, angeschaut und gehört wurde, nach Medium, Land und politischer Ausrichtung.
 * Zeigt die eigene Blase und schlägt seriöse Medien aus wenig gelesenen Richtungen vor. Reine Zählung.
 */
data class ReadingStats(
    val total: Int = 0,
    val finished: Int = 0,
    val byKind: Map<ReaderKind, Int> = emptyMap(),
    val outlets: List<OutletCount> = emptyList(),
    val buckets: Map<LeaningBucket, Int> = emptyMap(),
    /** Gelesenes von Nachrichtenmedien ohne Ausrichtungs-Bewertung */
    val unrated: Int = 0,
    val countries: List<Pair<String, Int>> = emptyList(),
    /** Durchschnittliche Ausrichtung (-1 links … 1 rechts), nur bewertete Medien */
    val averageLeaning: Double? = null,
) {
    data class OutletCount(val name: String, val outlet: Outlet?, val count: Int)

    val rated: Int get() = buckets.values.sum()

    /** Richtungen, die man kaum liest (unter 15 % des Bewerteten), außer den Rändern */
    val underrepresented: List<LeaningBucket>
        get() = if (rated < 3) emptyList() else listOf(LeaningBucket.MITTE_LINKS, LeaningBucket.MITTE, LeaningBucket.MITTE_RECHTS)
            .filter { (buckets[it] ?: 0).toDouble() / rated < 0.15 }

    /** Seriöse Medien aus wenig gelesenen Richtungen, die man noch nicht liest (keine Boulevard-, keine Rand-Medien) */
    fun suggestions(catalog: Catalog, limit: Int = 4): List<Outlet> {
        val read = outlets.mapNotNull { it.outlet?.id }.toSet()
        val wanted = underrepresented.toSet()
        return catalog.outlets.values.filter { o ->
            val l = o.leaning ?: return@filter false
            LeaningBucket.of(l.value) in wanted && o.id !in read &&
                o.type in setOf("quality", "public", "magazine", "agency") && catalog.feeds.any { it.outlet == o.id }
        }.sortedWith(compareByDescending<Outlet> { it.trust ?: 50 }.thenByDescending { it.name }).take(limit)
    }

    companion object {
        /** Domains, die nicht wie das Medium heißen */
        private val hostAliases = mapOf(
            "nytimes" to "nyt", "washingtonpost" to "wapo", "theguardian" to "guardian", "bbci" to "bbc", "bbc" to "bbc",
            "sueddeutsche" to "sz", "spiegel" to "spiegel", "tagesschau" to "tagesschau", "zeit" to "zeit", "derstandard" to "derstandard",
            "diepresse" to "diepresse", "krone" to "krone", "apnews" to "ap", "wsj" to "wsj", "ft" to "ft", "economist" to "economist",
            "salzburg" to "sn", "kleinezeitung" to "kleinezeitung", "faz" to "faz", "welt" to "welt", "dw" to "dw", "npr" to "npr",
            "bloomberg" to "bloomberg", "politico" to "politico", "aljazeera" to "aljazeera", "lemonde" to "lemonde",
            "nzz" to "nzz", "srf" to "srf", "theatlantic" to "theatlantic", "reuters" to "reuters", "yahoo" to "yahoo",
        )

        /** Medium zu einem Eintrag: über den angezeigten Namen, sonst über die Adresse */
        fun outlet(source: String?, url: String, catalog: Catalog): Outlet? {
            val all = catalog.outlets.values
            val s = source?.trim()?.lowercase()
            if (!s.isNullOrEmpty()) {
                all.firstOrNull { it.name.lowercase() == s }?.let { return it }
                all.firstOrNull { it.match.orEmpty().contains(s) }?.let { return it }
            }
            val host = ReaderKind.host(url)
            if (host.isEmpty()) return null
            val parts = host.split(".")
            val domain = if (parts.size >= 2) parts[parts.size - 2] else host
            return all.firstOrNull { o -> o.id == domain || o.match.orEmpty().any { it.replace(" ", "") == domain } }
                ?: hostAliases[domain]?.let { catalog.outlet(it) }
        }

        fun compute(entries: Map<String, ReadHistory.Entry>, catalog: Catalog, since: Long? = null): ReadingStats {
            var total = 0; var finished = 0; var unrated = 0; var leaningSum = 0.0
            val byKind = HashMap<ReaderKind, Int>()
            val perOutlet = LinkedHashMap<String, OutletCount>()
            val perCountry = HashMap<String, Int>()
            val buckets = HashMap<LeaningBucket, Int>()
            for ((url, e) in entries) {
                if (since != null && e.last < since) continue
                if (e.kind == ReaderKind.FEED) continue
                total++
                if (e.done) finished++
                byKind[e.kind] = (byKind[e.kind] ?: 0) + 1
                val o = outlet(e.source, url, catalog)
                val name = o?.name ?: e.source ?: ReaderKind.host(url).ifEmpty { "?" }
                val key = o?.id ?: name
                perOutlet[key] = OutletCount(name, o, (perOutlet[key]?.count ?: 0) + 1)
                if (o != null) {
                    perCountry[o.country] = (perCountry[o.country] ?: 0) + 1
                    val l = o.leaning
                    if (l != null) {
                        val b = LeaningBucket.of(l.value)
                        buckets[b] = (buckets[b] ?: 0) + 1
                        leaningSum += l.value
                    } else if (o.political == true) unrated++
                }
            }
            val rated = buckets.values.sum()
            return ReadingStats(
                total = total, finished = finished, byKind = byKind,
                outlets = perOutlet.values.sortedWith(compareByDescending<OutletCount> { it.count }.thenBy { it.name }),
                buckets = buckets, unrated = unrated,
                countries = perCountry.entries.sortedByDescending { it.value }.map { it.key to it.value },
                averageLeaning = if (rated > 0) leaningSum / rated else null,
            )
        }
    }
}
