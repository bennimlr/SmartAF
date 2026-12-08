package at.bennimlr.smartaf.core

import kotlinx.serialization.Serializable
import java.net.URI
import java.net.URLDecoder
import java.util.UUID

/** Gespeicherter Artikel, PDF, Video oder Podcast. */
@Serializable
data class SavedItem(val url: String, val title: String, val source: String? = null, val kind: ReaderKind = ReaderKind.ARTICLE, val savedAt: Long)

/** Markierter Textausschnitt, optional mit Notiz; bei Video und Podcast mit Zeitstempel. */
@Serializable
data class Highlight(
    val id: String = UUID.randomUUID().toString(),
    val url: String,
    val itemTitle: String,
    val source: String? = null,
    val kind: ReaderKind = ReaderKind.ARTICLE,
    val quote: String,
    val note: String = "",
    val timestamp: Double? = null,
    val createdAt: Long,
)

/** Zettelfarben (wie am Mac) */
enum class NoteColor(val label: String, val hex: String) {
    GELB("Gelb", "FFF1A8"), ROSA("Rosa", "FFD6E0"), BLAU("Blau", "D4E8FF"), GRUEN("Grün", "D7F2D0"), LILA("Lila", "E6DBFF");

    val argb: Long get() = 0xFF000000 or hex.toLong(16)
}

/** Eigene Notiz: frei, zu einer Seite gehörend, oder als Haftnotiz direkt auf einer Seite ([posY] gesetzt). */
@Serializable
data class Note(
    val id: String = UUID.randomUUID().toString(),
    val title: String = "",
    val body: String = "",
    val createdAt: Long,
    val updatedAt: Long = createdAt,
    val color: NoteColor = NoteColor.GELB,
    /** Oben an der Pinnwand angeheftet */
    val pinned: Boolean = false,
    val url: String? = null,
    val itemTitle: String? = null,
    /** Haftnotiz: senkrechte Position auf der Seite (0 = oben, 1 = unten) */
    val posY: Double? = null,
) {
    val isSticky: Boolean get() = posY != null
    val displayTitle: String
        get() = title.trim().ifEmpty { body.lineSequence().firstOrNull()?.trim().orEmpty().take(60).ifEmpty { "Neue Notiz" } }
}

/** Alles aus der Bibliothek in einer Datei (bibliothek.json). */
@Serializable
data class LibraryData(
    val saved: List<SavedItem> = emptyList(),
    val highlights: List<Highlight> = emptyList(),
    val notes: List<Note> = emptyList(),
)

/** Bibliothek: Gespeichertes, Markierungen, Notizen. Reine Logik (testbar), gespeichert wird in der App. */
class Library(var data: LibraryData = LibraryData()) {
    fun isSaved(url: String) = data.saved.any { it.url == url }

    /** Speichern oder wieder entfernen. Gibt zurück, ob es jetzt gespeichert ist. */
    fun toggleSaved(url: String, title: String, source: String?, kind: ReaderKind, now: Long): Boolean {
        if (isSaved(url)) {
            data = data.copy(saved = data.saved.filterNot { it.url == url })
            return false
        }
        save(url, title, source, kind, now)
        return true
    }

    fun save(url: String, title: String, source: String?, kind: ReaderKind, now: Long) {
        if (isSaved(url)) return
        val t = title.trim().ifEmpty { ReaderKind.host(url).ifEmpty { url } }
        data = data.copy(saved = listOf(SavedItem(url, t, source, kind, now)) + data.saved)
    }

    fun removeSaved(url: String) { data = data.copy(saved = data.saved.filterNot { it.url == url }) }

    fun highlight(url: String, title: String, source: String?, kind: ReaderKind, quote: String, now: Long, note: String = "", timestamp: Double? = null): Highlight? {
        val q = quote.trim()
        if (q.isEmpty()) return null
        val h = Highlight(
            url = url, itemTitle = title.ifEmpty { ReaderKind.host(url) }, source = source, kind = kind,
            quote = q.take(4000), note = note, timestamp = timestamp, createdAt = now,
        )
        data = data.copy(highlights = data.highlights + h)
        return h
    }

    fun highlights(url: String) = data.highlights.filter { it.url == url }.sortedBy { it.createdAt }

