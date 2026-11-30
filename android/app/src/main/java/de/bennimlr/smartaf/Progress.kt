package de.bennimlr.smartaf

import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone
import java.util.UUID

fun now(): Double = System.currentTimeMillis().toDouble()

/** Days are "yyyy-MM-dd" strings, exactly like Schicht Habits and the Mac app */
object DayKey {
    private fun fmt(tz: TimeZone) = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = tz }
    private val utc = TimeZone.getTimeZone("UTC")

    fun key(millis: Long = System.currentTimeMillis()): String = fmt(TimeZone.getDefault()).format(millis)

    fun addDays(key: String, n: Int): String {
        val d = try { fmt(utc).parse(key.take(10)) } catch (_: Exception) { null } ?: return key
        return fmt(utc).format(d.time + n * 86_400_000L)
    }

    fun diffDays(a: String, b: String): Int {
        val f = fmt(utc)
        val da = try { f.parse(a.take(10)) } catch (_: Exception) { null } ?: return 0
        val db = try { f.parse(b.take(10)) } catch (_: Exception) { null } ?: return 0
        return Math.round((da.time - db.time) / 86_400_000.0).toInt()
    }

    /** Before `dayStart` (hour) the previous day still counts (night shifts), like Schicht Habits */
    fun logicalToday(dayStart: Int): String {
        val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
        val today = key()
        return if (hour < dayStart) addDays(today, -1) else today
    }
}

enum class ItemStatus(val raw: String) {
    NEW("new"), QUEUED("queued"), IN_PROGRESS("inProgress"), DONE("done"), ARCHIVED("archived"), DROPPED("dropped");

    val hidden get() = this == ARCHIVED || this == DROPPED

    companion object { fun of(s: String?) = entries.firstOrNull { it.raw == s } ?: NEW }
}

/** One thing to learn from, in the same shape as the Mac app's LearnItem (synced in progress.items) */
data class LearnItem(
    val id: String, val title: String, val source: String, val sourceKind: String, val format: String, val url: String,
    val durationMinutes: Int?, val topicId: String?, val status: ItemStatus, val addedAt: String, val progress: Double,
    val paid: Boolean, val updatedAt: Double,
    /** Kept as timeless knowledge: pinned news items do not expire after 7 days */
    val pinned: Boolean = false,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id); put("title", title); put("source", source); put("sourceKind", sourceKind); put("format", format)
        put("url", url); durationMinutes?.let { put("durationMinutes", it) }; topicId?.let { put("topicId", it) }
        put("status", status.raw); put("addedAt", addedAt); put("progress", progress); put("paid", paid)
        put("updatedAt", updatedAt.toLong()); put("pinned", pinned)
    }

    companion object {
        fun from(j: JSONObject) = LearnItem(
            id = j.optString("id"), title = j.optString("title", j.optString("id")), source = j.optString("source"),
            sourceKind = j.optString("sourceKind", "feed"), format = j.optString("format", "article"), url = j.optString("url"),
            durationMinutes = if (j.has("durationMinutes") && !j.isNull("durationMinutes")) j.optInt("durationMinutes") else null,
            topicId = j.optString("topicId").ifEmpty { null }, status = ItemStatus.of(j.optString("status")),
            addedAt = j.optString("addedAt"), progress = j.optDouble("progress", 0.0).let { if (it.isNaN()) 0.0 else it },
            paid = j.optBoolean("paid"), updatedAt = j.optDouble("updatedAt", 0.0), pinned = j.optBoolean("pinned"),
        )

        fun from(f: FeedItem, topicId: String?, day: String) = LearnItem(
            id = f.id, title = f.title, source = f.sourceName,
            sourceKind = if (f.isPodcast) "podcast" else if (f.isVideo) "youtube" else "feed",
            format = if (f.isPodcast) "podcast" else if (f.isVideo) "video" else "article", url = f.link,
            durationMinutes = f.minutes, topicId = topicId, status = ItemStatus.NEW, addedAt = day, progress = 0.0,
            paid = f.paid, updatedAt = 0.0,
        )
    }
}

