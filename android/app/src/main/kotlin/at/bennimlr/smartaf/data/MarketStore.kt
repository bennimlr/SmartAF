package at.bennimlr.smartaf.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.core.MarketQuote
import at.bennimlr.smartaf.core.Markets
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.launch

/** Marktkacheln: Kurse von Yahoo Finance (verzögert), Liste aus data/markets.json. Lädt höchstens alle 5 Minuten neu. */
class MarketStore(val config: Markets.Config, private val scope: CoroutineScope) {
    var quotes by mutableStateOf<List<MarketQuote>>(emptyList()); private set
    var loading by mutableStateOf(false); private set
    var failed by mutableStateOf(false); private set
    private var loadedAt = 0L

    fun refreshIfNeeded(force: Boolean = false) {
        if (loading || config.items.isEmpty()) return
        if (!force && System.currentTimeMillis() - loadedAt < 5 * 60_000L) return
        loading = true
        scope.launch {
            val list = config.items.map { item ->
                async { Http.text(Markets.chartUrl(item.symbol), "application/json")?.let { Markets.parse(it, item) } }
            }.awaitAll().filterNotNull()
            if (list.isNotEmpty()) { quotes = list; loadedAt = System.currentTimeMillis() }
            failed = list.isEmpty()
            loading = false
        }
    }
}
