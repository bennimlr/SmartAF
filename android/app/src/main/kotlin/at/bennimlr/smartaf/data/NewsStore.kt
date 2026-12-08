package at.bennimlr.smartaf.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.core.Article
import at.bennimlr.smartaf.core.Catalog
import at.bennimlr.smartaf.core.Clusterer
import at.bennimlr.smartaf.core.Country
import at.bennimlr.smartaf.core.Desk
import at.bennimlr.smartaf.core.Feed
import at.bennimlr.smartaf.core.Geo
import at.bennimlr.smartaf.core.NewsFilter
import at.bennimlr.smartaf.core.Outlet
import at.bennimlr.smartaf.core.Story
import at.bennimlr.smartaf.core.StoryInfo
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Hält alle Meldungen. Zeigt beim Start sofort den gespeicherten Stand und lädt im Hintergrund nach. */
class NewsStore(
    private val catalog: Catalog,
    private val cache: ArticleCache,
    private val sources: SourceSettings,
    private val scope: CoroutineScope,
    private val loader: FeedLoader = FeedLoader(),
) {
    enum class Phase { IDLE, LOADING, FAILED }

    var stories by mutableStateOf<List<Story>>(emptyList()); private set
    /** Länder je Meldung (für Filter) */
    var info by mutableStateOf<Map<String, StoryInfo>>(emptyMap()); private set
    var articleCount by mutableStateOf(0); private set
    var updated by mutableStateOf<Long?>(null); private set
    var phase by mutableStateOf(Phase.IDLE); private set
    var failedFeeds by mutableStateOf<List<String>>(emptyList()); private set

    private var articles: List<Article> = emptyList()
    private var started = false
    private var reload: Job? = null

    /** Zusätzliche Feeds aus Lernpaketen */
    var extraFeeds: () -> List<Feed> = { emptyList() }
    /** Wird nach jedem Zusammenstellen aufgerufen (Story-Verlauf, Lesestatistik …) */
    var onStories: (List<Story>) -> Unit = {}

    /** Alle Feeds: feste Liste plus Pakete (ohne doppelte Adressen) */
    val allFeeds: List<Feed>
        get() {
            val known = catalog.feeds.map { it.url }.toSet()
            return catalog.feeds + extraFeeds().filter { it.url !in known }.distinctBy { it.url }
        }

    /** Feeds der eingeschalteten Medien */
    val activeFeeds: List<Feed> get() = allFeeds.filter { sources.selection.shows(it.outlet, catalog) }

    fun outletName(id: String): String = catalog.outlet(id)?.name ?: "Weitere Quelle"

    /** Einmal beim Start aufrufen. Lädt danach alle 10 Minuten nach, solange die App läuft. */
    fun start() {
        if (started) return
        started = true
        scope.launch {
            withContext(Dispatchers.IO) { cache.read() }?.let { apply(it.articles, it.saved) }
            refresh()
            while (isActive) {
                delay(10 * 60 * 1000L)
                refresh()
            }
        }
    }

    /** Nach einer Änderung in der Quellenauswahl: sofort neu zusammenstellen, dann neu eingeschaltete Medien laden */
    fun sourcesChanged() {
        scope.launch { apply(articles, updated ?: System.currentTimeMillis()) }
        reload?.cancel()
        reload = scope.launch {
            delay(2000)
            refresh()
        }
    }

    suspend fun refresh() {
        if (phase == Phase.LOADING) return
        phase = Phase.LOADING
        val result = loader.load(activeFeeds)
        failedFeeds = result.failed.sorted()
        if (result.articles.isEmpty()) {
            phase = Phase.FAILED
            return
        }
        // Meldungen aus Feeds, die diesmal nicht geantwortet haben, aus dem alten Stand behalten
        val failed = result.failed.toSet()
        val merged = result.articles + articles.filter { it.feedId in failed }
        apply(merged, System.currentTimeMillis())
        withContext(Dispatchers.IO) { cache.write(merged) }
        phase = Phase.IDLE
    }

    fun refreshNow() { scope.launch { refresh() } }

    private suspend fun apply(list: List<Article>, saved: Long) {
        val sel = sources.selection
        val shown = list.filter { sel.shows(it.outletId, catalog) }
        val (s, i) = withContext(Dispatchers.Default) {
            val s = Clusterer.stories(shown) { catalog.outlet(it)?.trust ?: 0 }
            s to s.associate { it.id to Desk.info(it, catalog) }
        }
        articles = list
        articleCount = shown.size
        stories = s
        info = i
        updated = saved
        onStories(s)
    }

    fun story(id: String): Story? = stories.firstOrNull { it.id == id }

    /** Ausgeblendete Meldungen (kommt mit der Bibliothek dazu) */
    var isHidden: (Story) -> Boolean = { false }

    val visible: List<Story> get() = stories.filterNot(isHidden)

    fun filtered(filter: NewsFilter): List<Story> {
        if (filter.isEmpty) return visible
        return visible.filter { Desk.matches(it, info[it.id], filter) }.map { Desk.leading(it, filter.outlet) }
    }

    /** Top-Meldungen der letzten 24 Stunden, nach Wichtigkeit */
    fun top(filter: NewsFilter = NewsFilter(), limit: Int = 7, now: Long = System.currentTimeMillis()): List<Story> =
        filtered(filter).filter { now - it.latest < 24 * 3_600_000L }
            .sortedByDescending { Desk.score(it, now) }.take(limit)

    fun breaking(now: Long = System.currentTimeMillis()): List<Story> =
        visible.filter { Desk.isBreaking(it, now) }.sortedByDescending { it.first }

    /** Medien, die gerade in den Meldungen vorkommen, mit Anzahl (häufigste zuerst) */
    fun availableOutlets(): List<Pair<Outlet, Int>> {
        val count = HashMap<String, Int>()
        for (s in visible) for (o in s.outletIds) count[o] = (count[o] ?: 0) + 1
        return count.mapNotNull { (id, n) -> catalog.outlet(id)?.let { it to n } }
            .sortedWith(compareBy({ -it.second }, { it.first.name }))
    }

    /** Länder, zu denen es gerade Meldungen gibt, häufigste zuerst */
    fun availableCountries(): List<Country> {
        val count = HashMap<String, Int>()
        for (i in info.values) for (c in i.countries) count[c] = (count[c] ?: 0) + 1
        return count.entries.sortedByDescending { it.value }.mapNotNull { Geo.byId[it.key] }
    }
}