/** A passage you marked, with your own note (same fields as the Mac app) */
data class Highlight(
    val id: String, val itemId: String, val itemTitle: String, val source: String, val url: String, val format: String,
    val quote: String, val note: String, val timestamp: Double?, val topicId: String?, val created: String,
    val updatedAt: Double, val deleted: Boolean,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id); put("itemId", itemId); put("itemTitle", itemTitle); put("source", source); put("url", url)
        put("format", format); put("quote", quote); put("note", note); timestamp?.let { put("timestamp", it) }
        topicId?.let { put("topicId", it) }; put("created", created); put("updatedAt", updatedAt.toLong()); put("deleted", deleted)
    }

    /** Link that jumps back: text fragment for articles, t= for videos and episodes */
    val sourceLink: String get() {
        val base = url.substringBefore("#")
        timestamp?.let { t ->
            val s = t.toInt()
            return if (format == "video") {
                val clean = url.replace(Regex("[?&]t=[^&]*"), "")
                clean + (if (clean.contains("?")) "&" else "?") + "t=${s}s"
            } else "$base#t=$s"
        }
        if (quote.isEmpty()) return url
        val words = Highlights.normalized(quote).split(" ")
        fun enc(s: String) = java.net.URLEncoder.encode(s, "UTF-8").replace("+", "%20")
        val frag = if (words.size <= 8) enc(words.joinToString(" "))
                   else enc(words.take(4).joinToString(" ")) + "," + enc(words.takeLast(4).joinToString(" "))
        return "$base#:~:text=$frag"
    }

    companion object {
        fun from(j: JSONObject) = Highlight(
            id = j.optString("id"), itemId = j.optString("itemId"), itemTitle = j.optString("itemTitle"), source = j.optString("source"),
            url = j.optString("url"), format = j.optString("format", "article"), quote = j.optString("quote"), note = j.optString("note"),
            timestamp = if (j.has("timestamp") && !j.isNull("timestamp")) j.optDouble("timestamp") else null,
            topicId = j.optString("topicId").ifEmpty { null }, created = j.optString("created"),
            updatedAt = j.optDouble("updatedAt", 0.0), deleted = j.optBoolean("deleted"),
        )
    }
}

object Highlights {
    const val MAX_QUOTE = 1200
    const val MAX_NOTE = 1500
    const val MAX_COUNT = 2000
    const val MIN_NOTE = 3

    /** Whitespace and typographic quotes / dashes do not count as differences; everything else must match exactly */
    fun normalized(s: String): String {
        var t = s
        for ((a, b) in listOf(" " to " ", "„" to "\"", "“" to "\"", "”" to "\"", "‚" to "'", "‘" to "'", "’" to "'",
            "«" to "\"", "»" to "\"", "–" to "-", "—" to "-", "­" to "")) t = t.replace(a, b)
        return t.replace(Regex("\\s+"), " ").trim()
    }

    fun isVerbatim(quote: String, text: String): Boolean {
        val q = normalized(quote)
        return q.isNotEmpty() && normalized(text).contains(q)
    }

    /** A plain mark (amber, no note, like a highlighter pen): only the quote has to stand in the text */
    fun markProblem(quote: String, sourceText: String?): String? {
        if (quote.isEmpty()) return "Markiere eine Stelle im Text."
        if (quote.length > MAX_QUOTE) return "Die Markierung ist zu lang (höchstens $MAX_QUOTE Zeichen)."
        if (sourceText == null || !isVerbatim(quote, sourceText)) return "Das Zitat steht so nicht im Text – bitte direkt im Text markieren."
        return null
    }

    /** Why a highlight cannot be saved yet (null = fine) */
    fun problem(quote: String, note: String, timestamp: Double?, sourceText: String?): String? {
        val n = note.trim()
        if (n.length < MIN_NOTE) return "Bitte schreib in eigenen Worten, warum das relevant ist."
        if (n.length > MAX_NOTE) return "Die Notiz ist zu lang."
        if (quote.isEmpty()) return if (timestamp == null) "Markiere eine Stelle im Text." else null
        if (quote.length > MAX_QUOTE) return "Die Markierung ist zu lang (höchstens $MAX_QUOTE Zeichen)."
        if (sourceText == null || !isVerbatim(quote, sourceText)) return "Das Zitat steht so nicht im Text – bitte direkt im Text markieren."
        return null
    }
}

/** A built-in or own source */
data class ContentSource(val kind: String, val value: String, val name: String, val language: String, val paid: Boolean, val optional: Boolean) {
    val id get() = "$kind:$value"

    fun toJson(): JSONObject = JSONObject().apply {
        put("kind", kind); put("value", value); put("name", name); put("language", language)
        if (paid) put("paid", true)
        if (optional) put("optional", true)
    }

