package at.bennimlr.smartaf.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.core.FavoriteSources
import at.bennimlr.smartaf.core.Glossary
import at.bennimlr.smartaf.core.HiddenStories
import at.bennimlr.smartaf.core.Highlight
import at.bennimlr.smartaf.core.Library
import at.bennimlr.smartaf.core.LibraryData
import at.bennimlr.smartaf.core.Note
import at.bennimlr.smartaf.core.NoteColor
import at.bennimlr.smartaf.core.ReadHistory
import at.bennimlr.smartaf.core.ReaderKind
import at.bennimlr.smartaf.core.Story
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer

/**
 * Bibliothek, Lesestatus, ausgeblendete Meldungen und Lieblingsquellen. Liegen als kleine JSON-Dateien im
 * App-Ordner (nur auf diesem Handy) und werden kurz nach jeder Änderung gespeichert.
 */
class LibraryStore(context: Context, private val scope: CoroutineScope) {
    private val libFile = JsonFile(context, "bibliothek.json", LibraryData.serializer())
    private val histFile = JsonFile(context, "gelesen.json", MapSerializer(String.serializer(), ReadHistory.Entry.serializer()))
    private val hiddenFile = JsonFile(context, "ausgeblendet.json", ListSerializer(HiddenStories.Entry.serializer()))
    private val favFile = JsonFile(context, "lieblingsquellen.json", ListSerializer(FavoriteSources.Source.serializer()))
    private val glossFile = JsonFile(context, "glossar.json", ListSerializer(Glossary.Term.serializer()))

    private val library = Library(libFile.read() ?: LibraryData())
    private val readHistory = ReadHistory(histFile.read() ?: emptyMap())
    private val hiddenStories = HiddenStories(hiddenFile.read() ?: emptyList()).also { it.prune(System.currentTimeMillis()) }
    private val favoriteSources = FavoriteSources(favFile.read() ?: emptyList())
    private val glossary = Glossary(glossFile.read() ?: emptyList())

    /** Für die Oberfläche: ändert sich bei jeder Änderung, damit neu gezeichnet wird */
    var data by mutableStateOf(library.data); private set
    var history by mutableStateOf(readHistory.entries); private set
    var hidden by mutableStateOf(hiddenStories.entries); private set
    var favorites by mutableStateOf(favoriteSources.sources); private set
    var terms by mutableStateOf(glossary.terms); private set

    private fun now() = System.currentTimeMillis()

    // Gespeichert

    fun isSaved(url: String): Boolean = data.saved.any { it.url == url }

    fun toggleSaved(url: String, title: String, source: String?, kind: ReaderKind): Boolean =
        library.toggleSaved(url, title, source, kind, now()).also { libChanged() }

    fun save(url: String, title: String, source: String?, kind: ReaderKind) { library.save(url, title, source, kind, now()); libChanged() }
    fun removeSaved(url: String) { library.removeSaved(url); libChanged() }

    // Markierungen

    fun highlight(url: String, title: String, source: String?, kind: ReaderKind, quote: String, timestamp: Double? = null): Highlight? =
        library.highlight(url, title, source, kind, quote, now(), timestamp = timestamp).also { libChanged() }

    fun highlights(url: String): List<Highlight> = data.highlights.filter { it.url == url }.sortedBy { it.createdAt }
    fun updateHighlight(h: Highlight) { library.updateHighlight(h); libChanged() }
    fun deleteHighlight(id: String) { library.deleteHighlight(id); libChanged() }

    // Notizen

    fun newNote(body: String = "", url: String? = null, itemTitle: String? = null, posY: Double? = null, color: NoteColor = NoteColor.GELB): Note =
        library.newNote(now(), body, url, itemTitle, posY, color).also { libChanged() }

    fun note(id: String): Note? = data.notes.firstOrNull { it.id == id }
    fun notes(url: String): List<Note> = data.notes.filter { it.url == url }.sortedBy { it.createdAt }
    fun board(): List<Note> = data.notes.sortedWith(compareBy<Note>({ !it.pinned }, { -it.updatedAt }))

    fun updateNote(n: Note, touch: Boolean = true) {
        library.updateNote(if (touch) n.copy(updatedAt = now()) else n); libChanged()
    }

    fun deleteNote(id: String) { library.deleteNote(id); libChanged() }

    // Lesestatus

    fun entry(url: String): ReadHistory.Entry? = history[ReadHistory.key(url)]

    fun opened(url: String, kind: ReaderKind, source: String?) { readHistory.opened(url, kind, source, now()); histChanged(true) }

    fun progress(url: String, kind: ReaderKind, fraction: Double, position: Double? = null) {
        histChanged(readHistory.progress(url, kind, fraction, now(), position))
    }

    fun setDone(url: String, kind: ReaderKind, done: Boolean) { readHistory.setDone(url, kind, done, now()); histChanged(true) }

    // Ausgeblendete Meldungen

    /** Liest [hidden] mit, damit Listen nach dem Ausblenden neu gezeichnet werden */
    fun isHidden(story: Story): Boolean = hidden.let { hiddenStories.isHidden(story) }

    fun hide(story: Story) { hiddenStories.hide(story, now()); hiddenChanged() }
    fun restore(e: HiddenStories.Entry) { hiddenStories.restore(e); hiddenChanged() }
    fun restoreAll() { hiddenStories.restoreAll(); hiddenChanged() }

    // Lieblingsquellen

    fun isFavorite(id: String): Boolean = favorites.any { it.id == id }
    fun toggleFavorite(s: FavoriteSources.Source) { favoriteSources.toggle(s); favChanged() }
    fun removeFavorite(id: String) { favoriteSources.remove(id); favChanged() }

    // Glossar

    fun addTerm(raw: String, url: String? = null, itemTitle: String? = null): Glossary.Term? =
        glossary.add(raw, now(), url, itemTitle).also { glossChanged() }

    fun grouped(query: String) = terms.let { glossary.grouped(query) }
    fun setTermNote(id: String, note: String) { glossary.setNote(id, note); glossChanged() }
    fun removeTerm(id: String) { glossary.remove(id); glossChanged() }
    private fun glossChanged() { terms = glossary.terms; later("gloss", glossFile, glossary.terms) }

    // Speichern

    /** Sofort schreiben (z. B. bevor die Teilen-Seite sich schließt) */
    fun flush() {
        jobs.values.forEach { it.cancel() }
        jobs.clear()
        val d = library.data; val h = readHistory.entries; val x = hiddenStories.entries; val f = favoriteSources.sources; val g = glossary.terms
        scope.launch(Dispatchers.IO) { libFile.write(d); histFile.write(h); hiddenFile.write(x); favFile.write(f); glossFile.write(g) }
    }

    private val jobs = HashMap<String, Job>()

    private fun <T> later(name: String, file: JsonFile<T>, value: T) {
        jobs[name]?.cancel()
        jobs[name] = scope.launch {
            delay(1200)
            withContext(Dispatchers.IO) { file.write(value) }
        }
    }

    private fun libChanged() { data = library.data; later("lib", libFile, library.data) }

    private fun histChanged(visible: Boolean) {
        if (visible) history = readHistory.entries
        later("hist", histFile, readHistory.entries)
    }

    private fun hiddenChanged() { hidden = hiddenStories.entries; later("hidden", hiddenFile, hiddenStories.entries) }
    private fun favChanged() { favorites = favoriteSources.sources; later("fav", favFile, favoriteSources.sources) }

}
