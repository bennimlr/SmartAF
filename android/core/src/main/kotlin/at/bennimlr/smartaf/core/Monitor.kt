package at.bennimlr.smartaf.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.contentOrNull
import java.net.URLEncoder

/**
 * Monitor: Lage je Land aus den eigenen seriösen Quellen. Ebenen filtern nach Thema, Kreise wachsen mit der Zahl der
 * Berichte. Alles aus Zählung und festen Listen, keine KI-Zusammenfassungen. Wie `MonitorView.swift` (enum Monitor).
 */
object Monitor {
    enum class Layer(val title: String, val argb: Long) {
        ALLE("Alle", 0xFF5C9EFF), POLITIK("Politik", 0xFF8C8CF2), WIRTSCHAFT("Wirtschaft", 0xFF40C78C),
        KONFLIKTE("Konflikte", 0xFFF2594D), KLIMA("Klima", 0xFF8CD94D), WISSENSCHAFT("Wissenschaft", 0xFFBF80F2);

        /** Begriffe aus themen.json, die zu der Ebene gehören */
        val concepts: Set<String> get() = Themen.monitorLayers[name.lowercase()].orEmpty()

        fun matches(s: Story): Boolean = when (this) {
            ALLE -> true
            POLITIK -> s.topic == Topic.POLITIK
            WIRTSCHAFT -> s.topic == Topic.WIRTSCHAFT || hasConcept(s)
            WISSENSCHAFT -> s.topic == Topic.WISSENSCHAFT || s.topic == Topic.TECHNIK || hasConcept(s)
            KONFLIKTE, KLIMA -> hasConcept(s)
        }

        private fun hasConcept(s: Story): Boolean {
            val text = s.articles.take(3).joinToString(" ") { it.title }
            val c = concepts
            return Themen.conceptsIn(text).any { it.label in c }
        }
    }

    enum class Period(val title: String, val hours: Int) { DAY("24 Std.", 24), TWO_DAYS("48 Std.", 48), WEEK("7 Tage", 168) }

    data class CountryState(val id: String, val name: String, val stories: List<Story>, val reports: Int, val outlets: Set<String>)

    private val byWeight = compareByDescending<Story> { it.outletIds.size }.thenByDescending { it.latest }

    /** Lage je Land: Meldungen der Ebene im Zeitraum, meistberichtete zuerst */
    fun states(stories: List<Story>, info: Map<String, StoryInfo>, layer: Layer, period: Period, now: Long = System.currentTimeMillis()): List<CountryState> {
        val byCountry = LinkedHashMap<String, MutableList<Story>>()
        for (s in stories) {
            if (now - s.latest > period.hours * 3_600_000L || !layer.matches(s)) continue
            for (c in info[s.id]?.countries.orEmpty()) byCountry.getOrPut(c) { mutableListOf() }.add(s)
        }
        return byCountry.mapNotNull { (id, list) ->
            val country = Geo.byId[id] ?: return@mapNotNull null
            CountryState(id, country.name, list.sortedWith(byWeight), list.sumOf { it.articles.size }, list.flatMap { it.outletIds }.toSet())
        }.sortedWith(compareByDescending<CountryState> { it.reports }.thenBy { it.name })
    }

    data class Column(val id: String, val title: String, val stories: List<Story>)

    private val columnSpecs: List<Triple<String, String, (Country) -> Boolean>> = listOf(
        Triple("usa", "USA & Kanada") { c -> c.id in setOf("US", "CA") },
        Triple("europa", "Europa") { c -> c.region == Region.EUROPA },
        Triple("nahost", "Nahost") { c -> c.region == Region.NAHOST },
        Triple("asien", "Asien") { c -> c.region == Region.ASIEN },
        Triple("afrika", "Afrika") { c -> c.region == Region.AFRIKA },
        Triple("latein", "Lateinamerika") { c -> c.region == Region.AMERIKA && c.id !in setOf("US", "CA") },
        Triple("ozeanien", "Ozeanien") { c -> c.region == Region.OZEANIEN },
    )

    /** Spalten nach Weltgegend: je Gegend die meistberichteten Meldungen */
    fun columns(states: List<CountryState>, perColumn: Int = 6): List<Column> = columnSpecs.map { (id, title, includes) ->
        val stories = states.filter { s -> Geo.byId[s.id]?.let(includes) == true }.flatMap { it.stories }
            .distinctBy { it.id }.sortedWith(byWeight).take(perColumn)
        Column(id, title, stories)
    }

