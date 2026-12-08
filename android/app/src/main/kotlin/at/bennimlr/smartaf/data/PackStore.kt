package at.bennimlr.smartaf.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.core.Feed
import at.bennimlr.smartaf.core.Pack
import at.bennimlr.smartaf.core.PackProgress
import java.io.File

/** Eingefügte Lernpakete: JSON-Dateien im App-Ordner (pakete/), dazu erledigte Quellen. */
class PackStore(context: Context, private val prefs: Prefs) {
    private val dir = File(context.filesDir, "pakete").apply { mkdirs() }

    var packs by mutableStateOf<List<Pack>>(emptyList()); private set
    var done by mutableStateOf(prefs.stringSet("packDone")); private set

    /** Nach dem Hinzufügen oder Entfernen (News laden die Paket-Feeds neu) */
    var onChange: () -> Unit = {}

    init { reload() }

    private fun reload() {
        packs = (dir.listFiles() ?: emptyArray()).filter { it.extension == "json" }
            .mapNotNull { f -> runCatching { Pack.parse(f.readText()) }.getOrNull() }
            .sortedBy { it.title.lowercase() }
    }

    /** Fügt ein Paket hinzu oder ersetzt eines mit derselben ID. Wirft [Pack.ParseError] mit verständlicher Meldung. */
    fun add(text: String): Pack {
        val p = Pack.parse(text)
        File(dir, Pack.fileName(p.id)).writeText(Pack.pretty.encodeToString(Pack.serializer(), p))
        reload()
        onChange()
        return p
    }

    fun remove(p: Pack) {
        File(dir, Pack.fileName(p.id)).delete()
        reload()
        onChange()
    }

    fun pack(id: String): Pack? = packs.firstOrNull { it.id == id }

    val newsFeeds: List<Feed> get() = packs.flatMap { it.newsFeeds }

    fun isDone(key: String) = key in done

    fun toggleDone(key: String) {
        done = if (key in done) done - key else done + key
        prefs.putStringSet("packDone", done)
    }

    fun progress(p: Pack): Pair<Int, Int> = PackProgress.progress(p, done)
}
