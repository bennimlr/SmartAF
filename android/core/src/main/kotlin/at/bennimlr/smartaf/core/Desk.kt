package at.bennimlr.smartaf.core

import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.pow

/** Politische Einordnung eines Mediums, grob in fünf Stufen. */
enum class LeaningBucket(val title: String) {
    LINKS("Links"), MITTE_LINKS("Mitte-links"), MITTE("Mitte"), MITTE_RECHTS("Mitte-rechts"), RECHTS("Rechts");

    /** Grob: links (-1), Mitte (0), rechts (1) – für „Andere Perspektiven“ */
    val side: Int get() = if (ordinal < 2) -1 else if (ordinal > 2) 1 else 0

    companion object {
        fun of(value: Double): LeaningBucket = when {
            value < -0.5 -> LINKS
            value < -0.15 -> MITTE_LINKS
            value <= 0.15 -> MITTE
            value <= 0.5 -> MITTE_RECHTS
            else -> RECHTS
        }
    }
}

/** Filter oben in der News-Ansicht. */
data class NewsFilter(
    val topic: Topic? = null,
    val region: Region? = null,
    val country: String? = null,
    /** Nur Meldungen aus diesen Feeds (Lernpaket) */
    val feedIds: Set<String>? = null,
    val packTitle: String? = null,
    /** Nur Meldungen, über die dieses Medium berichtet */
    val outlet: String? = null,
) {
    val isEmpty: Boolean get() = topic == null && region == null && country == null && feedIds == null && outlet == null
}

/** Einordnung einer Meldung: betroffene Länder. */
data class StoryInfo(val countries: List<String>) {
    val regions: List<Region> get() = countries.mapNotNull { Geo.byId[it]?.region }.distinct()
}

/** Ordnet, filtert und sucht Gegenperspektiven. Alles regelbasiert, keine KI. (Wie `Desk.swift`.) */
object Desk {
    fun info(story: Story, catalog: Catalog): StoryInfo {
        val text = story.articles.take(6).joinToString(" ") { it.title + " " + it.summary }
        var found = Geo.countries(text)
        if (found.isEmpty() && story.lead.scope != Scope.INTERNATIONAL) {
            val home = catalog.outlet(story.lead.outletId)?.country
            // Inlandsmeldung ohne Ortsangabe: Land des Mediums
            if (home != null && Geo.byId[home] != null && story.articles.all { catalog.outlet(it.outletId)?.country == home }) {
                found = listOf(home)
            }
        }
        return StoryInfo(found.take(3))
    }

    /** Wichtigkeit: wie viele Medien berichten, wie frisch ist es, ist es eine Eilmeldung. */
    fun score(story: Story, now: Long): Double {
        val age = max(0L, now - story.latest) / 3_600_000.0
        val outlets = story.outletIds.size.toDouble()
        val breaking = if (story.articles.any { it.isBreaking } && age < 3) 2.0 else 0.0
        return (outlets.pow(1.4) + breaking) * exp(-age / 12)
    }

    fun matches(story: Story, info: StoryInfo?, filter: NewsFilter): Boolean {
        filter.topic?.let { t -> if (story.topic != t && story.articles.none { it.topic == t }) return false }
        filter.country?.let { c -> if (info?.countries?.contains(c) != true) return false }
        filter.region?.let { r -> if (info?.regions?.contains(r) != true) return false }
        filter.feedIds?.let { f -> if (story.articles.none { it.feedId in f }) return false }
        filter.outlet?.let { o -> if (story.articles.none { it.outletId == o }) return false }
        return true
    }

    /** Beim Zeitungsfilter steht der Bericht dieses Mediums vorne. */
    fun leading(story: Story, outlet: String?): Story {
        if (outlet == null || story.lead.outletId == outlet) return story
        val mine = story.articles.filter { it.outletId == outlet }
        if (mine.isEmpty()) return story
        return Story(story.id, mine + story.articles.filter { it.outletId != outlet })
    }

    /** Eilmeldungen: als Eilmeldung markiert oder von vielen Medien gleichzeitig in den letzten 2 Stunden. */
    fun isBreaking(story: Story, now: Long): Boolean {
        val fresh = now - story.first < 2 * 3_600_000L
        return fresh && (story.articles.any { it.isBreaking } || story.outletIds.size >= 5)
    }

    /** Berichte aus anderen Lagern: zuerst aus derselben Meldung, sonst ähnliche Meldungen aus den letzten 2 Tagen. */
    fun perspectives(story: Story, all: List<Story>, catalog: Catalog): Map<LeaningBucket, List<Article>> {
        fun bucket(a: Article) = catalog.outlet(a.outletId)?.leaning?.let { LeaningBucket.of(it.value) }
        val result = LinkedHashMap<LeaningBucket, MutableList<Article>>()
        val seen = HashSet<String>()
        fun add(a: Article) {
            val b = bucket(a) ?: return
            if (!seen.add(a.outletId)) return
            result.getOrPut(b) { mutableListOf() }.add(a)
        }
        story.articles.forEach(::add)
        val sides = result.keys.map { it.side }.toSet()
        if (sides.size < 3) {
            val key = Clusterer.keywords(story.lead.title)
            for (other in all) {
                if (other.id == story.id || abs(other.latest - story.latest) >= 48 * 3_600_000L) continue
                for (a in other.articles) {
                    val b = bucket(a) ?: continue
                    if (b.side in sides) continue
                    if (Clusterer.keywords(a.title).count { it in key } >= 2) add(a)
                }
            }
        }
        return result
    }
}
