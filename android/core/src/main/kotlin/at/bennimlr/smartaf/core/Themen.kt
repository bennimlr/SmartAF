package at.bennimlr.smartaf.core

import kotlinx.serialization.Serializable

/** Ein Begriff aus den Nachrichten und die Schlagwörter der Lernquellen, die dazu gehören. */
@Serializable
data class Concept(val label: String, val triggers: List<String>, val tags: List<String>)

/**
 * Wortlisten aus `data/themen.json` (gemeinsam mit der Mac-App): Begriffe für „Hintergrund zur Meldung“,
 * Länder-Schlagwörter, Monitor-Ebenen und Stoppwörter. Keine KI, nur Wortvergleich.
 */
object Themen {
    @Serializable
    private class File(
        val concepts: List<Concept>,
        val countryTags: Map<String, List<String>> = emptyMap(),
        val monitorLayers: Map<String, List<String>> = emptyMap(),
        val stopwords: List<String> = emptyList(),
    )

    var concepts: List<Concept> = emptyList(); private set
    var countryTags: Map<String, List<String>> = emptyMap(); private set
    var monitorLayers: Map<String, Set<String>> = emptyMap(); private set
    var stopwords: Set<String> = emptySet(); private set

    fun load(json: String) {
        val f = DataJson.decodeFromString<File>(json)
        concepts = f.concepts
        countryTags = f.countryTags
        monitorLayers = f.monitorLayers.mapValues { it.value.toSet() }
        stopwords = f.stopwords.toSet()
    }

    /**
     * Begriffe, die in einem Text vorkommen (in Reihenfolge der Liste).
     * Auslöser am Wortanfang; ein Leerzeichen am Ende heißt: nur das ganze Wort.
     */
    fun conceptsIn(text: String): List<Concept> {
        val lower = " " + Geo.tokens(text).joinToString(" ") + " "
        return concepts.filter { c -> c.triggers.any { lower.contains(" $it") } }
    }
}

/** Lädt alle gemeinsamen Wortlisten auf einmal. */
object SharedData {
    fun load(read: (String) -> String) {
        Geo.load(read("geo.json"))
        Themen.load(read("themen.json"))
    }
}