    companion object {
        fun from(j: JSONObject) = ContentSource(
            kind = j.optString("kind").let { if (it == "youtube" || it == "podcast") it else "feed" }, value = j.optString("value"),
            name = j.optString("name", j.optString("value")), language = j.optString("language", "en"),
            paid = j.optBoolean("paid"), optional = j.optBoolean("optional"),
        )
    }
}

/**
 * Everything you did in SmartAF – the same JSON as the Mac app (users/{uid}/tracker/smartaf, field "data",
 * see docs/data-model.md). Kept as JSON so fields this app does not use (glossary, ratings …) survive untouched.
 */
class Progress(val json: JSONObject = JSONObject()) {
    fun obj(key: String): JSONObject = json.optJSONObject(key) ?: JSONObject().also { json.put(key, it) }
    fun arr(key: String): JSONArray = json.optJSONArray(key) ?: JSONArray().also { json.put(key, it) }
    var updatedAt: Double
        get() = json.optDouble("updatedAt", 0.0)
        set(v) { json.put("updatedAt", v.toLong()) }

    private fun touch(t: Double = now()) { updatedAt = t }

    // MARK: items

    fun item(id: String): LearnItem? = json.optJSONObject("items")?.optJSONObject(id)?.let { LearnItem.from(it) }

    fun items(): List<LearnItem> {
        val m = json.optJSONObject("items") ?: return emptyList()
        return m.keys().asSequence().mapNotNull { k -> m.optJSONObject(k)?.let { LearnItem.from(it) } }.toList()
    }

    fun status(id: String): ItemStatus = item(id)?.status ?: if (json.optJSONObject("done")?.has(id) == true) ItemStatus.DONE else ItemStatus.NEW

    /** Writes an item, keeping fields of the stored entry this app does not know */
    private fun putItem(it: LearnItem) {
        val m = obj("items")
        val j = it.toJson()
        m.optJSONObject(it.id)?.let { old -> for (k in old.keys()) if (!j.has(k)) j.put(k, old.get(k)) }
        m.put(it.id, j)
    }

    fun setStatus(item: LearnItem, status: ItemStatus, day: String) {
        val t = now()
        val old = item(item.id) ?: item
        val it = old.copy(status = status, updatedAt = t, addedAt = old.addedAt.ifEmpty { day })
        putItem(it)
        touch(t)
        if (status == ItemStatus.DONE) markDone(item.id, day)
        pruneItems()
    }

    fun setProgress(item: LearnItem, value: Double, day: String) {
        val t = now()
        val old = item(item.id) ?: item.copy(addedAt = day)
        val status = if (old.status == ItemStatus.NEW || old.status == ItemStatus.QUEUED) ItemStatus.IN_PROGRESS else old.status
        putItem(old.copy(progress = value, status = status, updatedAt = t))
        touch(t)
    }

    fun markSeen(id: String, day: String) {
        val s = obj("seen")
        if (!s.has(id)) { s.put(id, day); touch() }
    }

    /** News: "Gelesen" – off the page, but it does not count as learned */
    fun markRead(item: LearnItem, day: String) {
        val t = now()
        val old = item(item.id) ?: item
        putItem(old.copy(status = ItemStatus.DONE, updatedAt = t, addedAt = old.addedAt.ifEmpty { day }))
        if (!obj("seen").has(item.id)) obj("seen").put(item.id, day)
        touch(t)
        pruneItems()
    }

    fun markDone(id: String, day: String) {
        item(id)?.let { if (it.status != ItemStatus.DONE) putItem(it.copy(status = ItemStatus.DONE, updatedAt = now())) }
        val done = obj("done")
        if (done.has(id)) return
        done.put(id, day)
        if (!obj("seen").has(id)) obj("seen").put(id, day)
        val perDay = obj("perDay")
        perDay.put(day, perDay.optInt(day, 0) + 1)
        touch()
    }

    /** Pin an item as "zeitloses Wissen" (or unpin it) */
    fun setPinned(item: LearnItem, on: Boolean, day: String) {
        val t = now()
        val stored = item(item.id)
        val old = stored ?: item.copy(status = if (item.status == ItemStatus.NEW) ItemStatus.QUEUED else item.status)
        putItem(old.copy(pinned = on, updatedAt = t, addedAt = old.addedAt.ifEmpty { day }))
        touch(t)
    }

