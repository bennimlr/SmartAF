package de.bennimlr.smartaf

import android.util.Xml
import org.json.JSONArray
import org.json.JSONObject
import org.xmlpull.v1.XmlPullParser
import java.io.StringReader
import java.text.SimpleDateFormat
import java.util.Locale

data class Chapter(val seconds: Int, val title: String)

data class FeedItem(
    val title: String, val link: String, val summary: String, val published: Long?, val imageURL: String?,
    val sourceName: String, val isVideo: Boolean, val audioURL: String? = null, val duration: Int? = null,
    val paid: Boolean = false, val sourceID: String? = null, val words: Int? = null, val chapters: List<Chapter> = emptyList(),
    val language: String = "en",
) {
    val id get() = link
    val isPodcast get() = audioURL != null

    /** Real length for podcasts, reading time from the feed's full text, else a rough guess (null for videos without a length) */
    val minutes: Int? get() = when {
        duration != null -> maxOf(1, Math.round(duration / 60.0).toInt())
        isVideo -> null
        words != null -> maxOf(1, Math.round(words / 200.0).toInt())
        else -> if (LONG_FORM.any { sourceName.startsWith(it) }) 15 else 5
    }

    fun toJson(): JSONObject = JSONObject().apply {
        put("title", title); put("link", link); put("summary", summary); published?.let { put("published", it) }
        imageURL?.let { put("image", it) }; put("source", sourceName); put("video", isVideo); audioURL?.let { put("audio", it) }
        duration?.let { put("duration", it) }; if (paid) put("paid", true); sourceID?.let { put("sourceID", it) }
        words?.let { put("words", it) }; put("lang", language)
        if (chapters.isNotEmpty()) put("chapters", JSONArray(chapters.map { JSONObject().put("s", it.seconds).put("t", it.title) }))
    }

    companion object {
        val LONG_FORM = listOf("Aeon", "The Guardian – The Long Read", "Quanta", "The Economist – Briefing", "Smithsonian", "The Conversation")

        fun from(j: JSONObject): FeedItem {
            val ch = j.optJSONArray("chapters")
            return FeedItem(
                title = j.optString("title"), link = j.optString("link"), summary = j.optString("summary"),
                published = if (j.has("published")) j.optLong("published") else null, imageURL = j.optString("image").ifEmpty { null },
                sourceName = j.optString("source"), isVideo = j.optBoolean("video"), audioURL = j.optString("audio").ifEmpty { null },
                duration = if (j.has("duration")) j.optInt("duration") else null, paid = j.optBoolean("paid"),
                sourceID = j.optString("sourceID").ifEmpty { null }, words = if (j.has("words")) j.optInt("words") else null,
                chapters = if (ch == null) emptyList() else (0 until ch.length()).map { Chapter(ch.getJSONObject(it).optInt("s"), ch.getJSONObject(it).optString("t")) },
                language = j.optString("lang", "en"),
            )
        }
    }
}

data class Topic(val id: String, val emoji: String, val name: String, val blurb: String, val sources: List<ContentSource>)

/** Built-in topics and sources, exported from the Mac app's Topics.swift (scripts/android-topics.py) */
object Catalog {
    lateinit var topics: List<Topic>
    lateinit var channelIDs: Map<String, String>

    fun load(text: String) {
        val j = JSONObject(text)
        val ts = j.getJSONArray("topics")
        topics = (0 until ts.length()).map { i ->
            val t = ts.getJSONObject(i)
            val ss = t.getJSONArray("sources")
            Topic(t.getString("id"), t.getString("emoji"), t.getString("name"), t.getString("blurb"),
                (0 until ss.length()).map { ContentSource.from(ss.getJSONObject(it)) })
        }
        val ids = j.getJSONObject("channelIDs")
        channelIDs = ids.keys().asSequence().associateWith { ids.getString(it) }
    }

    fun topic(id: String?) = topics.firstOrNull { it.id == id }

    data class Entry(val source: ContentSource, val topicId: String, val defaultTopicId: String, val builtIn: Boolean, val enabled: Boolean)

