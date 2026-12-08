package at.bennimlr.smartaf.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** JSON-Leser für alle Dateien aus `data/`: unbekannte Felder werden ignoriert, damit Mac und Android unabhängig wachsen können. */
val DataJson = Json { ignoreUnknownKeys = true; isLenient = true; explicitNulls = false }

/** Rubrik einer Meldung. */
@Serializable
enum class Topic(val title: String) {
    @SerialName("allgemein") ALLGEMEIN("Allgemein"),
    @SerialName("politik") POLITIK("Politik"),
    @SerialName("wirtschaft") WIRTSCHAFT("Wirtschaft"),
    @SerialName("wissenschaft") WISSENSCHAFT("Wissenschaft"),
    @SerialName("technik") TECHNIK("Technik"),
    @SerialName("kultur") KULTUR("Kultur");

    val id: String get() = name.lowercase()

    companion object {
        fun of(id: String?): Topic? = entries.firstOrNull { it.id == id }
    }
}

/** Ob ein Feed Inland oder Ausland abdeckt (wenn bekannt). */
@Serializable
enum class Scope { @SerialName("national") NATIONAL, @SerialName("international") INTERNATIONAL }

/** Wie frei ein Medium lesbar ist. */
enum class AccessLevel(val id: String, val label: String) {
    FREI("frei", "Gratis"), TEILWEISE("teilweise", "Teils Abo"), ABO("abo", "Premium");

    companion object {
        fun of(id: String?): AccessLevel = entries.firstOrNull { it.id == id } ?: FREI
    }
}

/** Eine Quelle für die Belege (Umfrage, Bewertung). */
@Serializable
data class Basis(val label: String, val url: String)

/** Ein Medium mit Herkunft, Vertrauenswert und politischer Ausrichtung, jeweils mit Beleg. */
@Serializable
data class Outlet(
    val id: String,
    val name: String,
    val country: String,
    val type: String,
    val survey: Survey? = null,
    val leaning: Leaning? = null,
    val reprimands: Reprimands? = null,
    val match: List<String>? = null,
    val political: Boolean? = null,
    val access: String? = null,
) {
    @Serializable data class Survey(val trust: Int, val neither: Int? = null, val distrust: Int? = null, val basis: String)
    @Serializable data class Leaning(val value: Double, val label: String, val basis: String)
    @Serializable data class Reprimands(val count: Int, val year: Int, val basis: String, val cases: Int? = null)

    val accessLevel: AccessLevel get() = AccessLevel.of(access)
    /** Anteil der Befragten, die dem Medium vertrauen (0–100), falls erhoben. */
    val trust: Int? get() = survey?.trust
}

@Serializable
data class Feed(
    val id: String,
    val name: String,
    val outlet: String,
    val url: String,
    val topic: Topic = Topic.ALLGEMEIN,
    val language: String = "de",
    val scope: Scope? = null,
    val paid: Boolean? = null,
)

/** Die feste Quellenliste aus `data/`: Medien mit Bewertung und ihre Feeds. */
class Catalog(val outlets: Map<String, Outlet>, val basis: Map<String, Basis>, val feeds: List<Feed>) {
    fun outlet(id: String): Outlet? = outlets[id]

    /** Medien, die überhaupt Feeds haben (für die Quellenauswahl), nach Land und Name. */
    fun outletsWithFeeds(): List<Outlet> {
        val ids = feeds.map { it.outlet }.toSet()
        return outlets.values.filter { it.id in ids }.sortedWith(compareBy({ it.country }, { it.name }))
    }

    companion object {
        @Serializable private class OutletFile(val basis: Map<String, Basis> = emptyMap(), val outlets: List<Outlet>)
        @Serializable private class FeedFile(val feeds: List<Feed>)

        /** `read` liefert den Inhalt einer Datei aus `data/`, z. B. read("outlets.json"). */
        fun load(read: (String) -> String): Catalog {
            val o = DataJson.decodeFromString<OutletFile>(read("outlets.json"))
            val f = DataJson.decodeFromString<FeedFile>(read("feeds.json"))
            return Catalog(o.outlets.associateBy { it.id }, o.basis, f.feeds)
        }
    }
}

/** Ländernamen für Überschriften (Herkunft der Medien). */
object CountryNames {
    private val names = mapOf(
        "AT" to "Österreich", "DE" to "Deutschland", "CH" to "Schweiz", "GB" to "Großbritannien", "US" to "USA",
        "FR" to "Frankreich", "JP" to "Japan", "AU" to "Australien", "HK" to "Hongkong", "UA" to "Ukraine",
        "CA" to "Kanada", "EU" to "Europa", "INT" to "International",
    )
    fun name(code: String): String = names[code] ?: code
}
