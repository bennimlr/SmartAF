package at.bennimlr.smartaf.data

import android.content.Context
import at.bennimlr.smartaf.core.Article
import kotlinx.serialization.Serializable

/** Speichert die zuletzt geladenen Meldungen, damit die App beim Start sofort etwas zeigt. */
class ArticleCache(context: Context) {
    @Serializable class Snapshot(val saved: Long, val articles: List<Article>)

    private val file = JsonFile(context, "meldungen.json", Snapshot.serializer())

    fun read(): Snapshot? = file.read()
    fun write(articles: List<Article>) = file.write(Snapshot(System.currentTimeMillis(), articles))
}
