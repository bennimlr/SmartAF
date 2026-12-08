package at.bennimlr.smartaf.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.util.concurrent.TimeUnit

/** Ein gemeinsamer HTTP-Client für Feeds, Bilder-Seiten und Abfragen. */
object Http {
    const val USER_AGENT = "Mozilla/5.0 (Linux; Android 14) SmartAF/1.0"

    val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(8, TimeUnit.SECONDS)
        .readTimeout(10, TimeUnit.SECONDS)
        .callTimeout(15, TimeUnit.SECONDS)
        .followRedirects(true)
        .build()

    /** Lädt Text; null bei Fehlern oder Status ab 400. */
    suspend fun text(url: String, accept: String? = null, client: OkHttpClient = this.client): String? = withContext(Dispatchers.IO) {
        runCatching {
            val req = Request.Builder().url(url).header("User-Agent", USER_AGENT)
                .apply { if (accept != null) header("Accept", accept) }.build()
            client.newCall(req).execute().use { r -> if (r.code >= 400) null else r.body?.string() }
        }.getOrNull()
    }
}
