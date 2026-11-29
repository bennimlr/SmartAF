package de.bennimlr.smartaf.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import de.bennimlr.smartaf.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.Locale

/** Kontrast-Modus, like the Mac: the same subject at other outlets, sorted into kinds – links only, nothing generated */
object Kontrast {
    fun country(source: String): String {
        val s = source.lowercase()
        return when {
            listOf("orf", "der standard", "science.orf").any { s.startsWith(it) } -> "AT"
            listOf("tagesschau", "zdf", "deutsche welle", "dw", "süddeutsche", "der spiegel", "spiegel", "die zeit", "zeit", "spektrum", "quarks",
                "deutschlandfunk", "br ", "terra x", "lage der nation").any { s.startsWith(it) } -> "DE"
            listOf("bbc", "the guardian", "financial times", "the economist").any { s.startsWith(it) } -> "GB"
            listOf("new york times", "washington post", "nasa", "ars technica", "quanta", "smithsonian", "freakonomics", "radiolab", "hidden brain").any { s.startsWith(it) } -> "US"
            else -> ""
        }
    }

    fun flag(country: String) = when (country) { "AT" -> "🇦🇹"; "DE" -> "🇩🇪"; "CH" -> "🇨🇭"; "GB" -> "🇬🇧"; "US" -> "🇺🇸"; "FR" -> "🇫🇷"; else -> "🌐" }

    /** Names, places, organisations: capitalised words that are not at the start of the title (≥ 3 letters) */
    fun entities(title: String): List<String> {
        val words = title.split(Regex("[^\\p{L}\\p{N}-]+")).filter { it.isNotEmpty() }
        val out = linkedSetOf<String>()
        for ((i, w) in words.withIndex()) {
            if (w.length >= 3 && w[0].isUpperCase() && (i > 0 || w.drop(1).any { it.isUpperCase() }) && w.lowercase() !in setOf("der", "die", "das", "the", "und", "and"))
                out += w
        }
        return out.toList()
    }

    enum class Kind(val title: String, val hint: String) {
        OTHER("Andere Sicht", "Andere Sprache, anderes Land oder andere Art Redaktion"),
        MORE("Ergänzend", "Dasselbe Thema, andere Aspekte"),
        SAME("Gleiche Meldung, andere Quelle", "Fast derselbe Inhalt bei einer anderen Redaktion"),
    }

    data class Hit(val item: FeedItem, val kind: Kind, val score: Double)

    fun find(base: FeedItem, terms: Set<String>, pool: List<FeedItem>): List<Hit> {
        val mine = Contrast.outlet(base.sourceName)
        val baseCountry = country(base.sourceName)
        val hits = mutableListOf<Hit>()
        for (o in pool) {
            if (o.id == base.id || Contrast.outlet(o.sourceName) == mine) continue
            val k = Contrast.keywords(o.title + " " + o.summary.take(160))
            val sim = Contrast.similarity(terms, k)
            val shared = terms.count { t -> k.any { it.startsWith(t.take(6)) } }
            if (sim < 0.16 && shared < 2) continue
            val kind = when {
                sim >= 0.42 -> Kind.SAME
                o.language != base.language || (country(o.sourceName) != baseCountry && country(o.sourceName).isNotEmpty()) || o.paid != base.paid -> Kind.OTHER
                else -> Kind.MORE
            }
            hits += Hit(o, kind, sim + shared * 0.05)
        }
        // one per outlet and kind, best first
        val seen = mutableSetOf<String>()
        return hits.sortedByDescending { it.score }.filter { seen.add(it.kind.name + Contrast.outlet(it.item.sourceName)) }
    }

    /** Wikipedia articles for the main names (background, including their criticism / debate sections) */
    suspend fun wikipedia(terms: List<String>, lang: String): List<Pair<String, String>> = withContext(Dispatchers.IO) {
        val out = mutableListOf<Pair<String, String>>()
        for (t in terms.take(2)) {
            val json = Net.get("https://$lang.wikipedia.org/w/api.php?action=opensearch&limit=2&namespace=0&format=json&search=" + URLEncoder.encode(t, "UTF-8")) ?: continue
            runCatching {
                val a = JSONArray(json)
                val titles = a.getJSONArray(1); val urls = a.getJSONArray(3)
                for (i in 0 until titles.length()) out += titles.getString(i) to urls.getString(i)
            }
        }
        out.distinctBy { it.second }
    }
}

