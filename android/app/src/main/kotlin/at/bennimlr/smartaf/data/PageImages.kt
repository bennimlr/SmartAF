package at.bennimlr.smartaf.data

import androidx.compose.runtime.mutableStateMapOf
import at.bennimlr.smartaf.core.ImageSize
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** Artikelbild (og:image) als Ersatz, wenn der Feed keins oder nur ein winziges liefert. Nur für große Karten. */
class PageImages(private val scope: CoroutineScope) {
    private val found = mutableStateMapOf<String, String>()
    private val asked = HashSet<String>()

    fun image(link: String): String? {
        found[link]?.let { return it }
        if (asked.add(link)) scope.launch {
            val html = Http.text(link, accept = "text/html") ?: return@launch
            ImageSize.pageImage(html.take(200_000), link)?.let { found[link] = it }
        }
        return null
    }
}