    /** Open news items older than 7 days are archived automatically, unless pinned (same rule as the Mac) */
    fun expireNews(today: String): Int {
        val t = now()
        var n = 0
        for (it in items()) {
            if (it.topicId != "news" || it.pinned || it.addedAt.isEmpty()) continue
            if (it.status != ItemStatus.NEW && it.status != ItemStatus.QUEUED && it.status != ItemStatus.IN_PROGRESS) continue
            if (DayKey.diffDays(today, it.addedAt) < NEWS_EXPIRY_DAYS) continue
            putItem(it.copy(status = ItemStatus.ARCHIVED, updatedAt = t)); n++
        }
        if (n > 0) touch(t)
        return n
    }

    fun learnedOn(day: String) = json.optJSONObject("perDay")?.optInt(day, 0) ?: 0

    fun streak(today: String): Int {
        val perDay = json.optJSONObject("perDay") ?: return 0
        var n = 0
        var day = today
        if (perDay.optInt(day, 0) == 0) day = DayKey.addDays(day, -1)
        while (perDay.optInt(day, 0) > 0) { n++; day = DayKey.addDays(day, -1) }
        return n
    }

    private fun pruneItems() {
        val m = json.optJSONObject("items") ?: return
        if (m.length() <= MAX_ITEMS) return
        fun rank(s: ItemStatus) = when (s) { ItemStatus.NEW -> 0; ItemStatus.DROPPED -> 1; ItemStatus.DONE -> 2; ItemStatus.ARCHIVED -> 3; else -> 9 }
        val removable = items().filter { rank(it.status) < 9 }.sortedWith(compareBy({ rank(it.status) }, { it.updatedAt }))
        for (it in removable.take(m.length() - MAX_ITEMS)) m.remove(it.id)
    }

    // MARK: highlights

    fun highlights(): List<Highlight> {
        val m = json.optJSONObject("highlights") ?: return emptyList()
        return m.keys().asSequence().mapNotNull { m.optJSONObject(it)?.let(Highlight::from) }.filter { !it.deleted }
            .sortedByDescending { it.updatedAt }.toList()
    }

    fun addHighlight(item: LearnItem, quote: String, note: String, timestamp: Double?, day: String): Highlight {
        val h = Highlight(UUID.randomUUID().toString().lowercase(), item.id, item.title, item.source, item.url, item.format,
            quote.trim(), note.trim(), timestamp, item.topicId, day, now(), false)
        obj("highlights").put(h.id, h.toJson())
        touch(h.updatedAt)
        return h
    }

    fun updateNote(h: Highlight, note: String) {
        val n = h.copy(note = note.trim(), updatedAt = now())
        obj("highlights").put(h.id, n.toJson())
        touch(n.updatedAt)
    }

    fun deleteHighlight(h: Highlight) {
        val n = h.copy(deleted = true, updatedAt = now())
        obj("highlights").put(h.id, n.toJson())
        touch(n.updatedAt)
    }

    // MARK: ratings ("Was hat dir die Quelle gebracht?")

    fun rating(itemId: String): Int = json.optJSONObject("ratings")?.optJSONObject(itemId)?.optInt("stars", 0) ?: 0

    fun rate(item: LearnItem, stars: Int, day: String) {
        val t = now()
        obj("ratings").put(item.id, JSONObject().put("source", item.source).put("stars", stars.coerceIn(1, 5)).put("day", day).put("updatedAt", t.toLong()))
        touch(t)
    }

    /** Your average stars and how many items you rated, for one source */
    fun sourceRating(source: String): Pair<Double, Int>? {
        val m = json.optJSONObject("ratings") ?: return null
        val stars = m.keys().asSequence().mapNotNull { m.optJSONObject(it) }.filter { it.optString("source") == source }.map { it.optInt("stars") }.filter { it > 0 }.toList()
        return if (stars.isEmpty()) null else stars.average() to stars.size
    }

    /** Average stars per source name (sorting signal) */
    fun sourceAverages(): Map<String, Double> {
        val m = json.optJSONObject("ratings") ?: return emptyMap()
        val bySource = mutableMapOf<String, MutableList<Int>>()
        for (k in m.keys()) m.optJSONObject(k)?.let { bySource.getOrPut(it.optString("source")) { mutableListOf() }.add(it.optInt("stars")) }
        return bySource.mapValues { it.value.average() }
    }