@Composable
fun KontrastScreen(base: FeedItem) {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val allTerms = remember { Contrast.keywords(base.title + " " + base.summary.take(160)) }
    val entities = remember { (Kontrast.entities(base.title) + allTerms.sortedByDescending { it.length }).distinctBy { it.lowercase() }.take(8) }
    val off = remember { mutableStateListOf<String>() }
    var lang by remember { mutableStateOf<String?>(null) }
    var paid by remember { mutableStateOf<Boolean?>(null) }
    val pool = remember { AppModel.feeds.values.flatten().distinctBy { it.id } }
    val terms = remember(off.toList()) { allTerms.filter { t -> off.none { it.lowercase().startsWith(t.take(5)) || t.startsWith(it.lowercase().take(5)) } }.toSet() }
    val hits = remember(terms, lang, paid) {
        Kontrast.find(base, terms, pool).filter { (lang == null || it.item.language == lang) && (paid == null || it.item.paid == paid) }
    }
    var wiki by remember { mutableStateOf<List<Pair<String, String>>?>(null) }
    LaunchedEffect(Unit) {
        val names = Kontrast.entities(base.title).ifEmpty { allTerms.sortedByDescending { it.length }.take(2) }
        wiki = Kontrast.wikipedia(names, if (base.language == "de") "de" else "en")
    }

    Column(Modifier.fillMaxSize().background(T.c.bg)) {
        TopBar("Kontrast", onBack = { nav.pop() })
        LazyColumn(Modifier.fillMaxSize()) {
            item {
                Section("Ausgangsbeitrag")
                Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp).clip(RoundedCornerShape(10.dp)).background(T.c.raise)
                    .border(1.dp, T.c.line, RoundedCornerShape(10.dp)).clickable { nav.open(AppModel.learnItem(base)) }.padding(14.dp)) {
                    OutletLine(base)
                    Text(base.title, style = T.serif(19, FontWeight.SemiBold), color = T.c.fg, modifier = Modifier.padding(top = 6.dp))
                    if (base.summary.isNotBlank()) Text(base.summary, style = T.serif(14), color = T.c.mute, maxLines = 4, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 4.dp))
                }
                Text("Begriffe, nach denen gesucht wird – antippen schaltet sie ab", style = T.sans(11.5f), color = T.c.faint,
                    modifier = Modifier.padding(start = 20.dp, top = 12.dp))
                Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 6.dp)) {
                    for (e in entities) Pill(e, e !in off) { if (e in off) off.remove(e) else if (entities.size - off.size > 1) off.add(e) }
                }
                Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 2.dp)) {
                    Pill("Alle Sprachen", lang == null) { lang = null }
                    Pill("Deutsch", lang == "de") { lang = if (lang == "de") null else "de" }
                    Pill("Englisch", lang == "en") { lang = if (lang == "en") null else "en" }
                    Pill("Gratis", paid == false) { paid = if (paid == false) null else false }
                    Pill("Abo", paid == true) { paid = if (paid == true) null else true }
                }
            }
            if (hits.isEmpty()) item {
                Empty("Unter deinen geladenen Quellen berichtet gerade keine andere Redaktion darüber. Schalte Begriffe ab oder schau im Hintergrund unten.")
            }
            for (k in Kontrast.Kind.entries) {
                val list = hits.filter { it.kind == k }
                if (list.isEmpty()) continue
                item(key = "k" + k.name) { Section("${k.title} · ${list.size}", k.hint) }
                items(list, key = { k.name + it.item.id }) { h -> HitCard(h.item, onCompare = { nav.push(Screen.Compare(base, h.item)) }) }
            }
            item {
                Section("Hintergrund", "Wikipedia – auch die Abschnitte zu Kritik und Debatte")
                when (val w = wiki) {
                    null -> Text("Suche …", style = T.sans(13), color = T.c.mute, modifier = Modifier.padding(horizontal = 20.dp))
                    else -> {
                        for ((title, url) in w) {
                            Row(Modifier.fillMaxWidth().clickable {
                                nav.open(LearnItem("wiki:$title", title, "Wikipedia", "wikipedia", "wiki", url, null, null, ItemStatus.NEW, AppModel.today, 0.0, false, 0.0))
                            }.padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                                SourceChip("Wikipedia", false, false)
                                Text(title, style = T.serif(16), color = T.c.fg, modifier = Modifier.padding(start = 12.dp))
                            }
                            Hairline()
                        }
                        TextButton(onClick = {
                            val q = URLEncoder.encode(entities.filter { it !in off }.take(3).joinToString(" "), "UTF-8")
                            ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://${if (base.language == "de") "de" else "en"}.wikipedia.org/w/index.php?search=$q")))
                        }, modifier = Modifier.padding(start = 8.dp)) { Text("Auf Wikipedia suchen") }
                    }
                }
                Spacer(Modifier.height(24.dp))
            }
        }
    }
}

