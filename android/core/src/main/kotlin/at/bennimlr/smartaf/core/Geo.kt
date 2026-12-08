package at.bennimlr.smartaf.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** Weltgegend eines Landes (für Filter und Monitor). */
@Serializable
enum class Region(val title: String) {
    @SerialName("europa") EUROPA("Europa"),
    @SerialName("nahost") NAHOST("Nahost"),
    @SerialName("asien") ASIEN("Asien"),
    @SerialName("amerika") AMERIKA("Amerika"),
    @SerialName("afrika") AFRIKA("Afrika"),
    @SerialName("ozeanien") OZEANIEN("Ozeanien"),
}

/** Ein Land mit Suchwörtern (kleingeschriebene Wortanfänge, de + en). Aus `data/geo.json`. */
@Serializable
data class Country(val id: String, val name: String, val region: Region, val keys: List<String>)

/**
 * Erkennt anhand fester Namenslisten, welches Land eine Meldung betrifft (keine KI).
 * Gleiche Regeln wie `Geo.swift`; geprüft mit `data/testfaelle.json`.
 */
object Geo {
    @Serializable private class GeoFile(val countries: List<Country>)

    var countries: List<Country> = emptyList()
        private set
    var byId: Map<String, Country> = emptyMap()
        private set

    private class Key(val text: String, val exact: Boolean, val country: String, val words: Int)
    private var index: Map<String, List<Key>> = emptyMap()

    /** Einmal beim Start mit dem Inhalt von `data/geo.json` aufrufen. */
    fun load(json: String) {
        countries = DataJson.decodeFromString<GeoFile>(json).countries
        byId = countries.associateBy { it.id }
        val d = HashMap<String, MutableList<Key>>()
        for (c in countries) for (raw in c.keys) {
            val exact = raw.endsWith(" ")
            val k = raw.trim().trimEnd('.')
            if (k.length < 2) continue
            d.getOrPut(k.take(2)) { mutableListOf() }.add(Key(k, exact, c.id, k.split(" ").size))
        }
        index = d
    }

    /** Wörter eines Textes: Buchstaben, Ziffern, Bindestrich und Punkt bleiben; außen keine Punkte/Bindestriche. */
    fun tokens(text: String): List<String> {
        val out = ArrayList<String>()
        val sb = StringBuilder()
        fun flush() {
            if (sb.isNotEmpty()) {
                val t = sb.toString().trim('.', '-')
                if (t.isNotEmpty()) out.add(t)
                sb.setLength(0)
            }
        }
        for (ch in text.lowercase()) {
            if (ch.isLetterOrDigit() || ch == '-' || ch == '.') sb.append(ch) else flush()
        }
        flush()
        return out
    }

    /** Länder, die im Text vorkommen (Treffer am Wortanfang), häufigste zuerst. */
    fun countries(text: String): List<String> {
        val words = tokens(text)
        val count = HashMap<String, Int>()
        fun check(candidate: String, n: Int) {
            val keys = index[candidate.take(2)] ?: return
            for (k in keys) {
                if (k.words != n) continue
                val hit = if (k.exact) candidate == k.text || candidate.startsWith(k.text + "-") else candidate.startsWith(k.text)
                if (hit) count[k.country] = (count[k.country] ?: 0) + 1
            }
        }
        for ((i, w) in words.withIndex()) {
            check(w, 1)
            // Teile von Bindestrich-Wörtern („US-Präsident“, „EU-Gipfel“)
            if ('-' in w) for (part in w.split('-')) if (part.length >= 2) check(part, 1)
            if (i + 1 < words.size) check(w + " " + words[i + 1], 2)
        }
        return count.entries.sortedWith(compareBy({ -it.value }, { it.key })).map { it.key }
    }
}