    // MARK: resurfacing ("Wiederentdecken": highlights and open items come back after 3, 10, 30 days)

    data class Resurface(val key: String, val stage: Int, val due: String, val highlight: Highlight?, val item: LearnItem?)

    private fun resurfaceState(key: String, made: String): Pair<Int, String> {
        val r = json.optJSONObject("resurface")?.optJSONObject(key)
        if (r != null) return r.optInt("stage") to r.optString("due")
        return 0 to DayKey.addDays(made.ifEmpty { DayKey.key() }, INTERVALS[0])
    }

    fun dueResurface(today: String, limit: Int = 3): List<Resurface> {
        val out = mutableListOf<Resurface>()
        for (h in highlights()) {
            val k = "h:${h.id}"
            val (stage, due) = resurfaceState(k, h.created)
            if (stage < INTERVALS.size && due <= today) out += Resurface(k, stage, due, h, null)
        }
        for (it in items()) if (it.status == ItemStatus.QUEUED || it.status == ItemStatus.IN_PROGRESS) {
            val k = "i:${it.id}"
            val (stage, due) = resurfaceState(k, it.addedAt)
            if (stage < INTERVALS.size && due <= today) out += Resurface(k, stage, due, null, it)
        }
        return out.sortedWith(compareBy({ it.due }, { it.key })).take(limit)
    }

    /** "Behalten": next interval; after the last one it is finished. "Archivieren" finishes it right away. */
    fun resurfaceKeep(r: Resurface, today: String) {
        val next = r.stage + 1
        val v = if (next < INTERVALS.size) JSONObject().put("stage", next).put("due", DayKey.addDays(today, INTERVALS[next]))
                else JSONObject().put("stage", INTERVALS.size).put("due", r.due)
        obj("resurface").put(r.key, v)
        touch()
    }

    fun resurfaceFinish(r: Resurface) {
        obj("resurface").put(r.key, JSONObject().put("stage", INTERVALS.size).put("due", r.due))
        r.item?.let { setStatus(it, ItemStatus.ARCHIVED, DayKey.key()) }
        touch()
    }

    // MARK: sources

    fun addedSources(): List<Pair<String, ContentSource>> {
        val m = json.optJSONObject("addedSources") ?: return emptyList()
        val out = mutableListOf<Pair<String, ContentSource>>()
        for (topic in m.keys().asSequence().sorted()) {
            val a = m.optJSONArray(topic) ?: continue
            for (i in 0 until a.length()) a.optJSONObject(i)?.let { out += topic to ContentSource.from(it) }
        }
        return out
    }

    fun addSource(topicId: String, s: ContentSource) {
        val m = obj("addedSources")
        val a = m.optJSONArray(topicId) ?: JSONArray().also { m.put(topicId, it) }
        a.put(s.copy(optional = false).toJson())
        touch()
    }

    fun removeOwnSource(id: String) {
        val m = obj("addedSources")
        for (topic in m.keys().asSequence().toList()) {
            val a = m.optJSONArray(topic) ?: continue
            val keep = JSONArray()
            for (i in 0 until a.length()) a.optJSONObject(i)?.let { if (ContentSource.from(it).id != id) keep.put(it) }
            if (keep.length() == 0) m.remove(topic) else m.put(topic, keep)
        }
        touch()
    }

    private fun stringSet(key: String): MutableSet<String> {
        val a = json.optJSONArray(key) ?: return mutableSetOf()
        return (0 until a.length()).map { a.optString(it) }.toMutableSet()
    }

    private fun putSet(key: String, s: Set<String>) { json.put(key, JSONArray(s.sorted())) }

    fun isEnabled(s: ContentSource) = if (s.optional) stringSet("enabledSources").contains(s.id) else !stringSet("hiddenSources").contains(s.id)

    fun setEnabled(s: ContentSource, on: Boolean) {
        if (s.optional) {
            val e = stringSet("enabledSources"); if (on) e.add(s.id) else e.remove(s.id); putSet("enabledSources", e)
        } else {
            val h = stringSet("hiddenSources"); if (on) h.remove(s.id) else h.add(s.id); putSet("hiddenSources", h)
        }
        touch()
    }

    fun topicOverride(id: String): String? = json.optJSONObject("topicOverrides")?.optString(id)?.ifEmpty { null }

