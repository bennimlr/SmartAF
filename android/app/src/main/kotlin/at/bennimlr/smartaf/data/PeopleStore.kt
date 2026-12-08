package at.bennimlr.smartaf.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.core.People
import at.bennimlr.smartaf.core.Person
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.Request
import java.io.File
import java.util.concurrent.TimeUnit

/**
 * Persönlichkeiten von Wikidata: aktuelle Staats- und Regierungschefs (3 Tage zwischengespeichert) und die Liste
 * historischer Personen aus `data/persoenlichkeiten.json` (30 Tage). Abfragen nacheinander, Wikidata drosselt.
 */
class PeopleStore(context: Context, private val file: People.File, private val scope: CoroutineScope) {
    private val dir = File(context.cacheDir, "wikidata").apply { mkdirs() }
    private val client = Http.client.newBuilder().readTimeout(40, TimeUnit.SECONDS).callTimeout(45, TimeUnit.SECONDS).build()

    var leaders by mutableStateOf<List<Person>>(emptyList()); private set
    /** Gruppe → Personen in der Reihenfolge der Liste */
    var history by mutableStateOf<Map<String, List<Person>>>(emptyMap()); private set
    var loading by mutableStateOf(false); private set
    var failed by mutableStateOf(false); private set

    val groups get() = file.groups
    val allHistory: List<Person> get() = file.groups.flatMap { history[it.id].orEmpty() }

    fun loadIfNeeded() {
        if ((leaders.isNotEmpty() && history.isNotEmpty()) || loading) return
        loading = true
        scope.launch {
            val ld = fetch(People.leadersQuery, "leaders.json", 3 * 86_400_000L)
            if (ld != null) leaders = withContext(Dispatchers.Default) { People.parseLeaders(ld) }
            val names = file.groups.flatMap { it.names }
            val q = People.historyQuery(names)
            val cache = "persoenlichkeiten-${People.stableHash(q)}.json"
            var hd = fetch(q, cache, 30 * 86_400_000L)
            if (hd == null) {
                // Gedrosselt (HTTP 429): nach einer Minute noch einmal
                delay(65_000)
                hd = fetch(q, cache, 30 * 86_400_000L)
            }
            if (hd != null) {
                val byName = withContext(Dispatchers.Default) { People.parseHistory(hd) }
                history = file.groups.associate { g -> g.id to g.names.mapNotNull { byName[People.entry(it).first] } }
            }
            failed = leaders.isEmpty() && history.isEmpty()
            loading = false
        }
    }

    private suspend fun fetch(query: String, name: String, maxAge: Long): String? = withContext(Dispatchers.IO) {
        val f = File(dir, name)
        val cached = runCatching { f.readText() }.getOrNull()
        if (cached != null && System.currentTimeMillis() - f.lastModified() < maxAge) return@withContext cached
        val url = People.ENDPOINT.toHttpUrl().newBuilder().addQueryParameter("query", query).addQueryParameter("format", "json").build()
        val req = Request.Builder().url(url).header("User-Agent", People.USER_AGENT).header("Accept", "application/sparql-results+json").build()
        val fresh = runCatching { client.newCall(req).execute().use { r -> if (r.code == 200) r.body?.string() else null } }.getOrNull()
        if (fresh != null) { runCatching { f.writeText(fresh) }; fresh } else cached
    }

    fun leaders(iso: String): List<Person> =
        leaders.filter { it.country == iso }.sortedBy { if (it.office == Person.Office.REGIERUNG) 1 else 0 }
}