@Composable
private fun OutletLine(f: FeedItem) {
    val c = Kontrast.country(f.sourceName)
    Row(verticalAlignment = Alignment.CenterVertically) {
        SourceChip(f.sourceName, f.isVideo, f.isPodcast)
        Text(listOfNotNull(f.sourceName, "${Kontrast.flag(c)} ${f.language.uppercase()}", f.published?.let { date(it) }).joinToString(" · "),
            style = T.sans(12), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(start = 10.dp).weight(1f))
        if (f.paid) AboBadge() else Text("Gratis", style = T.sans(10, FontWeight.SemiBold), color = T.c.good)
    }
}

private fun date(millis: Long) = SimpleDateFormat("d. MMM, HH:mm", Locale.GERMANY).format(millis)

@Composable
private fun HitCard(f: FeedItem, onCompare: () -> Unit) {
    val nav = LocalNav.current
    val item = AppModel.learnItem(f)
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 5.dp).clip(RoundedCornerShape(10.dp)).background(T.c.raise)
        .border(1.dp, T.c.line, RoundedCornerShape(10.dp))) {
        Column(Modifier.clickable { nav.open(item) }.padding(14.dp)) {
            OutletLine(f)
            Text(f.title, style = T.serif(17, FontWeight.Medium), color = T.c.fg, modifier = Modifier.padding(top = 6.dp))
            if (f.summary.isNotBlank()) Text(firstSentence(f.summary), style = T.serif(14), color = T.c.mute, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 3.dp))
        }
        Hairline()
        Row {
            TextButton(onClick = { nav.open(item) }) { Text("Lesen", style = T.sans(13)) }
            TextButton(onClick = { AppModel.change { it.setStatus(item, ItemStatus.QUEUED, AppModel.today) } }) { Text("Später", style = T.sans(13)) }
            Spacer(Modifier.weight(1f))
            TextButton(onClick = onCompare) { Text("Gegenüberstellen", style = T.sans(13), color = T.c.amber) }
        }
    }
}

/** Two items one above the other – only their own text (headline and teaser), shared terms marked */
@Composable
fun CompareScreen(a: FeedItem, b: FeedItem) {
    val nav = LocalNav.current
    val ka = remember { Contrast.keywords(a.title + " " + a.summary) }
    val kb = remember { Contrast.keywords(b.title + " " + b.summary) }
    val shared = remember { ka.intersect(kb).sortedByDescending { it.length }.take(10) }
    Column(Modifier.fillMaxSize().background(T.c.bg)) {
        TopBar("Gegenüberstellen", onBack = { nav.pop() })
        if (shared.isNotEmpty()) Text("Gemeinsam: " + shared.joinToString(", "), style = T.sans(12), color = T.c.mute, modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp))
        for (f in listOf(a, b)) {
            Column(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp).clip(RoundedCornerShape(10.dp)).background(T.c.raise)
                .border(1.dp, T.c.line, RoundedCornerShape(10.dp)).verticalScroll(rememberScrollState()).padding(14.dp)) {
                OutletLine(f)
                Text(f.title, style = T.serif(19, FontWeight.SemiBold), color = T.c.fg, modifier = Modifier.padding(top = 8.dp))
                Text(f.summary.ifBlank { "Kein Teaser im Feed." }, style = T.serif(16), color = T.c.fg.copy(alpha = 0.85f), modifier = Modifier.padding(top = 6.dp))
                TextButton(onClick = { nav.open(AppModel.learnItem(f)) }) { Text("Ganzen Text lesen") }
            }
        }
        Spacer(Modifier.height(8.dp))
    }
}