    fun setTopic(sourceId: String, topicId: String, defaultTopic: String) {
        val m = obj("topicOverrides")
        if (topicId == defaultTopic) m.remove(sourceId) else m.put(sourceId, topicId)
        touch()
    }

    fun hiddenSelectors(): JSONObject = json.optJSONObject("hiddenSelectors") ?: JSONObject()

    fun copy() = Progress(JSONObject(json.toString()))

    companion object {
        const val MAX_ITEMS = 1500
        const val NEWS_EXPIRY_DAYS = 7
        val INTERVALS = listOf(3, 10, 30)

        fun parse(s: String?): Progress = try { Progress(JSONObject(s ?: "{}")) } catch (_: Exception) { Progress() }

        /** Combine two copies (other device + this one) exactly like the Mac app: nothing learned is lost. */
        fun merged(local: Progress, remote: Progress): Progress {
            val a = local.json
            val b = remote.json
            val m = JSONObject(a.toString())
            // unknown fields from the other copy survive too
            for (k in b.keys()) if (!m.has(k)) m.put(k, b.get(k))

            fun mergeMap(key: String, pick: (Any, Any) -> Any) {
                val x = a.optJSONObject(key) ?: JSONObject()
                val y = b.optJSONObject(key) ?: JSONObject()
                val out = JSONObject(x.toString())
                for (k in y.keys()) out.put(k, if (out.has(k)) pick(out.get(k), y.get(k)) else y.get(k))
                m.put(key, out)
            }
            mergeMap("seen") { p, q -> if (p.toString() <= q.toString()) p else q }
            mergeMap("done") { p, q -> if (p.toString() <= q.toString()) p else q }
            mergeMap("perDay") { p, q -> if ((p as? Number)?.toInt() ?: 0 >= ((q as? Number)?.toInt() ?: 0)) p else q }

            val newer = if (remote.updatedAt > local.updatedAt) b else a
            for (k in listOf("addedSources", "hiddenSources", "enabledSources", "hiddenSelectors", "topicOverrides")) {
                if (newer.has(k)) m.put(k, newer.get(k)) else m.remove(k)
            }

            val byUpdated: (Any, Any) -> Any = { p, q ->
                val pu = (p as? JSONObject)?.optDouble("updatedAt", 0.0) ?: 0.0
                val qu = (q as? JSONObject)?.optDouble("updatedAt", 0.0) ?: 0.0
                if (qu > pu) q else p
            }
            mergeMap("items", byUpdated)
            mergeMap("highlights", byUpdated)
            mergeMap("glossary", byUpdated)
            mergeMap("ratings", byUpdated)
            mergeMap("resurface") { p, q ->
                val ps = (p as? JSONObject)?.optInt("stage") ?: 0
                val qs = (q as? JSONObject)?.optInt("stage") ?: 0
                if (ps != qs) { if (ps > qs) p else q }
                else if (((p as? JSONObject)?.optString("due") ?: "") >= ((q as? JSONObject)?.optString("due") ?: "")) p else q
            }
            m.put("updatedAt", maxOf(local.updatedAt, remote.updatedAt).toLong())
            val out = Progress(m)
            out.pruneItems()
            out.pruneHighlights()
            return out
        }

        /** Same JSON with sorted keys, to compare two copies */
        fun canonical(v: Any?): String = when (v) {
            is JSONObject -> v.keys().asSequence().sorted().joinToString(",", "{", "}") { JSONObject.quote(it) + ":" + canonical(v.opt(it)) }
            is JSONArray -> (0 until v.length()).joinToString(",", "[", "]") { canonical(v.opt(it)) }
            is String -> JSONObject.quote(v)
            is Number -> if (v.toDouble() == Math.rint(v.toDouble()) && Math.abs(v.toDouble()) < 1e15) v.toLong().toString() else v.toString()
            null, JSONObject.NULL -> "null"
            else -> v.toString()
        }
    }

    private fun pruneHighlights() {
        val m = json.optJSONObject("highlights") ?: return
        if (m.length() <= Highlights.MAX_COUNT) return
        val all = m.keys().asSequence().mapNotNull { m.optJSONObject(it)?.let(Highlight::from) }.toList()
            .sortedWith(compareBy({ if (it.deleted) 0 else 1 }, { it.updatedAt }))
        for (h in all.take(m.length() - Highlights.MAX_COUNT)) m.remove(h.id)
    }
}
