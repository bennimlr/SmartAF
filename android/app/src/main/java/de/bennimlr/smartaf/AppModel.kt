package de.bennimlr.smartaf

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/** Network helper for feeds and pages: follows redirects (also http → https), browser-like user agent */
object Net {
    const val UA = "Mozilla/5.0 (Linux; Android 14; SM-S921B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36"

    fun get(url: String, timeout: Int = 15000): String? = try { fetch(url, timeout) } catch (_: Exception) { null }

    private fun fetch(url: String, timeout: Int): String? {
        var u = url
        repeat(6) {
            val c = (URL(u).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = false
                connectTimeout = timeout; readTimeout = timeout
                setRequestProperty("User-Agent", UA)
                setRequestProperty("Accept-Language", "de-DE,de;q=0.9,en;q=0.8")
                setRequestProperty("Cookie", "CONSENT=YES+1")
            }
            try {
                val code = c.responseCode
                if (code in 300..399) {
                    val loc = c.getHeaderField("Location") ?: return null
                    u = URL(URL(u), loc).toString()
                    return@repeat
                }
                if (code !in 200..299) return null
                return c.inputStream.bufferedReader().use { it.readText() }
            } catch (_: Exception) {
                return null
            } finally { c.disconnect() }
        }
        return null
    }
}

/** One story of the Redaktion's edition (docs/redaktion.md) */
data class EditionStory(
    val regions: List<String>, val theme: String, val mediaCountry: String, val relevant: Boolean, val celebrity: Boolean,
    val lowValue: Boolean, val breaking: Boolean, val count: Int, val outlets: List<EditionOutlet>,
)

data class EditionOutlet(val name: String, val title: String, val url: String, val trust: Double?, val leaning: String?, val paid: Boolean)

/** The whole app state. Lives as long as the process; screens read it through Compose state. */
object AppModel {
    private lateinit var ctx: Context
    private lateinit var prefs: SharedPreferences
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val syncLock = Mutex()

    /** Bumped on every change of `progress`, so screens recompute */
    var version by mutableIntStateOf(0)
        private set
    var progress = Progress()
        private set
    var feeds by mutableStateOf<Map<String, List<FeedItem>>>(emptyMap())
        private set
    var fetching by mutableStateOf(false)
        private set
    var syncState by mutableStateOf("Nicht verbunden")
        private set
    var connected by mutableStateOf(false)
        private set
    var lastFetch by mutableStateOf(0L)
        private set
    /** News edition from the Redaktion (GitHub, hourly; users/{uid}/tracker/news): lead item of each story */
    var edition by mutableStateOf<List<FeedItem>>(emptyList())
        private set
    /** Story id → independent outlets reporting it (from the edition) */
    private var editionCounts: Map<String, Int> = emptyMap()
    /** Story id → facets, relevance and the outlets of the story (from the edition) */
    private var editionMeta: Map<String, EditionStory> = emptyMap()
    /** When the edition was built (ms), 0 = none */
    var editionUpdated by mutableStateOf(0L)
        private set
    var dayStart = 4
        private set
    /** "system", "light" or "dark" – the Hell/Dunkel switch */
    var themeMode by mutableStateOf("system")
        private set
    /** Schicht-Habits cards to review today (reviews due + new ones up to the daily limit), null = unknown */
    var dueCards by mutableStateOf<Int?>(null)
        private set

    private var client: FirestoreClient? = null
    private var dirty = false
    private var pushJob: Job? = null
    private val channelIDs = mutableMapOf<String, String>()

    val today get() = DayKey.logicalToday(dayStart)

