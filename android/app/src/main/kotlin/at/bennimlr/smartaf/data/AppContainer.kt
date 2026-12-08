package at.bennimlr.smartaf.data

import android.content.Context
import at.bennimlr.smartaf.core.Catalog

/** Hält alles, was die App einmal braucht: Quellenliste aus data/, Einstellungen. */
class AppContainer(val context: Context) {
    /** Liest eine Datei aus dem gemeinsamen Ordner data/ (in der App als Assets eingebaut). */
    fun readData(name: String): String = context.assets.open(name).bufferedReader().use { it.readText() }

    val catalog: Catalog by lazy { Catalog.load(::readData) }
    val prefs = Prefs(context)
    val sources = SourceSettings(prefs)
}