    fun updateHighlight(h: Highlight) { data = data.copy(highlights = data.highlights.map { if (it.id == h.id) h else it }) }
    fun deleteHighlight(id: String) { data = data.copy(highlights = data.highlights.filterNot { it.id == id }) }

    fun newNote(now: Long, body: String = "", url: String? = null, itemTitle: String? = null, posY: Double? = null, color: NoteColor = NoteColor.GELB): Note {
        val n = Note(body = body, createdAt = now, color = color, url = url, itemTitle = itemTitle?.ifEmpty { url?.let(ReaderKind::host) }, posY = posY)
        data = data.copy(notes = data.notes + n)
        return n
    }

    fun note(id: String) = data.notes.firstOrNull { it.id == id }
    fun notes(url: String) = data.notes.filter { it.url == url }.sortedBy { it.createdAt }

    fun updateNote(n: Note) { data = data.copy(notes = data.notes.map { if (it.id == n.id) n else it }) }
    fun deleteNote(id: String) { data = data.copy(notes = data.notes.filterNot { it.id == id }) }

    /** Pinnwand: angeheftete zuerst, dann zuletzt geändert */
    fun board(): List<Note> = data.notes.sortedWith(compareBy<Note>({ !it.pinned }, { -it.updatedAt }))
}

/** Was schon gelesen, angeschaut oder gehört wurde, und wie weit (gelesen.json). Wie `History.swift`. */
class ReadHistory(map: Map<String, Entry> = emptyMap()) {
    @Serializable
    data class Entry(
        val progress: Double,
        val done: Boolean,
        /** Sekunden (Video, Podcast) */
        val position: Double? = null,
        val last: Long,
        val kind: ReaderKind,
        /** Herausgeber, wie beim Öffnen angezeigt (für die Lesestatistik) */
        val source: String? = null,
    )

    var entries: Map<String, Entry> = map; private set

    fun entry(url: String): Entry? = entries[key(url)]

    fun opened(url: String, kind: ReaderKind, source: String?, now: Long) = update(url, kind, now) {
        it.copy(progress = maxOf(it.progress, 0.02), source = source?.takeIf { s -> s.isNotEmpty() } ?: it.source)
    }

    /** Gibt true zurück, wenn sich etwas Sichtbares geändert hat (Abzeichen neu zeichnen) */
    fun progress(url: String, kind: ReaderKind, fraction: Double, now: Long, position: Double? = null): Boolean {
        if (!fraction.isFinite()) return false
        val before = entry(url)
        update(url, kind, now) { e ->
            e.copy(
                progress = maxOf(e.progress, minOf(1.0, fraction)),
                position = position ?: e.position,
                done = e.done || fraction >= doneThreshold(kind),
            )
        }
        val after = entry(url)!!
        return before == null || before.done != after.done || kotlin.math.abs(before.progress - after.progress) >= 0.05
    }

    fun setDone(url: String, kind: ReaderKind, done: Boolean, now: Long) = update(url, kind, now) { e ->
        if (done) e.copy(done = true) else e.copy(done = false, progress = minOf(e.progress, 0.5), position = null)
    }

    private fun update(url: String, kind: ReaderKind, now: Long, change: (Entry) -> Entry) {
        val k = key(url)
        val e = entries[k] ?: Entry(0.0, false, null, now, kind)
        var map = entries + (k to change(e).copy(last = now))
        if (map.size > 5000) map = map.entries.sortedByDescending { it.value.last }.take(4000).associate { it.key to it.value }
        entries = map
    }

    companion object {
        fun doneThreshold(kind: ReaderKind) = if (kind == ReaderKind.VIDEO || kind == ReaderKind.AUDIO) 0.9 else 0.8

        /** Gleiche Seite erkennen: ohne #…, ohne utm_-Parameter, ohne / am Ende, immer https */
        fun key(url: String): String {
            var s = url.substringBefore('#')
            val q = s.substringAfter('?', "")
            if (q.isNotEmpty()) {
                val keep = q.split("&").filter { it.isNotEmpty() && !it.startsWith("utm_") }
                s = s.substringBefore('?') + if (keep.isEmpty()) "" else "?" + keep.joinToString("&")
            }
            if (s.endsWith("/")) s = s.dropLast(1)
            return s.replace("http://", "https://")
        }

        fun doneText(kind: ReaderKind) = when (kind) {
            ReaderKind.VIDEO -> "Angeschaut"
            ReaderKind.AUDIO, ReaderKind.FEED -> "Gehört"
            else -> "Gelesen"
        }

        fun partText(kind: ReaderKind, p: Double): String {
            val pct = Math.round(p * 100).toInt()
            return when (kind) {
                ReaderKind.VIDEO -> if (pct < 5) "Angesehen" else "$pct % angeschaut"
                ReaderKind.AUDIO, ReaderKind.FEED -> if (pct < 5) "Angehört" else "$pct % gehört"
                else -> if (pct < 5) "Geöffnet" else "Angefangen"
            }
        }
    }
}