    fun init(context: Context) {
        if (::ctx.isInitialized) return
        ctx = context.applicationContext
        prefs = ctx.getSharedPreferences("smartaf", Context.MODE_PRIVATE)
        Catalog.load(ctx.assets.open("topics.json").bufferedReader().use { it.readText() })
        Markets.load(ctx.assets.open("markets.json").bufferedReader().use { it.readText() })
        runCatching { Trust.load(ctx.assets.open("outlets.json").bufferedReader().use { it.readText() }) }
        channelIDs.putAll(Catalog.channelIDs)
        readFile("channels.json")?.let { s -> runCatching { JSONObject(s) }.getOrNull()?.let { j -> j.keys().forEach { channelIDs[it] = j.getString(it) } } }
        dayStart = prefs.getInt("dayStart", 4)
        themeMode = prefs.getString("themeMode", "system") ?: "system"
        if (prefs.contains("dueCards") && prefs.getString("dueCardsDay", null) == today) dueCards = prefs.getInt("dueCards", 0)
        dirty = prefs.getBoolean("dirty", false)
        progress = Progress.parse(readFile("progress.json"))
        lastFetch = prefs.getLong("lastFetch", 0)
        readFile("feeds.json")?.let { s ->
            runCatching {
                val j = JSONObject(s)
                feeds = j.keys().asSequence().associateWith { k -> val a = j.getJSONArray(k); (0 until a.length()).map { FeedItem.from(a.getJSONObject(it)) } }
            }
        }
        readFile("edition.json")?.let { runCatching { applyEdition(it) } }
        prefs.getString("refreshToken", null)?.let { token ->
            client = FirestoreClient(token, prefs.getString("uid", null)) { prefs.edit().putString("refreshToken", it).apply() }
            connected = true
            syncState = "Verbunden"
        }
    }

    // MARK: files

    private fun file(name: String) = File(ctx.filesDir, name)
    private fun readFile(name: String): String? = file(name).takeIf { it.exists() }?.readText()
    private fun writeFile(name: String, text: String) {
        val f = file(name); f.parentFile?.mkdirs()
        val tmp = File(f.path + ".tmp"); tmp.writeText(text); tmp.renameTo(f)
    }

