package at.bennimlr.smartaf.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.jsonObject
import java.net.URLEncoder

/** Nachschlagewerk (Britannica, bpb) mit Such-Adresse aus learning.json, z. B. „…/search?query={q}“. */
@Serializable
data class LookupSite(val name: String, val url: String) {
    fun url(term: String): String = url.replace("{q}", URLEncoder.encode(term, "UTF-8"))
}

object Lookup {
    fun load(learningJson: String): List<LookupSite> {
        val root = DataJson.parseToJsonElement(learningJson).jsonObject
        val list = root["lookup"] ?: return emptyList()
        return DataJson.decodeFromJsonElement(kotlinx.serialization.builtins.ListSerializer(LookupSite.serializer()), list)
    }

    /** Suchbegriff wie am Mac: erstes erkanntes Land, sonst das längste Wort des Titels (ohne Füllwörter). */
    fun term(title: String, countries: List<String>): String {
        countries.firstNotNullOfOrNull { Geo.byId[it] }?.let { return it.name }
        val words = title.split(Regex("[^\\p{L}]+")).filter { it.length > 3 && it.lowercase() !in Themen.stopwords }
        return words.maxByOrNull { it.length } ?: title
    }
}