    /** All sources: built-in ones of every topic plus your own, each with its effective topic */
    fun entries(p: Progress): List<Entry> {
        val out = mutableListOf<Entry>()
        val seen = mutableSetOf<String>()
        for (t in topics) for (s in t.sources) if (seen.add(s.id)) out += Entry(s, p.topicOverride(s.id) ?: t.id, t.id, true, p.isEnabled(s))
        for ((topic, s) in p.addedSources()) if (seen.add(s.id)) out += Entry(s, p.topicOverride(s.id) ?: topic, topic, false, p.isEnabled(s))
        return out
    }
}

/** Parses RSS 2.0 and Atom (YouTube channel feeds are Atom) */
object FeedParser {
    const val MAX_ITEMS = 60

    fun parse(xml: String, source: ContentSource): List<FeedItem> {
        val items = mutableListOf<FeedItem>()
        val isVideo = source.kind == "youtube"
        val p = Xml.newPullParser()
        p.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false)
        try { p.setFeature("http://xmlpull.org/v1/doc/features.html#relaxed", true) } catch (_: Exception) { }
        p.setInput(StringReader(xml.trimStart('﻿', ' ', '\n', '\r', '\t')))
        var cur: MutableMap<String, String>? = null
        val text = StringBuilder()
        try {
            var ev = p.eventType
            while (ev != XmlPullParser.END_DOCUMENT && items.size < MAX_ITEMS) {
                when (ev) {
                    XmlPullParser.START_TAG -> {
                        text.setLength(0)
                        val name = p.name
                        if (name == "item" || name == "entry") cur = mutableMapOf()
                        else cur?.let { c ->
                            fun a(n: String): String? = p.getAttributeValue(null, n)
                            if (name == "link" && a("href") != null && (a("rel") ?: "alternate") == "alternate") c["link"] = a("href")!!
                            if (name == "enclosure" && a("url") != null && isAudio(a("url")!!, a("type"))) c["audio"] = a("url")!!
                            if (name == "itunes:image" && a("href") != null && c["image"] == null) c["image"] = a("href")!!
                            if ((name == "media:thumbnail" || name == "media:content" || name == "enclosure") && a("url") != null &&
                                ((a("type") ?: "image").startsWith("image") || name == "media:thumbnail") && c["image"] == null) c["image"] = a("url")!!
                        }
                    }
                    XmlPullParser.TEXT, XmlPullParser.CDSECT -> text.append(p.text ?: "")
                    XmlPullParser.END_TAG -> cur?.let { c ->
                        val t = text.toString().trim()
                        when (p.name) {
                            "title" -> if (c["title"] == null) c["title"] = t
                            "link" -> if (c["link"] == null && t.isNotEmpty()) c["link"] = t
                            "description", "summary", "media:description", "content:encoded" -> {
                                if (c["summary"] == null || p.name == "media:description") c["summary"] = t
                                if (p.name == "content:encoded") c["words"] = words(plainText(t)).toString()
                            }
                            "content" -> c["words"] = words(plainText(t)).toString()
                            "pubDate", "published", "updated", "dc:date" -> if (c["date"] == null) c["date"] = t
                            "itunes:duration" -> c["duration"] = t
                            "item", "entry" -> {
                                val title = c["title"]
                                val link = c["link"] ?: c["audio"]
                                if (title != null && link != null) {
                                    val raw = c["summary"] ?: ""
                                    val media = isVideo || c["audio"] != null
                                    val cleaned = if (media) DescriptionCleaner.clean(raw) else null
                                    items += FeedItem(
                                        title = plainText(title), link = link,
                                        summary = cleaned?.first ?: plainText(raw).take(400),
                                        published = date(c["date"]), imageURL = c["image"] ?: firstImage(raw),
                                        sourceName = source.name, isVideo = isVideo, audioURL = c["audio"], duration = seconds(c["duration"]),
                                        paid = source.paid, sourceID = source.id,
                                        words = c["words"]?.toIntOrNull()?.takeIf { it >= 150 }, chapters = cleaned?.second ?: emptyList(),
                                        language = source.language,
                                    )
                                }
                                cur = null
                            }
                        }
                        text.setLength(0)
                    }
                }
                ev = p.next()
            }
        } catch (_: Exception) { }
        return items.filter { !it.link.contains("/shorts/") }
    }

    fun isAudio(url: String, type: String?): Boolean {
        if (type != null) return type.startsWith("audio")
        val path = url.substringBefore("?").lowercase()
        return listOf(".mp3", ".m4a", ".aac", ".ogg", ".opus").any { path.endsWith(it) }
    }

    /** itunes:duration is "3600", "59:30" or "1:02:03" */
    fun seconds(s: String?): Int? {
        val parts = s?.trim()?.takeIf { it.isNotEmpty() }?.split(":")?.map { it.toDoubleOrNull() } ?: return null
        if (parts.any { it == null }) return null
        val total = parts.fold(0.0) { acc, v -> acc * 60 + v!! }
        return if (total > 0) total.toInt() else null
    }

    fun words(text: String) = text.split(Regex("\\s+")).count { it.isNotEmpty() }

    private val entities = mapOf("&amp;" to "&", "&lt;" to "<", "&gt;" to ">", "&quot;" to "\"", "&#39;" to "'", "&#8217;" to "’",
        "&nbsp;" to " ", "&#8220;" to "“", "&#8221;" to "”", "&#8211;" to "–", "&apos;" to "'", "&#x27;" to "'")

    fun plainText(html: String): String {
        var s = html.replace(Regex("<[^>]+>"), " ")
        for ((k, v) in entities) s = s.replace(k, v)
        s = s.replace(Regex("&#(\\d+);")) { m -> m.groupValues[1].toIntOrNull()?.let { String(Character.toChars(it)) } ?: m.value }
        return s.replace(Regex("\\s+"), " ").trim()
    }

    private fun firstImage(html: String): String? = Regex("<img[^>]+src=\"([^\"]+)\"").find(html)?.groupValues?.get(1)

    private val formats = listOf("yyyy-MM-dd'T'HH:mm:ssXXX", "yyyy-MM-dd'T'HH:mm:ss.SSSXXX", "EEE, dd MMM yyyy HH:mm:ss Z",
        "EEE, dd MMM yyyy HH:mm:ss zzz", "dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm Z", "yyyy-MM-dd")

    fun date(s: String?): Long? {
        if (s == null) return null
        for (f in formats) try { return SimpleDateFormat(f, Locale.US).parse(s.trim())?.time } catch (_: Exception) { }
        return null
    }

    /** Channel title of a feed (for naming a new source) */
    fun feedTitle(xml: String): String? =
        Regex("<title[^>]*>(.*?)</title>", RegexOption.DOT_MATCHES_ALL).find(xml.take(20000))?.groupValues?.get(1)
            ?.replace(Regex("<!\\[CDATA\\[|]]>"), "")?.let { plainText(it) }?.ifEmpty { null }
}