/** Ausgeblendete Meldungen (30 Tage), wiederherstellbar. Erkannt an den Links der Berichte. */
class HiddenStories(list: List<Entry> = emptyList()) {
    @Serializable
    data class Entry(val title: String, val links: List<String>, val hiddenAt: Long)

    var entries: List<Entry> = list; private set
    private var links: Set<String> = emptySet()

    init { rebuild() }

    fun isHidden(story: Story) = story.articles.any { it.link in links }

    fun hide(story: Story, now: Long) {
        entries = listOf(Entry(story.lead.title, story.articles.map { it.link }.distinct().take(40), now)) + entries
        rebuild()
    }

    fun restore(e: Entry) { entries = entries - e; rebuild() }
    fun restoreAll() { entries = emptyList(); rebuild() }

    fun prune(now: Long) {
        entries = entries.filter { now - it.hiddenAt < KEEP_MS }
        rebuild()
    }

    private fun rebuild() { links = entries.flatMap { it.links }.toSet() }

    companion object { const val KEEP_MS = 30L * 86_400_000 }
}

/** Lieblingsquellen: Websites, deren Startseite man schnell öffnen will (Stern beim Lesen). */
class FavoriteSources(list: List<Source> = emptyList()) {
    @Serializable
    data class Source(val id: String, val name: String, val host: String, val outletId: String? = null, val added: Long) {
        val homepage: String get() = "https://$host"
    }

    var sources: List<Source> = list; private set

    fun contains(id: String) = sources.any { it.id == id }

    fun toggle(s: Source) {
        sources = if (contains(s.id)) sources.filterNot { it.id == s.id } else sources + s
    }

    fun remove(id: String) { sources = sources.filterNot { it.id == id } }

    companion object {
        /** Quelle zu einer Seite: Medium aus der Liste, sonst die Website selbst */
        fun source(url: String, name: String?, outlet: Outlet?, now: Long): Source? {
            val host = ReaderKind.host(url)
            if (host.isEmpty() || !url.startsWith("http")) return null
            if (outlet != null) return Source("outlet:" + outlet.id, outlet.name, host, outlet.id, now)
            return Source("host:$host", name?.takeIf { it.isNotBlank() } ?: host, host, null, now)
        }
    }
}

/** „Später lesen“ von außen: Android-Teilen-Menü oder Link smartaf://save?url=…&title=… */
object ReadLater {
    private val link = Regex("https?://[^\\s<>\"']+")

    /** Aus geteiltem Text (oft „Titel https://…“) Adresse und Titel holen */
    fun fromShare(text: String?, subject: String?): Pair<String, String>? {
        val t = text ?: return null
        val url = link.find(t)?.value?.trimEnd('.', ',', ')', ']') ?: return null
        val rest = t.replace(url, "").trim().trim('-', '–', '|', ':').trim()
        val title = subject?.trim()?.takeIf { it.isNotEmpty() } ?: rest.takeIf { it.isNotEmpty() } ?: ReaderKind.host(url)
        return url to title.take(300)
    }

    /** smartaf://save?url=…&title=… (nur http/https) */
    fun parse(link: String): Pair<String, String>? {
        val u = runCatching { URI(link) }.getOrNull() ?: return null
        if (u.scheme != "smartaf" || u.host != "save") return null
        val params = (u.rawQuery ?: "").split("&").mapNotNull {
            val k = it.substringBefore('='); val v = it.substringAfter('=', "")
            if (k.isEmpty()) null else k to URLDecoder.decode(v, "UTF-8")
        }.toMap()
        val url = params["url"] ?: return null
        if (!(url.startsWith("https://") || url.startsWith("http://"))) return null
        return url to (params["title"]?.trim()?.takeIf { it.isNotEmpty() } ?: ReaderKind.host(url))
    }
}
