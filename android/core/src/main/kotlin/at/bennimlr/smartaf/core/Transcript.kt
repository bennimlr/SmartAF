package at.bennimlr.smartaf.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.net.URI
import java.util.Locale

/** Eine Zeile Untertitel/Transkript mit Startzeit in Sekunden. */
data class TranscriptLine(val start: Double, val text: String)

/** Transkripte lesen (YouTube json3/XML, WebVTT/SRT, Podcasting-2.0-JSON). Wie `Transcript.swift`. */
object Transcript {
    fun parseJSON3(text: String): List<TranscriptLine> {
        val root = runCatching { DataJson.parseToJsonElement(text) as? JsonObject }.getOrNull() ?: return emptyList()
        val events = root["events"] as? JsonArray ?: return emptyList()
        val lines = events.mapNotNull { e ->
            val o = e as? JsonObject ?: return@mapNotNull null
            val start = o["tStartMs"]?.jsonPrimitive?.doubleOrNull ?: return@mapNotNull null
            val segs = o["segs"] as? JsonArray ?: return@mapNotNull null
            val t = segs.joinToString("") { (it as? JsonObject)?.get("utf8")?.jsonPrimitive?.contentOrNull ?: "" }
                .replace("\n", " ").trim()
            if (t.isEmpty()) null else TranscriptLine(start / 1000, t)
        }
        return merged(lines)
    }

    fun parsePodcastJSON(text: String): List<TranscriptLine> {
        val root = runCatching { DataJson.parseToJsonElement(text) as? JsonObject }.getOrNull() ?: return emptyList()
        val segs = root["segments"] as? JsonArray ?: return emptyList()
        return merged(segs.mapNotNull { s ->
            val o = s as? JsonObject ?: return@mapNotNull null
            val t = o["startTime"]?.jsonPrimitive?.doubleOrNull ?: return@mapNotNull null
            val b = o["body"]?.jsonPrimitive?.contentOrNull?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            TranscriptLine(t, b)
        })
    }

    fun parseXML(xml: String): List<TranscriptLine> {
        val patterns = listOf(
            Regex("<text[^>]*start=\"([0-9.]+)\"[^>]*>(.*?)</text>", RegexOption.DOT_MATCHES_ALL) to 1.0,
            Regex("<p[^>]*\\st=\"([0-9]+)\"[^>]*>(.*?)</p>", RegexOption.DOT_MATCHES_ALL) to 1000.0,
        )
        for ((re, div) in patterns) {
            val lines = re.findAll(xml).mapNotNull { m ->
                val start = m.groupValues[1].toDoubleOrNull() ?: return@mapNotNull null
                val t = Plain.plain(m.groupValues[2], 10_000)
                if (t.isEmpty()) null else TranscriptLine(start / div, t)
            }.toList()
            if (lines.isNotEmpty()) return merged(lines)
        }
        return emptyList()
    }

    fun parseCues(text: String): List<TranscriptLine> {
        val lines = ArrayList<TranscriptLine>()
        for (b in text.replace("\r\n", "\n").split("\n\n")) {
            val rows = b.split("\n").filter { it.isNotEmpty() }
            val i = rows.indexOfFirst { it.contains("-->") }
            if (i < 0) continue
            val start = seconds(rows[i].substringBefore("-->").trim()) ?: continue
            val body = rows.drop(i + 1).joinToString(" ").replace(Regex("<v [^>]*>"), "")
            val clean = Plain.plain(body, 10_000)
            if (clean.isNotEmpty()) lines.add(TranscriptLine(start, clean))
        }
        return merged(lines)
    }

    fun parse(text: String): List<TranscriptLine> {
        for (p in listOf(parseJSON3(text), parsePodcastJSON(text))) if (p.isNotEmpty()) return p
        if (text.contains("-->")) return parseCues(text)
        return parseXML(text)
    }

    /** „01:02:03.500“ / „02:03,5“ → Sekunden */
    fun seconds(s: String): Double? {
        val parts = s.replace(",", ".").split(":").map { it.toDoubleOrNull() }
        if (parts.isEmpty() || parts.any { it == null }) return null
        return parts.filterNotNull().fold(0.0) { acc, v -> acc * 60 + v }
    }

    /** Automatische Untertitel kommen in kleinen Stücken; zu Sätzen zusammenfügen (höchstens ~20 s) */
    fun merged(lines: List<TranscriptLine>): List<TranscriptLine> {
        val out = ArrayList<TranscriptLine>()
        for (l in lines.sortedBy { it.start }) {
            val last = out.lastOrNull()
            if (last != null && last.text.length < 90 && l.start - last.start < 20 &&
                !(last.text.endsWith(".") || last.text.endsWith("?") || last.text.endsWith("!"))
            ) {
                out[out.lastIndex] = last.copy(text = last.text + " " + l.text)
            } else out.add(l)
        }
        return out
    }

    fun search(lines: List<TranscriptLine>, query: String): List<TranscriptLine> {
        val q = query.trim()
        if (q.isEmpty()) return lines
        val f = Clusterer.fold(q)
        return lines.filter { Clusterer.fold(it.text).contains(f) }
    }

    /** Index der Zeile, die bei `time` läuft */
    fun current(lines: List<TranscriptLine>, time: Double): Int? =
        lines.indexOfLast { it.start <= time + 0.25 }.takeIf { it >= 0 }

    /** „1:02:03“ / „4:05“ */
    fun clock(seconds: Double): String {
        val t = if (seconds.isFinite()) maxOf(0, seconds.toInt()) else 0
        return if (t >= 3600) String.format(Locale.ROOT, "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60)
        else String.format(Locale.ROOT, "%d:%02d", t / 60, t % 60)
    }

    fun youtubeId(link: String): String? {
        val u = runCatching { URI(link) }.getOrNull() ?: return null
        val host = u.host?.lowercase() ?: return null
        if (!(host.contains("youtube.com") || host.contains("youtu.be") || host.contains("youtube-nocookie.com"))) return null
        u.rawQuery?.split("&")?.firstOrNull { it.startsWith("v=") }?.substring(2)?.takeIf { it.isNotEmpty() }?.let { return it }
        val parts = (u.path ?: "").split("/").filter { it.isNotEmpty() }
        if (host.contains("youtu.be")) return parts.firstOrNull()
        val i = parts.indexOfFirst { it == "shorts" || it == "embed" || it == "live" }
        return if (i >= 0 && i + 1 < parts.size) parts[i + 1] else null
    }
}

/** Was in der App gelesen, angesehen oder angehört wird. */
enum class ReaderKind {
    ARTICLE, PDF, VIDEO, AUDIO, FEED;

    companion object {
        fun guess(link: String): ReaderKind {
            if (Transcript.youtubeId(link) != null) return VIDEO
            val path = runCatching { URI(link).path ?: "" }.getOrDefault("").lowercase()
            val ext = path.substringAfterLast('/').substringAfterLast('.', "")
            return when {
                ext == "pdf" -> PDF
                ext in setOf("mp3", "m4a", "aac", "ogg", "opus", "wav") -> AUDIO
                ext in setOf("rss", "xml", "podcast") || path.contains("/feed") -> FEED
                else -> ARTICLE
            }
        }

        /** Website ohne „www.“ (für Einstellungen je Website) */
        fun host(link: String): String =
            (runCatching { URI(link).host }.getOrNull() ?: "").lowercase().removePrefix("www.")
    }
}
