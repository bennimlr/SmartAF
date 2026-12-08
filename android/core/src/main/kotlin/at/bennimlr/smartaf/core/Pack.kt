package at.bennimlr.smartaf.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json

/**
 * Ein Lernpaket zum Einfügen: ein eigenes Thema mit Lernpfad, Quellen und passenden News-Feeds.
 * Format siehe docs/lernpaket.md. Inhalte sind nur Links zu seriösen Quellen, keine geschriebenen Texte. Wie `Pack.swift`.
 */
@Serializable
data class Pack(
    val format: String,
    val version: Int = 1,
    val id: String,
    val title: String,
    val symbol: String? = null,
    val color: String? = null,
    val steps: List<Step>,
    val more: List<PackResource>? = null,
    val feeds: List<PackFeed>? = null,
) {
    @Serializable data class Step(val title: String, val resources: List<PackResource>)

    @Serializable
    data class PackResource(
        val title: String,
        val source: String,
        val kind: ResourceKind,
        val url: String,
        val lang: String? = null,
        val feed: String? = null,
    )

    @Serializable data class PackFeed(val name: String, val url: String, val language: String? = null)

    val allResources: List<PackResource> get() = steps.flatMap { it.resources } + more.orEmpty()

    fun resource(r: PackResource, index: Int) =
        Resource("$id-$index", r.title, r.source, r.kind, r.url, r.lang ?: "de", emptyList(), r.feed, true)

    /** Als Feeds für die News (bekanntes Medium anhand der Domain, sonst „pack“) */
    val newsFeeds: List<Feed>
        get() = feeds.orEmpty().mapIndexed { i, f ->
            Feed("pack-$id-$i", f.name, outletId(f.url), f.url, Topic.WIRTSCHAFT, f.language ?: "de")
        }

    /** Hinweise, die das Einfügen nicht verhindern */
    fun warnings(categoryIds: Set<String>): List<String> {
        val w = ArrayList<String>()
        val wiki = allResources.count { ReaderKind.host(it.url).contains("wikipedia") }
        if (wiki > 0) w.add("$wiki Quelle(n) von Wikipedia. Besser Britannica, bpb oder Unis.")
        if (id in categoryIds) w.add("Die ID „$id“ ist schon eine feste Kategorie.")
        return w
    }

    class ParseError(message: String) : Exception(message)

    companion object {
        private val json = Json { ignoreUnknownKeys = true; explicitNulls = false }
        val pretty = Json { prettyPrint = true; explicitNulls = false }

        private val known = listOf(
            "tagesschau" to "tagesschau", "ft.com" to "ft", "theguardian" to "guardian", "cnbc" to "cnbc",
            "handelsblatt" to "handelsblatt", "derstandard" to "derstandard", "diepresse" to "diepresse",
            "nytimes" to "nyt", "economist" to "economist", "bbc" to "bbc", "orf.at" to "orf", "spiegel" to "spiegel",
            "zeit.de" to "zeit", "faz.net" to "faz", "welt.de" to "welt", "ecb.europa" to "ezb", "dowjones" to "wsj", "npr" to "npr",
        )

        fun outletId(url: String): String {
            val host = ReaderKind.host(url)
            return known.firstOrNull { host.contains(it.first) }?.second ?: "pack"
        }

        /** Liest eingefügten Text. Erlaubt Code-Blöcke (```json … ```) und Text drumherum. */
        fun parse(text: String): Pack {
            var t = text.trim()
            val start = t.indexOf('{'); val end = t.lastIndexOf('}')
            if (start < 0 || end <= start) throw ParseError("Das ist kein gültiges Paket (Text ist kein JSON).")
            t = t.substring(start, end + 1)
            val pack = try {
                json.decodeFromString(serializer(), t)
            } catch (e: SerializationException) {
                throw ParseError("Das ist kein gültiges Paket (JSON-Fehler: ${describe(e)}).")
            } catch (e: IllegalArgumentException) {
                throw ParseError("Das ist kein gültiges Paket (JSON-Fehler: ${describe(e)}).")
            }
            if (pack.format != "smartaf-paket") throw ParseError("Das ist kein SmartAF-Lernpaket (\"format\": \"smartaf-paket\" fehlt).")
            if (pack.allResources.isEmpty()) throw ParseError("Das Paket enthält keine Quellen.")
            val urls = pack.allResources.flatMap { listOfNotNull(it.url, it.feed) } + pack.feeds.orEmpty().map { it.url }
            urls.firstOrNull { !it.startsWith("https://") }?.let { throw ParseError("Unsichere Adresse (nur https erlaubt): $it") }
            return pack
        }

        private fun describe(e: Exception): String {
            val m = e.message.orEmpty()
            Regex("Field '([^']+)' is required").find(m)?.let { return "Feld „${it.groupValues[1]}“ fehlt" }
            Regex("Fields? \\[([^\\]]+)\\]").find(m)?.let { return "Feld „${it.groupValues[1]}“ fehlt" }
            Regex("at path:? \\$\\.?([\\w.\\[\\]]+)").find(m)?.let { return "ungültig bei „${it.groupValues[1]}“" }
            return m.lineSequence().firstOrNull()?.take(120) ?: "unbekannt"
        }

        /** Sicherer Dateiname aus der ID */
        fun fileName(id: String): String = id.lowercase().filter { it.isLetterOrDigit() || it == '-' || it == '_' }.ifEmpty { "paket" } + ".json"
    }
}

/** Prompt, mit dem Claude ein Lernpaket schreibt (data/paket-prompt.txt). Die App erzeugt selbst keinen Inhalt. */
object PackPrompt {
    fun text(topic: String, template: String) = template.replace("<THEMA>", topic.trim())
}

/** Erledigte Quellen eines Pakets */
object PackProgress {
    fun key(pack: Pack, r: Pack.PackResource) = pack.id + "|" + r.url
    fun progress(pack: Pack, done: Set<String>): Pair<Int, Int> {
        val all = pack.steps.flatMap { it.resources }
        return all.count { key(pack, it) in done } to all.size
    }
}