/** YouTube / podcast descriptions: only the creator's own words (no sponsor reads, links, credits), plus chapter marks */
object DescriptionCleaner {
    private val creditHeaders = setOf("sources", "source", "quellen", "quelle", "music", "musik", "credits", "references", "literatur", "links",
        "weiterführende links", "further reading", "sources and further reading", "quellen und links", "mitwirkende", "team", "music by", "musik von")
    private val creditStarts = listOf("special thanks", "thanks to", "thank you to", "huge thanks", "big thanks", "many thanks", "written by",
        "edited by", "animation by", "animated by", "produced by", "directed by", "narrated by", "illustrated by", "research by", "patreon",
        "supporters", "danke an", "vielen dank an", "redaktion:", "autor:", "autorin:", "schnitt:", "sprecher:", "sprecherin:", "kamera:", "grafik:")
    private val promo = Regex(listOf("https?://", "\\bwww\\.", "\\b[a-z0-9-]+\\.(com|de|at|ch|io|ly|co|net|org|tv|me|gg|link)/",
        "\\b(use|with|mit dem|using|promo|rabatt|gutschein|discount)[- ]?code", "\\bpromo", "\\brabatt", "% off", "\\bdiscount",
        "\\bsponsor", "\\bgesponsert", "\\bwerbung\\b", "\\banzeige\\b", "\\baffiliate", "\\blink in\\b", "\\blinks? (below|unten)\\b",
        "\\bnewsletter", "\\bpatreon", "\\bmerch", "\\bshop\\b", "\\bcheck out\\b", "\\bsign up\\b", "\\bsubscribe\\b", "\\babonnier",
        "\\bfree trial\\b", "\\bmembership\\b", "\\binstagram\\b", "\\btiktok\\b", "\\btwitter\\b", "\\bdiscord\\b", "\\bfacebook\\b",
        "\\bpaypal\\b", "\\bspende", "\\bdonate\\b", "\\bfollow us\\b", "\\bfolgt uns\\b", "^@\\w+", "\\s@\\w+").joinToString("|"),
        RegexOption.IGNORE_CASE)
    private val chapterRe = Regex("^[\\[(]?((\\d{1,2}):)?(\\d{1,2}):(\\d{2})[\\])]?\\s*[-–—|:]?\\s*(.+)$")

