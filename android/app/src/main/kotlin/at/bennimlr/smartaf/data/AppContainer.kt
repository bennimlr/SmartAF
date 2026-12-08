package at.bennimlr.smartaf.data

import android.content.Context
import at.bennimlr.smartaf.core.Catalog
import at.bennimlr.smartaf.core.LearningCatalog
import at.bennimlr.smartaf.core.LookupSite
import at.bennimlr.smartaf.core.SharedData
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

/** Hält alles, was die App einmal braucht: Quellenliste aus data/, Einstellungen, Meldungen. */
class AppContainer(val context: Context) {
    /** Liest eine Datei aus dem gemeinsamen Ordner data/ (in der App als Assets eingebaut). */
    fun readData(name: String): String = context.assets.open(name).bufferedReader().use { it.readText() }

    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    init {
        // Wortlisten (Länder, Begriffe, Stoppwörter), gemeinsam mit der Mac-App
        SharedData.load(::readData)
    }

    val catalog: Catalog by lazy { Catalog.load(::readData) }
    /** Britannica und bpb zum Nachschlagen */
    val lookup: List<LookupSite> get() = learning.lookup
    /** Lernkatalog: 12 Kategorien, Lernquellen, Kalenderblatt-Feeds */
    val learning: LearningCatalog by lazy { runCatching { LearningCatalog.load(readData("learning.json")) }.getOrDefault(LearningCatalog()) }
    val learn by lazy { LearnStore(learning, scope) }
    /** Persönlichkeiten (Wikidata) */
    val people by lazy {
        PeopleStore(context, runCatching { at.bennimlr.smartaf.core.People.loadFile(readData("persoenlichkeiten.json")) }.getOrDefault(at.bennimlr.smartaf.core.People.File()), scope)
    }
    val prefs = Prefs(context)
    val sources = SourceSettings(prefs)
    val webPrefs = WebPrefs(prefs)
    val archive = ArchiveStore(context, scope)
    val pageImages = PageImages(scope)
    val library by lazy { LibraryStore(context, scope) }
    /** Eingefügte Lernpakete; ihre Feeds kommen in die News */
    val packs by lazy { PackStore(context, prefs) }
    /** Prompt-Vorlage für Claude (data/paket-prompt.txt) */
    val packPrompt: String by lazy { runCatching { readData("paket-prompt.txt") }.getOrDefault("") }
    /** Konfliktlage (CFR Global Conflict Tracker, Stand in der Datei) */
    val conflicts: at.bennimlr.smartaf.core.ConflictFile by lazy {
        runCatching { at.bennimlr.smartaf.core.ConflictFile.load(readData("conflicts.json")) }.getOrDefault(at.bennimlr.smartaf.core.ConflictFile())
    }
    /** Marktkacheln im Monitor */
    val markets by lazy {
        MarketStore(runCatching { at.bennimlr.smartaf.core.Markets.load(readData("markets.json")) }.getOrDefault(at.bennimlr.smartaf.core.Markets.Config()), scope)
    }
    val news: NewsStore by lazy {
        NewsStore(catalog, ArticleCache(context), sources, scope).also { n ->
            n.extraFeeds = { packs.newsFeeds }
            packs.onChange = { n.sourcesChanged() }
            sources.onChange = { n.sourcesChanged() }
            n.onStories = { archive.record(it) }
            n.isHidden = { library.isHidden(it) }
        }
    }
}
