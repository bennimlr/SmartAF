package at.bennimlr.smartaf.core

import org.xmlpull.v1.XmlPullParser
import java.io.Reader
import java.time.Instant
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeFormatterBuilder
import java.util.Locale

/** Liest RSS 2.0, RSS 1.0 (RDF) und Atom. Gibt rohe Einträge zurück (wie `FeedParser.swift`). */
object FeedParser {
    data class Entry(
        var title: String = "",
        var link: String = "",
        var summary: String = "",
        var date: Long? = null,
        var image: String? = null,
        /** Breite des gewählten Bildes laut Feed (0 = unbekannt) */
        var imageWidth: Int = 0,
        /** Podcast: Audiodatei und mitgeliefertes Transkript */
        var audio: String? = null,
        var transcript: String? = null,
        var duration: String? = null,
    )

    /** `newParser` liefert einen XmlPullParser (auf Android `Xml.newPullParser()`, in Tests kxml2). */
    fun parse(reader: Reader, newParser: () -> XmlPullParser): List<Entry> {
        val p = newParser()
        runCatching { p.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false) }
        // Viele Feeds nutzen HTML-Entities ohne DTD; der Parser soll daran nicht scheitern
        runCatching { p.setFeature("http://xmlpull.org/v1/doc/features.html#relaxed", true) }
        p.setInput(reader)
        val entries = ArrayList<Entry>()
        var current: Entry? = null
        val text = StringBuilder()
        try {
            var ev = p.eventType
            while (ev != XmlPullParser.END_DOCUMENT) {
                when (ev) {
                    XmlPullParser.START_TAG -> {
                        text.setLength(0)
                        val name = p.name
                        fun attr(n: String): String? = p.getAttributeValue(null, n)
                        when (name) {
                            "item", "entry" -> current = Entry()
                            "link" -> current?.let { c ->
                                val href = attr("href")
                                if (href != null && (attr("rel") ?: "alternate") == "alternate" && c.link.isEmpty()) c.link = href
                            }
                            "media:content", "media:thumbnail" -> current?.let { c ->
                                val u = attr("url") ?: return@let
                                val isImage = (attr("medium") ?: "image") == "image" || (attr("type") ?: "").startsWith("image") || name == "media:thumbnail"
                                if (isImage) {
                                    // Das größte Bild nehmen; ohne Breitenangabe zählt media:content vor dem Vorschaubild
                                    val w = attr("width")?.toIntOrNull() ?: 0
                                    val better = c.image == null || w > c.imageWidth || (w == 0 && c.imageWidth == 0 && name == "media:content")
                                    if (better) { c.image = u; c.imageWidth = w }
                                }
                            }
                            "enclosure" -> current?.let { c ->
                                val u = attr("url") ?: return@let
                                val type = attr("type") ?: ""
                                if (type.startsWith("image") && c.image == null) c.image = u
                                val lu = u.lowercase()
                                if (type.startsWith("audio") || ".mp3" in lu || ".m4a" in lu) c.audio = u
                            }
                            "podcast:transcript" -> current?.let { c ->
                                val u = attr("url") ?: return@let
                                val type = (attr("type") ?: "").lowercase()
                                val timed = "vtt" in type || "srt" in type || "json" in type
                                if (c.transcript == null || timed) c.transcript = u
                            }
                            "itunes:image" -> current?.let { c -> val u = attr("href"); if (u != null && c.image == null) c.image = u }
                        }
                    }
                    XmlPullParser.TEXT, XmlPullParser.CDSECT, XmlPullParser.ENTITY_REF -> p.text?.let { text.append(it) }
                    XmlPullParser.END_TAG -> {
                        val c = current
                        if (c != null) {
                            val value = text.toString().trim()
                            when (val name = p.name) {
                                "title" -> if (c.title.isEmpty()) c.title = value
                                "link" -> if (c.link.isEmpty() && value.isNotEmpty()) c.link = value
                                "guid", "id" -> if (c.link.isEmpty() && value.startsWith("http")) c.link = value
                                "description", "summary", "content", "content:encoded" -> {
                                    if (c.image == null) c.image = firstImage(value)
                                    if (c.summary.isEmpty() || (name == "description" && value.isNotEmpty())) c.summary = value
                                }
                                "pubDate", "dc:date", "published", "updated" ->
                                    if (c.date == null || name == "published") c.date = date(value) ?: c.date
                                "itunes:duration" -> c.duration = value
                                "item", "entry" -> { entries.add(c); current = null }
                            }
                        }
                        text.setLength(0)
                    }
                }
                ev = p.nextToken()
            }
        } catch (e: Exception) {
            // Kaputtes Ende eines Feeds: was bis dahin gelesen wurde, behalten
        }
        return entries
    }

    private val imgTag = Regex("""<img[^>]+src=["']([^"']+)["']""")
    fun firstImage(html: String): String? = imgTag.find(html)?.groupValues?.get(1)

    private val weekday = Regex("^[A-Za-z]{2,4},\\s*")
    private val rfc822: List<DateTimeFormatter> = listOf(
        "d MMM yyyy HH:mm:ss Z", "d MMM yyyy HH:mm:ss z", "d MMM yyyy HH:mm Z", "d MMM yyyy HH:mm z",
        "d MMM yyyy HH:mm:ss", "d MMM yyyy HH:mm",
    ).map { DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern(it).toFormatter(Locale.ENGLISH) }

    /** RFC 822 (RSS) und ISO 8601 (Atom); Wochentag wird ignoriert, weil Feeds ihn oft falsch setzen. */
    fun date(raw: String): Long? {
        val s = raw.trim()
        if (s.isEmpty()) return null
        runCatching { return OffsetDateTime.parse(s).toInstant().toEpochMilli() }
        runCatching { return Instant.parse(s).toEpochMilli() }
        runCatching { return LocalDate.parse(s.take(10)).atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli() }
        val t = weekday.replace(s, "").replace(" UT", " UTC").replace(" Z", " +0000")
        for (f in rfc822) {
            runCatching { return ZonedDateTime.parse(t, f).toInstant().toEpochMilli() }
            runCatching { return java.time.LocalDateTime.parse(t, f).toInstant(ZoneOffset.UTC).toEpochMilli() }
        }
        return null
    }

    /** Meldungen aus den Einträgen eines Feeds machen (wie `FeedLoader.articles` am Mac). */
    fun articles(entries: List<Entry>, feed: Feed, now: Long, maxAgeMs: Long = 3L * 24 * 3600 * 1000): List<Article> {
        val googleNews = feed.url.contains("://news.google.com")
        return entries.mapNotNull { e ->
            var title = Plain.plain(e.title, limit = 300)
            // Google-News-Feeds (für Agenturen ohne eigenen Feed) hängen „ - Reuters“ an den Titel
            if (googleNews) title.lastIndexOf(" - ").takeIf { it > 0 }?.let { title = title.substring(0, it) }
            val summary = if (googleNews) "" else Plain.plain(e.summary)
            val link = e.link.trim()
            if (title.isEmpty() || !link.startsWith("http")) return@mapNotNull null
            // Ohne Datum: einen halben Tag alt, damit solche Einträge nicht ganz oben landen
            val date = minOf(e.date ?: (now - 12 * 3600 * 1000), now)
            if (now - date > maxAgeMs) return@mapNotNull null
            var image = e.image?.replace("&amp;", "&")
            if (image != null && image.startsWith("http://")) image = "https://" + image.removePrefix("http://")
            image = image?.let(ImageSize::larger)
            Article(
                id = Plain.canonical(link), title = title, summary = summary, link = link, published = date,
                imageUrl = image, feedId = feed.id, outletId = feed.outlet, topic = feed.topic,
                language = feed.language, scope = feed.scope,
            )
        }
    }
}