    fun clean(raw: String): Pair<String, List<Chapter>> {
        val chapters = mutableListOf<Chapter>()
        val paragraphs = mutableListOf<String>()
        val current = mutableListOf<String>()
        var tainted = false
        fun flush() { if (current.isNotEmpty() && !tainted) paragraphs += current.joinToString(" "); current.clear(); tainted = false }
        val lines = raw.replace(Regex("<br\\s*/?>|</p>|</li>|</div>", RegexOption.IGNORE_CASE), "\n").replace(Regex("<[^>]+>"), " ")
            .split("\n").map { FeedParser.plainText(it) }
        for (line in lines) {
            val l = line.trim()
            if (l.isEmpty()) { flush(); continue }
            val low = l.lowercase().trim(' ', ':', '-', '–', '—', '*', '#')
            if (low in creditHeaders || creditHeaders.any { l.lowercase().startsWith("$it:") } || creditStarts.any { low.startsWith(it) }) break
            chapterRe.find(l)?.let { m ->
                val h = m.groupValues[2].toIntOrNull() ?: 0
                chapters += Chapter(h * 3600 + m.groupValues[3].toInt() * 60 + m.groupValues[4].toInt(), m.groupValues[5].trim())
                flush()
            } ?: run {
                val words = l.split(" ")
                val letters = l.count { it.isLetter() }
                if (promo.containsMatchIn(l) || words.count { it.startsWith("#") } * 2 >= words.size || letters * 2 < l.length) tainted = true
                else current += l
            }
        }
        flush()
        val prose = paragraphs.firstOrNull { p -> p.length >= 60 && p.split(" ").size >= 8 && p.count { it.isLetter() || it == ' ' } > p.length * 0.8 }
        return cut(prose ?: "", 300) to chapters
    }

    private fun cut(s: String, n: Int): String {
        if (s.length <= n) return s
        val head = s.take(n)
        val end = Regex("[.!?](\\s|$)").findAll(head).lastOrNull()
        if (end != null && end.range.first > n / 2) return head.substring(0, end.range.first + 1)
        val sp = head.lastIndexOf(' ')
        return (if (sp > 0) head.substring(0, sp) else head) + " …"
    }
}

object YouTube {
    fun channelID(page: String): String? {
        for (p in listOf("\"externalId\":\"(UC[0-9A-Za-z_-]{22})\"", "channel_id=(UC[0-9A-Za-z_-]{22})", "\"channelId\":\"(UC[0-9A-Za-z_-]{22})\"", "/channel/(UC[0-9A-Za-z_-]{22})"))
            Regex(p).find(page)?.let { return it.groupValues[1] }
        return null
    }

    fun feedURL(channelID: String) = "https://www.youtube.com/feeds/videos.xml?channel_id=$channelID"

