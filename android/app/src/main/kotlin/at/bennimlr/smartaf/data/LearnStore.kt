package at.bennimlr.smartaf.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.core.Episode
import at.bennimlr.smartaf.core.LearningCatalog
import at.bennimlr.smartaf.core.OnThisDaySource
import at.bennimlr.smartaf.core.Podcasts
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.launch
import java.time.LocalDate

/**
 * „An diesem Tag“ aus Kalenderblatt-Sendungen (Deutschlandfunk, BR, WDR). Diese Redaktionen wählen jeden Tag
 * ein bedeutendes historisches Ereignis aus. Einmal pro Tag geladen.
 */
class LearnStore(private val catalog: LearningCatalog, private val scope: CoroutineScope, private val loader: FeedLoader = FeedLoader()) {
    data class DayItem(val source: OnThisDaySource, val episode: Episode)

    var onThisDay by mutableStateOf<List<DayItem>>(emptyList()); private set
    var loading by mutableStateOf(false); private set
    private var loadedDay: LocalDate? = null

    fun loadIfNeeded() {
        val today = LocalDate.now()
        if (loading || (loadedDay == today && onThisDay.isNotEmpty())) return
        loading = true
        loadedDay = today
        scope.launch {
            val items = catalog.onThisDay.map { s ->
                async { Podcasts.today(Podcasts.episodes(loader.entries(s.feed)), today)?.let { DayItem(s, it) } }
            }.awaitAll().filterNotNull()
            // Reihenfolge wie in der Liste, heutige Folgen zuerst
            onThisDay = items.sortedWith(compareBy({ !Podcasts.isToday(it.episode, today) }, { catalog.onThisDay.indexOf(it.source) }))
            loading = false
        }
    }
}