    /** Quellen-Zähler: wie viele Medien berichten, und Ø Vertrauen der erhobenen Medien */
    data class Sources(val outlets: Int, val trust: Int?, val rated: Int)

    fun sources(outletIds: Collection<String>, catalog: Catalog): Sources {
        val ids = outletIds.toSet()
        val values = ids.mapNotNull { catalog.outlet(it)?.trust }
        val avg = if (values.isEmpty()) null else Math.round(values.sum().toDouble() / values.size).toInt()
        return Sources(ids.size, avg, values.size)
    }

    /** Kartenpunkt je Land (Breite, Länge): Landesmitte, bei großen Ländern die Hauptstadt (gleiche Liste wie Mac) */
    val centers: Map<String, Pair<Double, Double>> = mapOf(
        "AT" to (47.6 to 14.1), "DE" to (51.2 to 10.4), "CH" to (46.8 to 8.2), "GB" to (53.0 to -1.8), "FR" to (46.6 to 2.4), "IT" to (42.8 to 12.6),
        "ES" to (40.2 to -3.6), "PL" to (52.1 to 19.4), "UA" to (49.0 to 31.4), "RU" to (55.75 to 37.6), "HU" to (47.2 to 19.4), "NL" to (52.2 to 5.5),
        "BE" to (50.6 to 4.6), "EU" to (50.85 to 4.35), "TR" to (39.0 to 35.2), "IL" to (31.4 to 35.0), "PS" to (31.9 to 35.25), "IR" to (32.4 to 53.7),
        "SY" to (35.0 to 38.5), "LB" to (33.9 to 35.9), "SA" to (24.0 to 45.0), "CN" to (39.9 to 116.4), "JP" to (36.2 to 138.3), "IN" to (28.6 to 77.2),
        "KR" to (36.5 to 127.8), "PK" to (30.4 to 69.3), "AF" to (33.9 to 67.7), "US" to (38.9 to -77.0), "CA" to (45.4 to -75.7), "MX" to (19.4 to -99.1),
        "BR" to (-15.8 to -47.9), "AR" to (-34.6 to -58.4), "VE" to (7.1 to -66.2), "ZA" to (-30.6 to 22.9), "EG" to (26.8 to 30.8), "SD" to (15.6 to 30.2),
        "NG" to (9.1 to 8.7), "AU" to (-33.9 to 151.2),
    )

    /** Schnell zu einer Weltgegend springen: Name, Breite, Länge, Zoomstufe */
    val regions = listOf(
        Triple("Welt", 25.0 to 15.0, 0.6), Triple("Europa", 50.0 to 14.0, 2.6), Triple("Nahost", 30.0 to 42.0, 3.0),
        Triple("Amerika", 15.0 to -80.0, 1.4), Triple("Asien", 30.0 to 100.0, 1.8), Triple("Afrika", 3.0 to 20.0, 1.8), Triple("Ozeanien", -28.0 to 145.0, 2.4),
    )

    /** GeoJSON für die Karte: ein Punkt je Land mit Meldungen (id, name, count, reports, size 0…1) */
    fun countryGeoJson(states: List<CountryState>): String {
        val max = (states.maxOfOrNull { it.reports } ?: 1).coerceAtLeast(1)
        val features = states.mapNotNull { s ->
            val (lat, lon) = centers[s.id] ?: return@mapNotNull null
            val size = Math.sqrt(s.reports.toDouble() / max)
            """{"type":"Feature","geometry":{"type":"Point","coordinates":[$lon,$lat]},"properties":{"id":"${s.id}","count":${s.stories.size},"reports":${s.reports},"size":$size}}"""
        }
        return """{"type":"FeatureCollection","features":[${features.joinToString(",")}]}"""
    }

    fun conflictGeoJson(conflicts: List<Conflict>): String {
        val features = conflicts.map { c ->
            """{"type":"Feature","geometry":{"type":"Point","coordinates":[${c.lon},${c.lat}]},"properties":{"cid":"${c.id}","status":"${c.status.name.lowercase()}"}}"""
        }
        return """{"type":"FeatureCollection","features":[${features.joinToString(",")}]}"""
    }
}

