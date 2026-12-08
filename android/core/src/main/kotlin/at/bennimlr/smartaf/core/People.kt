package at.bennimlr.smartaf.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.time.LocalDate

/** Datum aus Wikidata, auch vor Christus (dann ist [year] das Jahr v. Chr.) */
data class WDate(val year: Int, val month: Int, val day: Int, val bc: Boolean = false) : Comparable<WDate> {
    private val signed: Int get() = if (bc) -year else year
    override fun compareTo(other: WDate) = compareValuesBy(this, other, { it.signed }, { it.month }, { it.day })
    val yearText: String get() = if (bc) "$year v. Chr." else "$year"
}

/**
 * Eine Persönlichkeit: aktuelle Staats- und Regierungschefs und bedeutende historische Personen.
 * Alle Fakten kommen von Wikidata (CC0); zum Weiterlesen Britannica, bpb und Wikidata. Keine KI-Texte. Wie `People.swift`.
 */
data class Person(
    /** Wikidata-ID, z. B. Q937 */
    val id: String,
    val name: String,
    val nameEn: String,
    val description: String? = null,
    val birth: WDate? = null,
    val death: WDate? = null,
    val image: String? = null,
    /** Britannica-Pfad (Wikidata P1417), z. B. „biography/Albert-Einstein“ */
    val britannica: String? = null,
    val sitelinks: Int = 0,
    val country: String? = null,
    val office: Office? = null,
    val since: WDate? = null,
) {
    enum class Office { STAAT, REGIERUNG, BEIDES }

    val wikidataUrl: String get() = "https://www.wikidata.org/wiki/$id"
    val britannicaUrl: String? get() = britannica?.let { "https://www.britannica.com/$it" }

    /** Kleines Bild über Wikimedia Commons */
    val thumbnail: String? get() = image?.replace("http://", "https://")?.substringBefore('?')?.let { "$it?width=240" }

    val lifeText: String?
        get() = when {
            birth != null && death != null -> "${birth.yearText} – ${death.yearText}"
            birth != null -> "geb. ${birth.yearText}"
            death != null -> "gest. ${death.yearText}"
            else -> null
        }

    val officeText: String?
        get() {
            val title = when (office ?: return null) {
                Office.STAAT -> "Staatsoberhaupt"
                Office.REGIERUNG -> "Regierungschef/in"
                Office.BEIDES -> "Staats- und Regierungschef/in"
            }
            return since?.let { "$title seit ${it.yearText}" } ?: title
        }

    /** Namen und Nachnamen (mind. 4 Buchstaben) für die Suche in Schlagzeilen */
    val searchKeys: Set<String>
        get() {
            val keys = mutableSetOf(name.lowercase(), nameEn.lowercase())
            for (n in listOf(name, nameEn)) n.split(" ").lastOrNull()?.takeIf { it.length >= 4 }?.let { keys.add(it.lowercase()) }
            return keys
        }
}

object People {
    @Serializable data class Group(val id: String, val title: String, val symbol: String, val names: List<String>)
    @Serializable data class File(val note: String = "", val groups: List<Group> = emptyList())

    const val ENDPOINT = "https://query.wikidata.org/sparql"
    const val USER_AGENT = "SmartAF/1.0 (private Lern-App fuer Android)"

    fun loadFile(json: String): File = DataJson.decodeFromString(File.serializer(), json)

    fun sparqlString(s: String) = "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"") + "\"@en"

    /** Listeneintrag: „Name“ oder „Name|Q-Nummer“, wenn der englische Name auf Wikidata anders lautet */
    fun entry(s: String): Pair<String, String?> {
        val parts = s.split("|", limit = 2).map { it.trim() }
        return parts[0] to parts.getOrNull(1)
    }

    fun historyQuery(names: List<String>): String {
        val all = names.map(::entry)
        val byLabel = all.filter { it.second == null }.joinToString(" ") { sparqlString(it.first) }
        val byId = all.filter { it.second != null }.joinToString(" ") { "(${sparqlString(it.first)} wd:${it.second})" }
        return """
        SELECT ?name ?p ?label ?desc ?birth ?death ?image ?brit ?sl WHERE {
          { VALUES ?name { $byLabel }
            { ?p rdfs:label ?name } UNION { ?p skos:altLabel ?name } }
          UNION
          { VALUES (?name ?p) { $byId } }
          ?p wdt:P31 wd:Q5; wikibase:sitelinks ?sl.
          OPTIONAL { ?p rdfs:label ?label FILTER(lang(?label) = "de") }
          OPTIONAL { ?p schema:description ?desc FILTER(lang(?desc) = "de") }
          OPTIONAL { ?p wdt:P569 ?birth }
          OPTIONAL { ?p wdt:P570 ?death }
          OPTIONAL { ?p wdt:P18 ?image }
          OPTIONAL { ?p wdt:P1417 ?brit }
        }
        """.trimIndent()
    }

    /** Gleichbleibende Prüfsumme (wie am Mac), damit eine geänderte Liste neu geladen wird */
    fun stableHash(s: String): String {
        var h = 5381UL
        for (b in s.toByteArray()) h = (h * 33UL) xor b.toUByte().toULong()
        return h.toString(36)
    }