    /** A link that is really a YouTube video (not just any page with "?v=") */
    fun isVideoLink(link: String): Boolean {
        val host = link.substringAfter("://").substringBefore("/").lowercase()
        return (host.endsWith("youtube.com") || host.endsWith("youtu.be") || host.endsWith("youtube-nocookie.com")) && videoID(link) != null
    }

    fun videoID(link: String): String? {
        Regex("[?&]v=([A-Za-z0-9_-]{6,})").find(link)?.let { return it.groupValues[1] }
        Regex("youtu\\.be/([A-Za-z0-9_-]{6,})").find(link)?.let { return it.groupValues[1] }
        Regex("/(shorts|embed|live)/([A-Za-z0-9_-]{6,})").find(link)?.let { return it.groupValues[2] }
        return null
    }

    fun lengthSeconds(page: String): Int? = Regex("\"lengthSeconds\":\"(\\d+)\"").find(page)?.groupValues?.get(1)?.toIntOrNull()
}

data class TranscriptLine(val start: Double, val text: String)

object Transcript {
    /** json3 ({"events":[{"tStartMs":0,"segs":[{"utf8":"Hello"}]}]}) or timed-text XML */
    fun parse(body: String): List<TranscriptLine> {
        val lines = mutableListOf<TranscriptLine>()
        try {
            val events = JSONObject(body).optJSONArray("events")
            if (events != null) for (i in 0 until events.length()) {
                val e = events.optJSONObject(i) ?: continue
                if (!e.has("tStartMs")) continue
                val segs = e.optJSONArray("segs") ?: continue
                val t = (0 until segs.length()).joinToString("") { segs.optJSONObject(it)?.optString("utf8") ?: "" }.replace("\n", " ").trim()
                if (t.isNotEmpty()) lines += TranscriptLine(e.optDouble("tStartMs") / 1000, t)
            }
        } catch (_: Exception) { }
        if (lines.isEmpty()) {
            for ((pattern, div) in listOf("<text[^>]*start=\"([0-9.]+)\"[^>]*>(.*?)</text>" to 1.0, "<p[^>]*\\st=\"([0-9]+)\"[^>]*>(.*?)</p>" to 1000.0)) {
                for (m in Regex(pattern, RegexOption.DOT_MATCHES_ALL).findAll(body)) {
                    val start = m.groupValues[1].toDoubleOrNull() ?: continue
                    val text = FeedParser.plainText(m.groupValues[2])
                    if (text.isNotEmpty()) lines += TranscriptLine(start / div, text)
                }
                if (lines.isNotEmpty()) break
            }
        }
        // auto captions come in tiny pieces: join them into lines of about a sentence (at most ~20 s)
        val out = mutableListOf<TranscriptLine>()
        for (l in lines.sortedBy { it.start }) {
            val last = out.lastOrNull()
            if (last != null && last.text.length < 90 && l.start - last.start < 20 && !last.text.endsWith(".") && !last.text.endsWith("?") && !last.text.endsWith("!"))
                out[out.size - 1] = last.copy(text = last.text + " " + l.text)
            else out += l
        }
        return out
    }

    fun clock(seconds: Double): String {
        val t = maxOf(0, seconds.toInt())
        return if (t >= 3600) "%d:%02d:%02d".format(t / 3600, t / 60 % 60, t % 60) else "%d:%02d".format(t / 60, t % 60)
    }

    fun toJson(lines: List<TranscriptLine>) = JSONArray(lines.map { JSONObject().put("s", it.start).put("t", it.text) }).toString()
    fun fromJson(s: String): List<TranscriptLine> = try {
        val a = JSONArray(s); (0 until a.length()).map { TranscriptLine(a.getJSONObject(it).getDouble("s"), a.getJSONObject(it).getString("t")) }
    } catch (_: Exception) { emptyList() }
}

