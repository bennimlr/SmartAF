package at.bennimlr.smartaf.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.core.SourceSelection

/** Quellenauswahl aus den Einstellungen: welche Medien, nur gratis oder auch Premium. */
class SourceSettings(private val prefs: Prefs) {
    var selection by mutableStateOf(
        SourceSelection(
            disabled = prefs.stringSet("sources.disabled"),
            access = SourceSelection.AccessFilter.of(prefs.string("sources.access")),
        )
    )
        private set

    /** Wird nach jeder Änderung aufgerufen (die News stellen sich dann neu zusammen). */
    var onChange: () -> Unit = {}

    fun update(change: (SourceSelection) -> SourceSelection) {
        selection = change(selection)
        prefs.putStringSet("sources.disabled", selection.disabled)
        prefs.putString("sources.access", selection.access.id)
        onChange()
    }
}
