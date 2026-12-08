package at.bennimlr.smartaf.data

import android.content.Context
import at.bennimlr.smartaf.core.Story
import at.bennimlr.smartaf.core.StoryArchive
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.builtins.ListSerializer

/** Story-Verlauf, gespeichert als verlauf.json im App-Ordner (30 Tage). */
class ArchiveStore(context: Context, private val scope: CoroutineScope) {
    private val file = JsonFile(context, "verlauf.json", ListSerializer(StoryArchive.Record.serializer()))
    @Volatile private var archive: StoryArchive? = null

    private fun get(): StoryArchive = archive ?: StoryArchive(file.read() ?: emptyList()).also { archive = it }

    fun record(stories: List<Story>) {
        scope.launch(Dispatchers.IO) {
            val a = get()
            synchronized(a) { a.record(stories) }
            file.write(a.records.values.toList())
        }
    }

    suspend fun history(story: Story): List<StoryArchive.Record> = withContext(Dispatchers.IO) {
        runCatching { get().let { synchronized(it) { it.history(story) } } }.getOrDefault(emptyList())
    }
}