/** Konflikt aus dem CFR Global Conflict Tracker (Stand in conflicts.json, `asOf`). */
@Serializable
data class Conflict(
    val id: String,
    val name: String,
    val countries: List<String>,
    val lat: Double,
    val lon: Double,
    val status: Status,
    val impact: Impact,
    val types: List<String> = emptyList(),
) {
    @Serializable
    enum class Status(val title: String, val argb: Long) {
        @SerialName("worsening") WORSENING("verschärft sich", 0xFFED4D42),
        @SerialName("developing") DEVELOPING("in Entwicklung", 0xFFF29433),
        @SerialName("unchanging") UNCHANGING("unverändert", 0xFFE0C74D),
        @SerialName("improving") IMPROVING("entspannt sich", 0xFF4DBF73),
    }

    @Serializable
    enum class Impact(val title: String) {
        @SerialName("high") HIGH("hoch"), @SerialName("medium") MEDIUM("mittel"), @SerialName("low") LOW("gering")
    }
}

@Serializable
data class ConflictFile(val source: String = "", val sourceURL: String = "", val methodURL: String = "", val asOf: String = "", val conflicts: List<Conflict> = emptyList()) {
    fun touching(country: String) = conflicts.filter { country in it.countries }

    companion object {
        fun load(json: String): ConflictFile = DataJson.decodeFromString(serializer(), json)
    }
}

/** Börsen-Kacheln: Kurs, Veränderung zum Vortag und Mini-Verlauf (5 Tage). Yahoo Finance (verzögert), keine Einschätzungen. */
data class MarketQuote(val id: String, val name: String, val price: Double, val previousClose: Double, val closes: List<Double>, val currency: String?) {
    val change: Double get() = if (previousClose == 0.0) 0.0 else (price - previousClose) / previousClose * 100
}

object Markets {
    @Serializable data class Item(val symbol: String, val name: String, val kind: String)
    @Serializable data class Config(val source: String = "Yahoo Finance", val sourceURL: String = "https://finance.yahoo.com/markets/", val items: List<Item> = emptyList())

    fun load(json: String): Config = DataJson.decodeFromString(Config.serializer(), json)

    private fun enc(s: String) = URLEncoder.encode(s, "UTF-8")
    fun chartUrl(symbol: String) = "https://query1.finance.yahoo.com/v8/finance/chart/${enc(symbol)}?range=5d&interval=1h"
    fun pageUrl(symbol: String) = "https://finance.yahoo.com/quote/${enc(symbol)}"

    /** Liest die Antwort der Yahoo-Chart-Schnittstelle */
    fun parse(json: String, item: Item): MarketQuote? = runCatching {
        val r = DataJson.parseToJsonElement(json).jsonObject["chart"]!!.jsonObject["result"]!!.jsonArray.first().jsonObject
        val meta = r["meta"]!!.jsonObject
        val times = (r["timestamp"] as? JsonArray)?.mapNotNull { it.jsonPrimitive.doubleOrNull }.orEmpty()
        val raw = ((r["indicators"] as? JsonObject)?.get("quote") as? JsonArray)?.firstOrNull()?.jsonObject?.get("close")?.jsonArray
            ?.map { if (it is JsonNull) null else it.jsonPrimitive.doubleOrNull }.orEmpty()
        // Paare aus Zeit und Kurs, Lücken (null) fallen weg
        val points = times.zip(raw).mapNotNull { (t, c) -> c?.let { t to it } }
        val closes = if (points.isEmpty()) raw.filterNotNull() else points.map { it.second }
        val price = meta["regularMarketPrice"]?.jsonPrimitive?.doubleOrNull ?: closes.lastOrNull() ?: return@runCatching null
        // Vortag: letzter Kurs vor dem Handelstag des jüngsten Kurses (Börsenzeit)
        val offset = meta["gmtoffset"]?.jsonPrimitive?.intOrNull ?: 0
        fun day(t: Double) = Math.floor((t + offset) / 86400).toLong()
        var prev = meta["chartPreviousClose"]?.jsonPrimitive?.doubleOrNull ?: closes.firstOrNull() ?: price
        val last = points.lastOrNull()
        if (last != null) points.lastOrNull { day(it.first) < day(last.first) }?.let { prev = it.second }
        MarketQuote(item.symbol, item.name, price, prev, closes, meta["currency"]?.jsonPrimitive?.contentOrNull)
    }.getOrNull()

    /** „18.234,56“ (große Werte ohne, kleine mit Nachkommastellen) */
    fun format(v: Double): String {
        val f = java.text.NumberFormat.getNumberInstance(java.util.Locale.GERMAN)
        f.maximumFractionDigits = if (v >= 1000) 0 else if (v >= 10) 2 else 4
        f.minimumFractionDigits = if (v >= 1000) 0 else 2
        return f.format(v)
    }
}