    private fun hash(s: String) = MessageDigest.getInstance("SHA-1").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }

    /** Reader texts and transcripts: local only, never synced */
    fun saveText(id: String, kind: String, text: String) {
        writeFile("texts/$kind-${hash(id)}.txt", text)
        if (kind == "transcript") runCatching {
            // remember which videos have a transcript, for the search across all of them
            val index = readFile("texts/transcripts.json")?.let { JSONObject(it) } ?: JSONObject()
            val item = progress.item(id)
            val f = feedItem(id)
            index.put(id, JSONObject().put("title", item?.title ?: f?.title ?: id).put("source", item?.source ?: f?.sourceName ?: ""))
            writeFile("texts/transcripts.json", index.toString())
        }
    }

    data class TranscriptHit(val id: String, val title: String, val source: String, val start: Double, val text: String)

    /** Search every transcript on this phone; each hit jumps to its second in the video */
    fun searchTranscripts(query: String, limit: Int = 60): List<TranscriptHit> {
        val q = query.trim().lowercase()
        if (q.length < 3) return emptyList()
        val index = readFile("texts/transcripts.json")?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return emptyList()
        val hits = mutableListOf<TranscriptHit>()
        for (id in index.keys()) {
            val meta = index.optJSONObject(id) ?: continue
            val lines = loadText(id, "transcript")?.let { Transcript.fromJson(it) } ?: continue
            for ((i, l) in lines.withIndex()) if (l.text.lowercase().contains(q)) {
                // a little context: the line before and after
                val text = listOfNotNull(lines.getOrNull(i - 1)?.text, l.text, lines.getOrNull(i + 1)?.text).joinToString(" ")
                hits += TranscriptHit(id, meta.optString("title"), meta.optString("source"), l.start, text)
                if (hits.size >= limit) return hits
            }
        }
        return hits
    }
    fun loadText(id: String, kind: String): String? = readFile("texts/$kind-${hash(id)}.txt")

    // MARK: connection

    suspend fun connect(code: String): String? {
        val parsed = ConnectCode.parse(code) ?: return "Das sieht nicht wie ein Code aus Schicht Habits aus."
        val c = FirestoreClient(parsed.first, parsed.second) { prefs.edit().putString("refreshToken", it).apply() }
        return try {
            c.signIn()
            prefs.edit().putString("refreshToken", parsed.first).putString("uid", c.uid).apply()
            client = c
            connected = true
            sync()
            null
        } catch (e: Exception) { e.message ?: "Unbekannter Fehler" }
    }

    fun disconnect() {
        prefs.edit().remove("refreshToken").remove("uid").apply()
        client = null
        connected = false
        syncState = "Nicht verbunden"
    }

    // MARK: sync (users/{uid}/tracker/smartaf, field "data" – the same JSON as the Mac app)

    fun syncSoon() { scope.launch { sync() } }

    suspend fun sync() {
        val c = client ?: return
        syncLock.withLock {
            syncState = "Synchronisiere …"
            try {
                c.get("tracker/state", listOf("settings.dayStart"))?.optJSONObject("settings")?.let { s ->
                    if (s.has("dayStart")) { dayStart = s.optInt("dayStart", 4); prefs.edit().putInt("dayStart", dayStart).apply() }
                }
                val doc = c.get("tracker/smartaf")
                val remoteText = doc?.optString("data")?.ifEmpty { null }
                // small documents (SyncShards): items and highlights, also those dropped from the big block
                val shards = c.list(SyncShards.COLLECTION, listOf("data"))
                    .filter { SyncShards.isShard(it.optString("id")) }
                    .associate { it.optString("id") to it.optString("data") }
                val remote = SyncShards.apply(shards, Progress.parse(remoteText))
                val local = progress
                val merged = Progress.merged(local, remote)
                merged.expireNews(today)
                val now = System.currentTimeMillis()
                c.setAll(SyncShards.changes(merged, shards).mapKeys { "${SyncShards.COLLECTION}/${it.key}" }
                    .mapValues { JSONObject().put("data", it.value).put("updatedAt", now).put("app", "SmartAF Android") })
                val mergedCanon = Progress.canonical(merged.json)
                if (mergedCanon != Progress.canonical(local.json)) {
                    progress = merged
                    saveProgress()
                    version++
                }
                val remoteCanon = remoteText?.let { runCatching { Progress.canonical(JSONObject(it)) }.getOrNull() }
                if (remoteCanon != mergedCanon || dirty) {
                    c.update("tracker/smartaf", JSONObject().put("data", merged.json.toString()).put("app", "SmartAF Android"))
                }
                setDirty(false)
                runCatching { countCards(c) }
                syncState = "Synchronisiert " + java.text.SimpleDateFormat("HH:mm", java.util.Locale.GERMANY).format(System.currentTimeMillis())
            } catch (e: Exception) {
                syncState = if (e is FirestoreException && e.code == 0) e.message ?: "Fehler" else "Offline – wird später übertragen"
                if (e is FirestoreException && (e.code == 400 || e.code == 401)) syncState = e.message ?: "Anmeldung abgelaufen"
            }
        }
    }

    /** Same rule as the Mac (SRS.buildQueue): due reviews plus new cards up to 10 a day */
    private suspend fun countCards(c: FirestoreClient) {
        val day = today
        val cards = c.list("cards", listOf("created", "review"))
        var reviews = 0; var fresh = 0; var introduced = 0
        for (card in cards) {
            val r = card.optJSONObject("review")
            val isNew = (r?.optInt("count", 0) ?: 0) == 0
            val due = r?.optString("due")?.ifEmpty { null } ?: DayKey.addDays(card.optString("created").ifEmpty { "2000-01-01" }, 1)
            if (r?.optString("first") == day) introduced++
            if (due <= day) { if (isNew) fresh++ else reviews++ }
        }
        val n = reviews + minOf(fresh, maxOf(0, 10 - introduced))
        dueCards = n
        prefs.edit().putInt("dueCards", n).putString("dueCardsDay", day).apply()
    }

    fun setTheme(mode: String) { themeMode = mode; prefs.edit().putString("themeMode", mode).apply() }

    /** Today's picks stay the same all day (a small list of feed items per key, e.g. "today" or "news") */
    fun dayList(key: String): List<FeedItem>? {
        val raw = prefs.getString("plan-$key", null) ?: return null
        return runCatching {
            val j = JSONObject(raw)
            if (j.optString("day") != today) return null
            val a = j.getJSONArray("items")
            (0 until a.length()).map { FeedItem.from(a.getJSONObject(it)) }
        }.getOrNull()
    }

    fun saveDayList(key: String, items: List<FeedItem>) {
        prefs.edit().putString("plan-$key", JSONObject().put("day", today).put("items", JSONArray(items.map { it.toJson() })).toString()).apply()
    }

    private val pageImages = java.util.concurrent.ConcurrentHashMap<String, String>()

    /** Photo for a news item: the feed's own image, else the page's og:image (fetched once, kept in memory) */
    suspend fun pageImage(link: String): String? {
        pageImages[link]?.let { return it.ifEmpty { null } }
        if (!link.startsWith("http")) return null
        val found = try { withContext(Dispatchers.IO) {
            val html = Net.get(link, 8000)?.take(200_000) ?: return@withContext null
            listOf("<meta[^>]+property=[\"']og:image[\"'][^>]+content=[\"']([^\"']+)", "<meta[^>]+content=[\"']([^\"']+)[\"'][^>]+property=[\"']og:image",
                "<meta[^>]+name=[\"']twitter:image[\"'][^>]+content=[\"']([^\"']+)")
                .firstNotNullOfOrNull { Regex(it, RegexOption.IGNORE_CASE).find(html)?.groupValues?.get(1) }
                ?.replace("&amp;", "&")?.let { if (it.startsWith("//")) "https:$it" else if (it.startsWith("/")) java.net.URL(java.net.URL(link), it).toString() else it }
        } } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { null }
            ?.takeIf { it.startsWith("http") }
        pageImages[link] = found ?: ""
        return found
    }

    fun seen(id: String) = progress.json.optJSONObject("seen")?.has(id) == true

    private fun setDirty(d: Boolean) { dirty = d; prefs.edit().putBoolean("dirty", d).apply() }

    private fun saveProgress() = writeFile("progress.json", progress.json.toString())

    /** Every change: save, redraw, send to Firestore a moment later (several quick changes go together) */
    fun change(block: (Progress) -> Unit) {
        block(progress)
        saveProgress()
        setDirty(true)
        version++
        pushJob?.cancel()
        pushJob = scope.launch { delay(2500); sync() }
    }

    // MARK: Schicht Habits inbox (becomes a card in the next inbox round there)

    suspend fun saveToInbox(text: String, url: String, isVideo: Boolean): Boolean {
        val c = client ?: return false
        val id = java.util.UUID.randomUUID().toString().replace("-", "").take(8)
        return try {
            c.set("inbox/$id", JSONObject().put("id", id).put("text", text).put("url", url).put("source", if (isVideo) "yt" else "other")
                .put("created", today).put("createdAt", System.currentTimeMillis()))
            true
        } catch (_: Exception) { false }
    }

    // MARK: feeds

    fun entries() = Catalog.entries(progress)

    fun enabledSources() = entries().filter { it.enabled }

    fun topicOf(f: FeedItem): String? = if (f.sourceID == "edition") "news" else f.sourceID?.let { sid -> entries().firstOrNull { it.source.id == sid }?.topicId }

    /** A story counts as read on every device once it or any outlet's article was marked "Gelesen" (the Mac picks its own lead article) */
    fun storyHandled(id: String): Boolean {
        if (progress.status(id) != ItemStatus.NEW) return true
        return editionMeta[id]?.outlets?.any { progress.status(it.url) == ItemStatus.DONE } == true
    }

    /** "Gelesen" for a news story: also for every outlet's article, so the Mac hides the story too */
    fun markNewsRead(item: LearnItem) = change { p ->
        p.markRead(item, today)
        for (o in editionMeta[item.id]?.outlets ?: emptyList()) {
            if (o.url == item.id || o.url.isEmpty() || p.status(o.url) == ItemStatus.DONE) continue
            p.markRead(LearnItem(o.url, o.title, o.name, "feed", "article", o.url, null, "news", ItemStatus.NEW, today, 0.0, o.paid, 0.0), today)
        }
    }

    fun learnItem(f: FeedItem): LearnItem = progress.item(f.id) ?: LearnItem.from(f, topicOf(f), today)

    /** Everything loaded from switched-on sources, newest first */
    fun pool(): List<FeedItem> {
        val on = enabledSources().map { it.source.id }.toSet()
        return feeds.filterKeys { it in on }.values.flatten().distinctBy { it.id }.sortedByDescending { it.published ?: 0L }
    }

    /** Sources whose topic is "Nachrichten" (built-in or moved there) */
    fun newsSourceIDs(): Set<String> = enabledSources().filter { it.topicId == "news" }.map { it.source.id }.toSet()

    /** News: from news sources, at most 3 days old, not triaged yet (older ones disappear silently) */
    fun newsItems(): List<FeedItem> {
        if (editionFresh()) return edition.filter { !storyHandled(it.id) }
        val ids = newsSourceIDs()
        // news stay visible for 48 hours, like the Redaktion's edition
        val cutoff = System.currentTimeMillis() - 2L * 86_400_000
        return feeds.filterKeys { it in ids }.values.flatten().distinctBy { it.id }
            .filter { (it.published ?: System.currentTimeMillis()) >= cutoff && progress.status(it.id) == ItemStatus.NEW }
            .sortedByDescending { it.published ?: 0L }
    }

    /** Business news feeds of "Börse & Wirtschaft": read ("Gelesen"), shown on their own page, not in Heute */
    fun marketNewsSourceIDs(): Set<String> = enabledSources().filter { it.topicId == Markets.TOPIC && it.source.kind == "feed" }.map { it.source.id }.toSet()

    fun isNewsLike(item: LearnItem): Boolean = item.topicId == "news" ||
        AppModel.feedItem(item.id)?.sourceID.let { it != null && (it in newsSourceIDs() || it in marketNewsSourceIDs()) }

    /** A reading of the learning path as an item (same id as on the Mac) */
    fun readingItem(r: Markets.Reading): LearnItem = progress.item(r.id) ?: LearnItem(r.id, r.title, r.source,
        if (r.isVideo) "youtube" else if (r.isWikipedia) "wikipedia" else "feed", if (r.isVideo) "video" else if (r.isWikipedia) "wiki" else "article", r.url, r.minutes, Markets.TOPIC,
        ItemStatus.NEW, today, 0.0, false, 0.0)

    fun termItem(t: Markets.Term): LearnItem {
        val url = t.lookupURL
        val wiki = url == t.wikiURL
        return progress.item("lp:$url") ?: LearnItem("lp:$url", if (wiki) t.wiki else t.name, t.lookupSource, if (wiki) "wikipedia" else "feed",
            if (wiki) "wiki" else "article", url, null, Markets.TOPIC, ItemStatus.NEW, today, 0.0, false, 0.0)
    }

    fun isReadingDone(id: String) = progress.status(id) == ItemStatus.DONE

    /** Newest business news (3 days), one per title */
    fun marketNews(limit: Int = 18): List<FeedItem> {
        val ids = marketNewsSourceIDs()
        val cutoff = System.currentTimeMillis() - 3L * 86_400_000
        val seen = mutableSetOf<String>()
        return feeds.filterKeys { it in ids }.values.flatten().distinctBy { it.id }
            .filter { (it.published ?: 0L) >= cutoff && progress.status(it.id).let { s -> s != ItemStatus.DROPPED && s != ItemStatus.ARCHIVED } }
            .sortedByDescending { it.published ?: 0L }
            .filter { seen.add(Contrast.keywords(Markets.cleanTitle(it.title)).sorted().joinToString(" ")) }
            .take(limit)
    }

    /** Newest videos and podcasts of the topic */
    fun marketMedia(limit: Int = 4): List<FeedItem> {
        val ids = enabledSources().filter { it.topicId == Markets.TOPIC && it.source.kind != "feed" }.map { it.source.id }.toSet()
        return feeds.filterKeys { it in ids }.values.flatten().distinctBy { it.id }
            .filter { progress.status(it.id) == ItemStatus.NEW }
            .sortedByDescending { it.published ?: 0L }.take(limit)
    }

    /** Inbox: new, not yet triaged items from your other sources (last 3 weeks), by signal (your stars) then newest */
    fun inboxItems(): List<FeedItem> {
        val news = newsSourceIDs() + marketNewsSourceIDs()
        val on = enabledSources().map { it.source.id }.toSet() - news
        val cutoff = System.currentTimeMillis() - 21L * 86_400_000
        val avg = progress.sourceAverages()
        return feeds.filterKeys { it in on }.values.flatten().distinctBy { it.id }
            .filter { (it.published ?: System.currentTimeMillis()) >= cutoff && progress.status(it.id) == ItemStatus.NEW }
            .sortedWith(compareByDescending<FeedItem> { avg[it.sourceName] ?: 2.5 }.thenByDescending { it.published ?: 0L })
    }

    fun signal(f: FeedItem): Double? = progress.sourceAverages()[f.sourceName]

    /** Trust score 1–5 for an item (outlet base + item signals + your stars for the source) */
    fun trust(source: String, title: String, link: String, summary: String = "", outlets: Int? = null): Trust.Result {
        val mine = progress.sourceRating(source)
        return Trust.compute(source, title, link, summary, outlets, null, mine?.first, mine?.second ?: 0)
    }

    fun feedItem(id: String): FeedItem? = feeds.values.asSequence().flatten().firstOrNull { it.id == id }

    // MARK: Redaktion (news edition built in the cloud, docs/redaktion.md)

    /** The edition counts while it is at most 6 hours old; otherwise the phone loads the news feeds itself as before */
    fun editionFresh() = edition.isNotEmpty() && System.currentTimeMillis() - editionUpdated < 6 * 3_600_000L

    /** Outlets reporting a story, when the edition knows it */
    fun outletCount(id: String): Int? = if (editionFresh()) editionCounts[id] else null

    /** What the Redaktion knows about a story (null without a fresh edition) */
    fun story(id: String): EditionStory? = if (editionFresh()) editionMeta[id] else null

    private suspend fun loadEdition() {
        val c = client ?: return
        try {
            val doc = c.get("tracker/news", listOf("data")) ?: return
            val data = doc.optString("data").ifEmpty { return }
            withContext(Dispatchers.Default) { applyEdition(data) }
            withContext(Dispatchers.IO) { writeFile("edition.json", data) }
        } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { }
    }

    private fun applyEdition(json: String) {
        val j = JSONObject(json)
        val iso = java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", java.util.Locale.US).apply { timeZone = java.util.TimeZone.getTimeZone("UTC") }
        fun time(s: String?) = s?.takeIf { it.isNotEmpty() }?.let { runCatching { iso.parse(it)?.time }.getOrNull() }
        val stories = j.optJSONArray("stories") ?: JSONArray()
        val items = mutableListOf<FeedItem>()
        val counts = mutableMapOf<String, Int>()
        val meta = mutableMapOf<String, EditionStory>()
        fun strings(a: JSONArray?) = (0 until (a?.length() ?: 0)).mapNotNull { a?.optString(it)?.ifEmpty { null } }
        for (i in 0 until stories.length()) {
            val st = stories.optJSONObject(i) ?: continue
            val url = st.optString("url")
            if (url.isEmpty()) continue
            val country = st.optString("country")
            val firstOutlet = st.optJSONArray("outlets")?.optJSONObject(0)
            items += FeedItem(title = st.optString("title"), link = url, summary = st.optString("teaser"), published = time(st.optString("published")),
                imageURL = st.optString("image").ifEmpty { null }, sourceName = st.optString("source"), isVideo = false,
                paid = firstOutlet?.optBoolean("paid", false) ?: false, sourceID = "edition",
                language = if (country in setOf("AT", "DE", "CH")) "de" else "en")
            counts[url] = st.optInt("count", 1)
            val outlets = st.optJSONArray("outlets")
            meta[url] = EditionStory(
                regions = strings(st.optJSONArray("regions")),
                theme = st.optString("theme"),
                mediaCountry = st.optString("mediaCountry").ifEmpty { null } ?: Trust.outlet(st.optString("source"))?.country?.uppercase()?.takeIf { it.length == 2 } ?: de.bennimlr.smartaf.ui.Kontrast.country(st.optString("source")),
                relevant = st.optBoolean("relevant", false),
                celebrity = st.optBoolean("celebrity", false),
                lowValue = st.optBoolean("lowValue", false),
                breaking = st.optBoolean("breaking", false),
                count = st.optInt("count", 1),
                outlets = (0 until (outlets?.length() ?: 0)).mapNotNull { k ->
                    outlets?.optJSONObject(k)?.let { o ->
                        EditionOutlet(o.optString("name"), o.optString("title"), o.optString("url"),
                            if (o.has("trust") && !o.isNull("trust")) o.optDouble("trust") else null,
                            o.optString("leaning").ifEmpty { null }, o.optBoolean("paid", false))
                    }
                },
            )
        }
        editionCounts = counts
        editionMeta = meta
        edition = items
        editionUpdated = time(j.optString("updated")) ?: 0L
    }

    fun refreshFeedsIfOld() { if (System.currentTimeMillis() - lastFetch > 30 * 60_000) refreshFeeds() }

    fun refreshFeeds() {
        if (fetching) return
        fetching = true
        scope.launch {
            loadEdition()
            val news = if (editionFresh()) newsSourceIDs() else emptySet()
            val sources = enabledSources().map { it.source }.filter { it.id !in news }
            val sem = Semaphore(8)
            val results = withContext(Dispatchers.IO) {
                sources.map { s -> async { sem.withPermit { s.id to runCatching { fetch(s) }.getOrNull() } } }.awaitAll()
            }
            val next = feeds.toMutableMap()
            for ((id, list) in results) if (!list.isNullOrEmpty()) next[id] = list
            feeds = next
            lastFetch = System.currentTimeMillis()
            prefs.edit().putLong("lastFetch", lastFetch).apply()
            fetching = false
            withContext(Dispatchers.IO) {
                val j = JSONObject()
                for ((k, v) in next) j.put(k, JSONArray(v.map { it.toJson() }))
                writeFile("feeds.json", j.toString())
                val ch = JSONObject(); for ((k, v) in channelIDs) ch.put(k, v)
                writeFile("channels.json", ch.toString())
            }
        }
    }

    private fun fetch(s: ContentSource): List<FeedItem>? {
        val url = when (s.kind) {
            "youtube" -> {
                val id = if (s.value.startsWith("UC") && s.value.length == 24) s.value
                         else channelIDs[s.value] ?: Net.get("https://www.youtube.com/@${s.value}")?.let { YouTube.channelID(it) }?.also { channelIDs[s.value] = it }
                id?.let { YouTube.feedURL(it) } ?: return null
            }
            else -> s.value
        }
        val xml = Net.get(url) ?: return null
        return FeedParser.parse(xml, s)
    }

    /** Checks a new source and finds its name. Input: feed URL, @handle or YouTube channel URL. */
    suspend fun probeSource(raw: String, podcast: Boolean): Pair<ContentSource?, String?> = withContext(Dispatchers.IO) {
        val s = raw.trim()
        if (s.isEmpty()) return@withContext null to "Bitte einen Link oder @Kanal eingeben."
        val handle = when {
            s.startsWith("@") && !s.contains(" ") -> s.drop(1)
            s.contains("youtube.com/@") -> s.substringAfter("youtube.com/@").substringBefore("/").substringBefore("?")
            else -> null
        }
        val channel = Regex("youtube\\.com/channel/(UC[0-9A-Za-z_-]{22})").find(s)?.groupValues?.get(1)
        if (handle != null || channel != null) {
            val id = channel ?: Net.get("https://www.youtube.com/@$handle")?.let { YouTube.channelID(it) }
                ?: return@withContext null to "Diesen YouTube-Kanal habe ich nicht gefunden."
            val xml = Net.get(YouTube.feedURL(id)) ?: return@withContext null to "Der Kanal lädt gerade nicht."
            val name = FeedParser.feedTitle(xml) ?: handle ?: id
            handle?.let { channelIDs[it] = id }
            return@withContext ContentSource("youtube", handle ?: id, name, "en", false, false) to null
        }
        val url = if (s.contains("://")) s else "https://$s"
        val xml = Net.get(url) ?: return@withContext null to "Unter dieser Adresse lädt nichts."
        val probe = ContentSource(if (podcast) "podcast" else "feed", url, url, "en", false, false)
        val items = FeedParser.parse(xml, probe)
        if (items.isEmpty()) return@withContext null to "Das ist kein RSS- oder Atom-Feed (oder er ist leer)."
        val isPod = podcast || items.count { it.isPodcast } * 2 > items.size
        val lang = Regex("<language>\\s*([a-zA-Z]{2})").find(xml)?.groupValues?.get(1)?.lowercase() ?: "en"
        ContentSource(if (isPod) "podcast" else "feed", url, FeedParser.feedTitle(xml) ?: url, lang, false, false) to null
    }

    // MARK: shared links ("Teilen → SmartAF" puts them on "Später")

    fun addShared(text: String) {
        val url = Regex("https?://\\S+").find(text)?.value ?: return
        val isVideo = YouTube.videoID(url) != null
        val title = text.replace(url, "").trim().ifEmpty { url.substringAfter("://").substringBefore("/") }
        val item = feedItem(url)?.let { learnItem(it) } ?: LearnItem(url, title, if (isVideo) "YouTube" else url.substringAfter("://").substringBefore("/").removePrefix("www."),
            if (isVideo) "youtube" else "feed", if (isVideo) "video" else "article", url, null, null, ItemStatus.NEW, today, 0.0, false, 0.0)
        change { it.setStatus(item, ItemStatus.QUEUED, today) }
    }
}