    val leadersQuery = """
        SELECT ?iso ?office ?rank ?p ?label ?labelEn ?desc ?start ?image ?brit ?sl WHERE {
          hint:Query hint:optimizer "None".
          ?c wdt:P31 wd:Q6256; wdt:P297 ?iso.
          { ?c p:P35 ?st. ?st ps:P35 ?p. BIND("staat" AS ?office) }
          UNION
          { ?c p:P6 ?st. ?st ps:P6 ?p. BIND("regierung" AS ?office) }
          FILTER NOT EXISTS { ?st pq:P582 ?end }
          ?st wikibase:rank ?rank. FILTER(?rank != wikibase:DeprecatedRank)
          ?p wdt:P31 wd:Q5; wikibase:sitelinks ?sl.
          OPTIONAL { ?st pq:P580 ?start }
          OPTIONAL { ?p rdfs:label ?label FILTER(lang(?label) = "de") }
          OPTIONAL { ?p rdfs:label ?labelEn FILTER(lang(?labelEn) = "en") }
          OPTIONAL { ?p schema:description ?desc FILTER(lang(?desc) = "de") }
          OPTIONAL { ?p wdt:P18 ?image }
          OPTIONAL { ?p wdt:P1417 ?brit }
        }
        """.trimIndent()

    /** Wikidata: „1879-03-14T00:00:00Z“; vor Christus astronomisch („-0099“ = 100 v. Chr.) */
    fun date(raw: String?): WDate? {
        var s = raw ?: return null
        var bc = false
        if (s.startsWith("-")) { bc = true; s = s.drop(1) }
        val parts = s.take(10).split("-").mapNotNull { it.toIntOrNull() }
        if (parts.size != 3) return null
        val y = if (bc) parts[0] + 1 else maxOf(parts[0], 1)
        return WDate(y, maxOf(parts[1], 1), maxOf(parts[2], 1), bc)
    }

    fun qid(uri: String) = uri.substringAfterLast('/')

    private fun bindings(json: String): List<Map<String, String>> = runCatching {
        DataJson.parseToJsonElement(json).jsonObject["results"]!!.jsonObject["bindings"]!!.jsonArray.map { b ->
            (b as JsonObject).mapValues { (_, v) -> v.jsonObject["value"]?.jsonPrimitive?.contentOrNull ?: "" }
        }
    }.getOrDefault(emptyList())

    /** Historische Personen: pro gesuchtem Namen der Eintrag mit den meisten Sprachversionen (mind. 40) */
    fun parseHistory(json: String): Map<String, Person> {
        val best = HashMap<String, Person>()
        for (b in bindings(json)) {
            val name = b["name"] ?: continue
            val p = b["p"] ?: continue
            val sl = b["sl"]?.toIntOrNull() ?: 0
            if (sl < 40) continue
            val id = qid(p)
            val cur = best[name]
            if (cur != null && cur.id != id && cur.sitelinks >= sl) continue
            if (cur != null && cur.id == id) {
                best[name] = cur.copy(image = cur.image ?: b["image"], britannica = cur.britannica ?: b["brit"])
                continue
            }
            best[name] = Person(
                id = id, name = b["label"] ?: name, nameEn = name, description = b["desc"],
                birth = date(b["birth"]), death = date(b["death"]), image = b["image"], britannica = b["brit"], sitelinks = sl,
            )
        }
        return best
    }

    /** Aktuelle Amtsträger je Land und Amt; „bevorzugte“ Angaben haben Vorrang; wer beide Ämter hat, erscheint einmal */
    fun parseLeaders(json: String): List<Person> {
        data class Row(val person: Person, val preferred: Boolean)
        val rows = LinkedHashMap<String, MutableList<Row>>()
        for (b in bindings(json)) {
            val iso = b["iso"] ?: continue
            val off = when (b["office"]) { "staat" -> Person.Office.STAAT; "regierung" -> Person.Office.REGIERUNG; else -> continue }
            val p = b["p"] ?: continue
            val id = qid(p)
            val key = "$iso|$off"
            val list = rows.getOrPut(key) { mutableListOf() }
            if (list.any { it.person.id == id }) continue
            val en = b["labelEn"] ?: id
            list.add(Row(
                Person(
                    id = id, name = b["label"] ?: en, nameEn = en, description = b["desc"], image = b["image"], britannica = b["brit"],
                    sitelinks = b["sl"]?.toIntOrNull() ?: 0, country = iso, office = off, since = date(b["start"]),
                ),
                b["rank"]?.endsWith("PreferredRank") == true,
            ))
        }
        val all = rows.values.flatMap { list ->
            val keep = list.filter { it.preferred }.ifEmpty { list }
            keep.map { it.person }.sortedWith(compareByDescending<Person, WDate?>(nullsFirst()) { it.since }).take(2)
        }
        val merged = LinkedHashMap<String, Person>()
        for (p in all) {
            val key = "${p.country}|${p.id}"
            val first = merged[key]
            merged[key] = if (first == null) p else first.copy(office = Person.Office.BEIDES, since = listOfNotNull(first.since, p.since).minOrNull())
        }
        return merged.values.sortedWith(compareBy({ it.country ?: "" }, { it.office?.name ?: "" }))
    }

    /** Wer an diesem Tag geboren oder gestorben ist (true = Geburtstag) */
    fun onThisDay(people: List<Person>, date: LocalDate): List<Pair<Person, Boolean>> {
        fun same(d: WDate?) = d != null && d.month == date.monthValue && d.day == date.dayOfMonth
        val out = ArrayList<Pair<Person, Boolean>>()
        for (p in people) {
            if (same(p.birth)) out.add(p to true)
            if (same(p.death)) out.add(p to false)
        }
        return out
    }

    /** Personen, die in den Schlagzeilen einer Meldung vorkommen (ganze Wörter) */
    fun mentioned(titles: List<String>, people: List<Person>): List<Person> {
        val text = " " + titles.joinToString(" ").lowercase() + " "
        return people.filter { p ->
            p.searchKeys.any { key -> Regex("(?<![\\p{L}])" + Regex.escape(key) + "(?![\\p{L}])").containsMatchIn(text) }
        }
    }
}
