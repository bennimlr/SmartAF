package at.bennimlr.smartaf.data

import android.util.Xml
import at.bennimlr.smartaf.core.Article
import at.bennimlr.smartaf.core.Feed
import at.bennimlr.smartaf.core.FeedParser
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import okhttp3.Request

/** Lädt alle Feeds parallel. Ein langsamer oder kaputter Feed hält die anderen nicht auf. */
class FeedLoader {
    class Result(val articles: List<Article>, val failed: List<String>)

    private val parallel = Semaphore(16)

    suspend fun load(feeds: List<Feed>, now: Long = System.currentTimeMillis()): Result = coroutineScope {
        val results = feeds.map { f -> async { f.id to parallel.withPermit { load(f, now) } } }.awaitAll()
        Result(results.flatMap { it.second ?: emptyList() }, results.filter { it.second == null }.map { it.first })
    }

    suspend fun load(feed: Feed, now: Long): List<Article>? = withContext(Dispatchers.IO) {
        runCatching {
            val req = Request.Builder().url(feed.url)
                .header("User-Agent", Http.USER_AGENT)
                .header("Accept", "application/rss+xml, application/atom+xml, application/xml, text/xml")
                .build()
            Http.client.newCall(req).execute().use { r ->
                if (r.code >= 400) return@use null
                val body = r.body ?: return@use null
                val entries = FeedParser.parse(body.charStream()) { Xml.newPullParser() }
                if (entries.isEmpty()) null else FeedParser.articles(entries, feed, now)
            }
        }.getOrNull()
    }

    /** Folgen eines Podcast-Feeds (roh, mit Audio und Transkript). */
    suspend fun entries(url: String): List<FeedParser.Entry> = withContext(Dispatchers.IO) {
        runCatching {
            val req = Request.Builder().url(url).header("User-Agent", Http.USER_AGENT).build()
            Http.client.newCall(req).execute().use { r ->
                if (r.code >= 400) emptyList() else FeedParser.parse(r.body!!.charStream()) { Xml.newPullParser() }
            }
        }.getOrDefault(emptyList())
    }
}