/** Kontrast-Modus: other outlets on the same subject – links only, nothing generated */
object Contrast {
    private val stop = setOf("the", "and", "for", "with", "from", "that", "this", "what", "how", "why", "into", "about", "after", "over",
        "der", "die", "das", "und", "mit", "von", "für", "auf", "den", "dem", "des", "ein", "eine", "einer", "nach",
        "wie", "was", "warum", "ist", "sind", "wird", "werden", "nicht", "auch", "über", "beim", "zum", "zur", "sich",
        "new", "video", "live", "says", "will", "has", "have", "are", "his", "her", "its", "their",
        "year", "years", "jahr", "jahre", "jahren", "million", "millions", "first", "more", "most", "than",
        "could", "would", "before", "where", "when", "which", "while", "time", "people", "world",
        "pictures", "photos", "bilder", "heute", "today", "week", "woche", "news", "nachrichten", "neue", "neuen")

    fun keywords(s: String): Set<String> = s.lowercase().split(Regex("[^\\p{L}]+"))
        .filter { it.length >= 4 && it !in stop }.map { if (it.length > 5 && it.endsWith("s")) it.dropLast(1) else it }.toSet()

    fun similarity(a: Set<String>, b: Set<String>): Double =
        if (a.isEmpty() || b.isEmpty()) 0.0 else a.intersect(b).size.toDouble() / a.union(b).size

    /** Outlet without section ("The Guardian – World" → "the guardian") */
    fun outlet(source: String): String {
        var o = source.substringBefore(" – ").trim()
        for (s in listOf(" News", " (English)", " Nachrichten")) if (o.endsWith(s)) o = o.dropLast(s.length)
        if (o.startsWith("DER ") || o.startsWith("DIE ")) o = o.drop(4)
        val aliases = mapOf("dw" to "deutsche welle", "ft" to "financial times", "nyt" to "new york times", "wapo" to "washington post")
        return aliases[o.lowercase()] ?: o.lowercase()
    }

    fun others(item: FeedItem, pool: List<FeedItem>, limit: Int = 6): List<FeedItem> {
        val kw = keywords(item.title + " " + item.summary.take(120))
        val mine = outlet(item.sourceName)
        val seen = mutableSetOf(mine)
        return pool.asSequence().filter { it.id != item.id && outlet(it.sourceName) != mine }
            .map { it to similarity(kw, keywords(it.title + " " + it.summary.take(120))) }
            .filter { it.second >= 0.2 }.sortedByDescending { it.second + (if (it.first.language != item.language) 0.05 else 0.0) }
            .map { it.first }.filter { seen.add(outlet(it.sourceName)) }.take(limit).toList()
    }
}

/** The Feynman gatekeeper: your own summary compared with key points from the source. Nothing is generated. */
object Feynman {
    fun sentences(text: String) = text.replace("\n", " ").split(Regex("[.!?]")).map { it.trim() }.filter { it.split(" ").size >= 2 }

    fun keyPoints(paragraphs: List<String>, highlights: List<String>, chapters: List<Chapter>): List<Pair<String, String>> {
        val out = mutableListOf<Pair<String, String>>()
        val seen = mutableSetOf<String>()
        fun add(text: String, origin: String) {
            val t = text.trim()
            if (t.split(" ").size < 3 || !seen.add(t.lowercase())) return
            out += (if (t.length > 220) t.take(220) + " …" else t) to origin
        }
        var leads = 0
        for ((i, p) in paragraphs.take(4).withIndex()) {
            if (leads >= 3) break
            val first = sentences(p).firstOrNull()
            if (first != null && first.length > 40) { add("$first.", "Absatz ${i + 1}"); leads++ }
        }
        highlights.take(3).forEach { add(it, "Dein Highlight") }
        chapters.take(6).forEach { add(it.title, "Kapitel ${Transcript.clock(it.seconds.toDouble())}") }
        return out.take(8)
    }

    fun coverage(point: String, summary: String): Double {
        val p = Contrast.keywords(point).map { it.take(6) }
        val s = Contrast.keywords(summary).map { it.take(6) }
        if (p.isEmpty()) return 0.0
        return p.count { w -> s.any { it.startsWith(w) || w.startsWith(it) } }.toDouble() / p.size
    }
}
