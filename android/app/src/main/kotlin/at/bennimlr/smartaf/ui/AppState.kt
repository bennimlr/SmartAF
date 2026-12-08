package at.bennimlr.smartaf.ui

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AutoStories
import androidx.compose.material.icons.outlined.Language
import androidx.compose.material.icons.outlined.Newspaper
import androidx.compose.material.icons.outlined.School
import androidx.compose.material.icons.outlined.WbSunny
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.vector.ImageVector
import at.bennimlr.smartaf.core.ReaderKind
import at.bennimlr.smartaf.data.AppContainer

/** Die fünf Bereiche in der Leiste unten (wie die Tabs der Mac-App). */
enum class Tab(val title: String, val icon: ImageVector) {
    HEUTE("Heute", Icons.Outlined.WbSunny),
    NEWS("News", Icons.Outlined.Newspaper),
    LERNEN("Lernen", Icons.Outlined.School),
    MONITOR("Monitor", Icons.Outlined.Language),
    BIBLIOTHEK("Bibliothek", Icons.Outlined.AutoStories);
}

/** Eine Seite, die über dem Tab liegt (Einstellungen, Meldung, Lesemodus …). Zurück schließt die oberste. */
sealed interface Page {
    /** Ob die Leiste unten sichtbar bleibt (beim Lesen nicht) */
    val showsTabs: Boolean get() = true

    data object Settings : Page

    /** Eine Meldung; [article] = gewählter Bericht (Zeitung), sonst der führende */
    data class Story(val id: String, val article: String? = null) : Page

    /** Persönlichkeiten: aktuell im Amt und Geschichte */
    data object People : Page

    /** Ein eingefügtes Lernpaket */
    data class PackPage(val id: String) : Page

    /** Lernpaket einfügen (Prompt kopieren, Antwort einfügen, prüfen) */
    data object PastePack : Page

    /** Eine Lernkategorie mit ihren Quellen */
    data class Category(val id: String) : Page

    /** Etwas zum Lesen, Ansehen oder Anhören in der App. [transcript] = mitgeliefertes Podcast-Transkript */
    data class Reader(
        val url: String,
        val title: String = "",
        val source: String? = null,
        val kind: ReaderKind = ReaderKind.guess(url),
        val transcript: String? = null,
    ) : Page {
        override val showsTabs: Boolean get() = false
    }
}

/** Etwas, das zu einer offenen Seite gehört und beim Schließen aufgeräumt wird (Webansicht, Player). */
fun interface Retained {
    fun close()
}

/** Wo man in der App gerade ist. Der Tab bleibt nach einem Neustart erhalten. */
class AppState(private val container: AppContainer) {
    var tab by mutableStateOf(Tab.entries.firstOrNull { it.name == container.prefs.string("tab") } ?: Tab.HEUTE)
        private set

    /** Geöffnete Seiten über dem Tab, oberste zuletzt */
    val pages = mutableStateListOf<Page>()

    /** Webansichten und Player der offenen Seiten: bleiben erhalten, solange die Seite im Stapel liegt */
    val retained = HashMap<Page, Retained>()

    @Suppress("UNCHECKED_CAST")
    fun <T : Retained> keep(page: Page, make: () -> T): T = (retained[page] as? T) ?: make().also { retained[page] = it }

    private fun release(p: Page) {
        if (p !in pages) retained.remove(p)?.close()
    }

    fun select(t: Tab) {
        tab = t
        val old = pages.toList()
        pages.clear()
        old.forEach(::release)
        container.prefs.putString("tab", t.name)
    }

    fun open(p: Page) { pages.add(p) }

    /** Ersetzt die oberste Seite (z. B. anderen Bericht derselben Meldung wählen) */
    fun replaceTop(p: Page) {
        if (pages.isEmpty()) { pages.add(p); return }
        val old = pages[pages.lastIndex]
        pages[pages.lastIndex] = p
        release(old)
    }

    /** Einen Schritt zurück. Gibt false zurück, wenn nichts mehr offen ist (dann schließt Android die App). */
    fun back(): Boolean {
        if (pages.isEmpty()) return false
        release(pages.removeAt(pages.lastIndex))
        return true
    }
}
