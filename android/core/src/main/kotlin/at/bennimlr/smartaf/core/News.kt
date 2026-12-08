package at.bennimlr.smartaf.core

import kotlinx.serialization.Serializable

/** Eine einzelne Meldung aus einem Feed. `id` ist der Link ohne Tracking-Parameter. */
@Serializable
data class Article(
    val id: String,
    val title: String,
    val summary: String,
    val link: String,
    /** Zeitpunkt in Millisekunden seit 1970 */
    val published: Long,
    val imageUrl: String? = null,
    val feedId: String,
    val outletId: String,
    val topic: Topic = Topic.ALLGEMEIN,
    val language: String = "de",
    val scope: Scope? = null,
) {
    /** Eilmeldung laut Feed-Titel („+++“, „Breaking“, „Eilmeldung“, „Live“) */
    val isBreaking: Boolean
        get() {
            val t = title.lowercase()
            return t.startsWith("+++") || t.startsWith("eil") || "breaking" in t || t.startsWith("live:") ||
                "liveblog" in t || t.startsWith("live ")
        }
}

/** Mehrere Berichte verschiedener Medien über dasselbe Ereignis. */
data class Story(val id: String, val articles: List<Article>) {
    /** Hauptbericht (vom vertrauenswürdigsten Medium) */
    val lead: Article get() = articles[0]
    val outletIds: List<String> get() = articles.map { it.outletId }.distinct()
    val latest: Long get() = articles.maxOf { it.published }
    val first: Long get() = articles.minOf { it.published }
    val topic: Topic
        get() = articles.map { it.topic }.filter { it != Topic.ALLGEMEIN }
            .groupingBy { it }.eachCount().maxByOrNull { it.value }?.key ?: Topic.ALLGEMEIN
}

/** HTML in Text verwandeln und Links vereinheitlichen. */
object Plain {
    private val entities = mapOf(
        "&amp;" to "&", "&lt;" to "<", "&gt;" to ">", "&quot;" to "\"", "&#39;" to "'", "&apos;" to "'", "&nbsp;" to " ",
        "&#8217;" to "’", "&#8216;" to "‘", "&#8220;" to "“", "&#8221;" to "”", "&#8211;" to "–", "&#8212;" to "—",
        "&hellip;" to "…", "&ndash;" to "–", "&mdash;" to "—", "&rsquo;" to "’", "&lsquo;" to "‘", "&ldquo;" to "“",
        "&rdquo;" to "”", "&auml;" to "ä", "&ouml;" to "ö", "&uuml;" to "ü", "&Auml;" to "Ä", "&Ouml;" to "Ö",
        "&Uuml;" to "Ü", "&szlig;" to "ß",
    )
    private val tag = Regex("<[^>]+>")
    private val space = Regex("\\s+")
    private val numeric = Regex("&#(x?)([0-9a-fA-F]+);")

    /** HTML-Tags und Entities entfernen, Leerraum zusammenfassen, auf `limit` Zeichen kürzen. */
    fun plain(html: String, limit: Int = 320): String {
        var s = tag.replace(html, " ")
        for ((k, v) in entities) s = s.replace(k, v)
        s = numeric.replace(s) { m ->
            val code = m.groupValues[2].toIntOrNull(if (m.groupValues[1].isEmpty()) 10 else 16)
            code?.let { String(Character.toChars(it)) } ?: m.value
        }
        s = space.replace(s, " ").trim()
        if (s.length > limit) {
            val cut = s.take(limit)
            val i = cut.lastIndexOf(' ')
            s = (if (i > 0) cut.substring(0, i) else cut) + " …"
        }
        return s
    }

    private val tracking = setOf("at_medium", "at_campaign", "ref", "smid", "partner", "emc", "xtor", "wt_mc")

    /** Link ohne Tracking-Parameter und Anker, immer https, als stabile ID. */
    fun canonical(link: String): String {
        val noFragment = link.substringBefore('#')
        val q = noFragment.indexOf('?')
        val base = if (q >= 0) noFragment.substring(0, q) else noFragment
        val params = if (q >= 0) noFragment.substring(q + 1).split('&').filter { p ->
            val name = p.substringBefore('=')
            p.isNotEmpty() && !name.startsWith("utm_") && name !in tracking
        } else emptyList()
        val https = if (base.startsWith("http://")) "https://" + base.removePrefix("http://") else base
        return if (params.isEmpty()) https else https + "?" + params.joinToString("&")
    }
}

/** Viele Feeds liefern nur kleine Vorschaubilder. Wo das ohne Raten geht, werden sie gegen größere getauscht. */
object ImageSize {
    private val bbc = Regex("/(standard|news|ws)/\\d{2,3}/")

    fun larger(url: String): String {
        val host = url.substringAfter("://").substringBefore('/')
        if (host.endsWith("bbci.co.uk")) {
            val m = bbc.find(url) ?: return url
            return url.replaceRange(m.range, "/${m.groupValues[1]}/976/")
        }
        return url
    }

    private val ogPatterns = listOf(
        Regex("""<meta[^>]+(?:property|name)=["'](?:og:image(?::secure_url|:url)?|twitter:image(?::src)?)["'][^>]*content=["']([^"']+)["']""", RegexOption.IGNORE_CASE),
        Regex("""<meta[^>]+content=["']([^"']+)["'][^>]*(?:property|name)=["'](?:og:image(?::secure_url|:url)?|twitter:image(?::src)?)["']""", RegexOption.IGNORE_CASE),
    )

    /** Hauptbild einer Artikelseite (og:image bzw. twitter:image), wie es auch beim Teilen gezeigt wird. */
    fun pageImage(html: String, base: String): String? {
        for (p in ogPatterns) {
            val raw = p.find(html)?.groupValues?.get(1)?.replace("&amp;", "&")?.trim() ?: continue
            val abs = runCatching { java.net.URI(base).resolve(raw).toString() }.getOrNull() ?: continue
            if (!abs.startsWith("http")) continue
            return if (abs.startsWith("http://")) "https://" + abs.removePrefix("http://") else abs
        }
        return null
    }
}
