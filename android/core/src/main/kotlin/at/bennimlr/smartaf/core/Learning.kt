package at.bennimlr.smartaf.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/** Art einer Lernquelle */
@Serializable
enum class ResourceKind(val title: String) {
    @SerialName("artikel") ARTIKEL("Artikel"),
    @SerialName("video") VIDEO("Video"),
    @SerialName("podcast") PODCAST("Podcast"),
    @SerialName("doku") DOKU("Doku"),
    @SerialName("kurs") KURS("Kurs"),
    @SerialName("website") WEBSITE("Website"),
}

/** Eine Lernquelle: immer von einer seriösen Stelle, nie von KI geschrieben. */
@Serializable
data class Resource(
    val id: String,
    val title: String,
    val source: String,
    val kind: ResourceKind,
    val url: String,
    val lang: String = "de",
    val tags: List<String> = emptyList(),
    val feed: String? = null,
    val free: Boolean? = null,
    /** Unterthema innerhalb der Kategorie (z. B. „Antike & Mittelalter“) */
    val topic: String? = null,
)

@Serializable
data class LearnCategory(val id: String, val title: String, val symbol: String, val color: String, val resources: List<Resource>)

@Serializable
data class OnThisDaySource(val id: String, val name: String, val feed: String)

/** Der Lernkatalog aus `data/learning.json` (gemeinsam mit der Mac-App). */
@Serializable
data class LearningCatalog(
    val categories: List<LearnCategory> = emptyList(),
    val onThisDay: List<OnThisDaySource> = emptyList(),
    val lookup: List<LookupSite> = emptyList(),
) {
    val allResources: List<Resource> get() = categories.flatMap { it.resources }

    fun category(of: Resource): LearnCategory? = categories.firstOrNull { c -> c.resources.any { it.id == of.id } }

    /** Suche über alle Lernquellen (Titel, Quelle, Unterthema, Kategorie, Schlagwörter); alle Wörter müssen vorkommen */
    fun search(query: String): List<Resource> {
        val words = Clusterer.fold(query).split(" ").filter { it.isNotBlank() }
        if (words.isEmpty()) return emptyList()
        return categories.flatMap { c ->
            c.resources.filter { r ->
                val hay = Clusterer.fold((listOf(r.title, r.source, r.topic ?: "", c.title) + r.tags).joinToString(" "))
                words.all { hay.contains(it) }
            }
        }.distinctBy { it.id }
    }

    /** Täglich wechselnde Auswahl (gleich für den ganzen Tag, wie am Mac) */
    fun daily(count: Int, date: LocalDate = LocalDate.now()): List<Resource> {
        val all = allResources
        if (all.isEmpty()) return emptyList()
        // Tage seit Beginn der Zeitrechnung wie Calendar.ordinality(.day, in: .era) am Mac
        val day = date.toEpochDay() + 719_163
        return (0 until minOf(count, all.size)).map { all[((day * 7 + it * 13) % all.size).toInt()] }
    }

    companion object {
        fun load(json: String): LearningCatalog = DataJson.decodeFromString(serializer(), json)
    }
}

/** Eine Podcast-Folge */
data class Episode(
    val id: String,
    val title: String,
    val summary: String,
    val published: Long,
    val audio: String?,
    val transcript: String?,
    val link: String?,
    val image: String?,
    val duration: String? = null,
)

object Podcasts {
    fun episodes(entries: List<FeedParser.Entry>): List<Episode> = entries.mapNotNull { e ->
        val title = Plain.plain(e.title, 300)
        if (title.isEmpty()) return@mapNotNull null
        Episode(
            id = e.audio ?: (e.link + title), title = title, summary = Plain.plain(e.summary, 400), published = e.date ?: 0,
            audio = e.audio, transcript = e.transcript, link = e.link.ifEmpty { null }, image = e.image, duration = e.duration,
        )
    }.sortedByDescending { it.published }

    /** „An diesem Tag“: Folge von heute, sonst die neueste */
    fun today(episodes: List<Episode>, now: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()): Episode? =
        episodes.firstOrNull { Instant.ofEpochMilli(it.published).atZone(zone).toLocalDate() == now } ?: episodes.firstOrNull()

    fun isToday(e: Episode, now: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()) =
        Instant.ofEpochMilli(e.published).atZone(zone).toLocalDate() == now
}

/**
 * „Hintergrund zur Meldung“: passende Lernquellen aus dem kuratierten Katalog. Rein regelbasiert über Stichwörter,
 * Länder und Rubrik. Es wird kein Text erzeugt, nur ausgewählt. Wie `Background.swift`.
 */
object Background {
    data class Match(val resource: Resource, val reason: String, val score: Int)

    private val topicCategory = mapOf(
        Topic.POLITIK to "politik", Topic.WIRTSCHAFT to "wirtschaft", Topic.WISSENSCHAFT to "wissenschaft",
        Topic.TECHNIK to "technik", Topic.KULTUR to "kultur",
    )

    fun matches(story: Story, countries: List<String>, catalog: LearningCatalog, limit: Int = 5): List<Match> {
        val others = story.articles.drop(1).take(3).joinToString(" ") { it.title }
        return matches(story.lead.title, story.lead.summary + " " + others, countries, story.topic, catalog, limit)
    }

    fun matches(title: String, summary: String, countries: List<String>, topic: Topic, catalog: LearningCatalog, limit: Int = 5): List<Match> {
        // Titel zählt doppelt: er sagt am klarsten, worum es geht
        val inTitle = Themen.conceptsIn(title)
        val inText = Themen.conceptsIn(summary).filter { c -> inTitle.none { it.label == c.label } }
        val weights = HashMap<String, Pair<Int, String>>()
        fun add(tag: String, w: Int, why: String) {
            if ((weights[tag]?.first ?: 0) < w) weights[tag] = w to why
        }
        for (c in inTitle) c.tags.forEachIndexed { i, t -> add(t, if (i == 0) 4 else 3, c.label) }
        for (c in inText) c.tags.forEachIndexed { i, t -> add(t, if (i == 0) 2 else 1, c.label) }
        for (id in countries.take(2)) {
            val name = Geo.byId[id]?.name ?: id
            for (t in Themen.countryTags[id].orEmpty()) add(t, 2, name)
        }
        if (weights.isEmpty()) return emptyList()

        val preferred = topicCategory[topic]
        val out = ArrayList<Match>()
        val seen = HashSet<String>()
        for (cat in catalog.categories) for (r in cat.resources) {
            if (!seen.add(r.id)) continue
            var score = 0
            var best = 0 to ""
            for (t in r.tags) weights[t]?.let { w ->
                score += w.first
                if (w.first > best.first) best = w
            }
            if (score <= 0) continue
            if (cat.id == preferred) score += 1
            out.add(Match(r, best.second, score))
        }
        // Nicht zu viel vom Gleichen: höchstens zwei Quellen derselben Stelle
        val perSource = HashMap<String, Int>()
        return out.sortedWith(compareByDescending<Match> { it.score }.thenBy { it.resource.title })
            .filter { m -> (perSource.merge(m.resource.source, 1, Int::plus) ?: 0) <= 2 }
            .take(limit)
    }
}
