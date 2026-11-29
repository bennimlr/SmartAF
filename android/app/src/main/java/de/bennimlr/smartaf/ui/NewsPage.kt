package de.bennimlr.smartaf.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import coil.compose.SubcomposeAsyncImage
import de.bennimlr.smartaf.*

/** Region · Land der Medien · Thema – plain keyword rules, the same idea as the Mac */
data class NewsFilter(val region: String? = null, val country: String? = null, val topic: String? = null) {
    val isEmpty get() = region == null && country == null && topic == null
    fun matches(f: FeedItem) = (region == null || NewsFacets.region(f) == region) &&
        (country == null || Kontrast.country(f.sourceName) == country) && (topic == null || NewsFacets.topic(f) == topic)
}

object NewsFacets {
    val REGIONS = listOf("Österreich", "Deutschland", "Europa", "Welt")
    val COUNTRIES = listOf("AT" to "Österreich", "DE" to "Deutschland", "GB" to "Großbritannien", "US" to "USA")
    val TOPICS = listOf("Politik", "Wirtschaft", "Wissenschaft & Tech", "Gesundheit", "Kultur", "Panorama")

    /** Only real politics is "Politik"; everything else without a clear topic (deaths, accidents, people) is "Panorama" */
    private val political = listOf("wahl", "election", "regierung", "government", "minister", "parlament", "parliament", "präsident", "president",
        "partei", "party", "koalition", "coalition", "krieg", " war in ", " war on ", "warfare", "gesetz", "senat", "senate", "kanzler", "chancellor", "abstimmung", "vote",
        "sanktion", "sanction", "diplomat", "gipfel", "summit", "nato", " eu ", "eu-", "uno", "united nations", "protest", "militär", "military",
        "armee", "army", "angriff", "attack", "waffenruhe", "ceasefire", "leadership", "deadlock", "regime", "ukraine", "russland", "russia",
        "gaza", "israel", "iran", "china", "trump", "putin", "netanjahu", "netanyahu", "selenskyj", "zelensky", "politik", "politic", "budget",
        "bundestag", "nationalrat", "kongress", "congress", "white house", "weißes haus", "asyl", "asylum", "migration", "grenze", "border")

    private val at = listOf("österreich", "wien", "nationalrat", "övp", "spö", "fpö", "neos", "stocker", "babler", "kickl", "steiermark", "tirol",
        "salzburg", "kärnten", "vorarlberg", "burgenland", "niederösterreich", "oberösterreich", "linz", "graz", "innsbruck", "austria")
    private val de = listOf("deutschland", "berlin", "bundestag", "bundesregierung", "merz", "scholz", "cdu", "csu", "spd", "afd", "fdp", "bsw",
        "bayern", "hamburg", "sachsen", "nrw", "münchen", "germany", "german ")
    private val abroad = listOf("ausland", "world", "international", "europe")

    fun region(f: FeedItem): String {
        val text = " " + (f.title + " " + f.summary.take(200)).lowercase() + " "
        val section = f.sourceName.lowercase().substringAfter(" – ", "")
        if (at.any { text.contains(it) }) return "Österreich"
        if (de.any { text.contains(it) }) return "Deutschland"
        if (News.ressort(f) == "Europa") return "Europa"
        if (abroad.none { section.contains(it) }) {
            // domestic sections of a national outlet ("Inland", plain "ORF News") count for its country
            val c = Kontrast.country(f.sourceName)
            if (section.contains("inland") || section.contains("österreich") || section.contains("deutschland")) {
                if (c == "AT") return "Österreich"
                if (c == "DE") return "Deutschland"
            }
        }
        return "Welt"
    }

    fun topic(f: FeedItem): String = when (val r = News.ressort(f)) {
        "Welt", "Europa", "Österreich & Deutschland" -> {
            val text = " " + (f.title + " " + f.summary.take(200)).lowercase() + " "
            if (political.any { text.contains(it) }) "Politik" else "Panorama"
        }
        else -> r
    }
}

/** The photo of a news item: from the feed, else the page's preview image. Nothing (no placeholder) when there is none. */
@Composable
fun NewsPhoto(f: FeedItem, modifier: Modifier) {
    val url by produceState(initialValue = f.imageURL, f.id) { if (value == null) value = AppModel.pageImage(f.link) }
    val u = url ?: return
    SubcomposeAsyncImage(model = u, contentDescription = null, contentScale = ContentScale.Crop,
        modifier = modifier.background(T.c.side), error = {}, loading = { Box(Modifier.fillMaxSize().background(T.c.side)) })
}

@Composable
private fun SourceLine(f: FeedItem, outlets: Int, until: String?, read: Boolean, topicId: String?) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        val bits = listOfNotNull(f.sourceName.substringBefore(" – "), Daily.clock(f.published).ifEmpty { null }, if (outlets > 1) "$outlets Quellen" else null)
        Text(bits.joinToString(" · "), style = T.sans(12.5f), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, false))
        until?.let { Text(" · $it", style = T.sans(12.5f), color = T.c.amber, maxLines = 1) }
        if (read) Text("  ✓", style = T.sans(12.5f), color = T.c.good)
        Spacer(Modifier.weight(1f))
        TrustBadge(f.sourceName, f.title, f.link, f.summary, topicId, outlets)
    }
}

/** The lead story: photo across the full width, big serif title, teaser */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun LeadCard(f: FeedItem, outlets: Int, until: String) {
    val nav = LocalNav.current
    val v = AppModel.version
    val item = remember(f.id, v) { AppModel.learnItem(f) }
    val read = remember(f.id, v) { AppModel.seen(f.id) || Daily.isFinished(f) }
    Column(Modifier.fillMaxWidth().combinedClickable(onClick = { nav.open(item) }, onLongClick = { nav.sheet = item })) {
        NewsPhoto(f, Modifier.fillMaxWidth().aspectRatio(16f / 9f))
        Column(Modifier.padding(start = 20.dp, end = 12.dp, top = 12.dp, bottom = 10.dp)) {
            Text(NewsFacets.topic(f).uppercase() + " · " + NewsFacets.region(f).uppercase(), style = T.sans(10.5f, FontWeight.SemiBold), color = T.c.accent)
            Text(f.title, style = T.serif(24, FontWeight.SemiBold), color = if (read) T.c.mute else T.c.fg, maxLines = 4, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 4.dp, end = 8.dp))
            if (f.summary.isNotBlank()) Text(firstSentence(f.summary), style = T.serif(15.5f), color = T.c.mute, maxLines = 4,
                overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp, end = 8.dp))
            Box(Modifier.padding(top = 4.dp)) { SourceLine(f, outlets, until, read, item.topicId) }
        }
    }
    Box(Modifier.padding(horizontal = 20.dp)) { Hairline() }
}

/** One card: text on the left, a square photo on the right (like a news app) */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun NewsCard(f: FeedItem, outlets: Int, until: String?, eyebrow: String? = null) {
    val nav = LocalNav.current
    val v = AppModel.version
    val item = remember(f.id, v) { AppModel.learnItem(f) }
    val read = remember(f.id, v) { AppModel.seen(f.id) || Daily.isFinished(f) }
    Column(Modifier.fillMaxWidth().combinedClickable(onClick = { nav.open(item) }, onLongClick = { nav.sheet = item })
        .padding(start = 20.dp, end = 12.dp, top = 12.dp, bottom = 6.dp)) {
        Row {
            Column(Modifier.weight(1f).padding(end = 12.dp)) {
                Text(eyebrow ?: NewsFacets.topic(f).uppercase(), style = T.sans(10.5f, FontWeight.SemiBold), color = T.c.accent)
                Text(f.title, style = T.serif(17, FontWeight.SemiBold), color = if (read) T.c.mute else T.c.fg, maxLines = 4, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 3.dp))
            }
            NewsPhoto(f, Modifier.padding(end = 8.dp).size(88.dp).clip(RoundedCornerShape(8.dp)))
        }
        SourceLine(f, outlets, until, read, item.topicId)
    }
    Box(Modifier.padding(horizontal = 20.dp)) { Hairline() }
}

@Composable
private fun FilterRow(label: String, options: List<Pair<String, String>>, selected: String?, onSelect: (String?) -> Unit) {
    Row(Modifier.horizontalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = T.sans(12), color = T.c.faint, modifier = Modifier.width(64.dp))
        Pill("Alle", selected == null) { onSelect(null) }
        for ((k, text) in options) Pill(text, selected == k) { onSelect(if (selected == k) null else k) }
    }
}

/** News like a real news page: a lead story with a big photo, then cards with photos; trust and leaning on every card */
@Composable
fun NewsTodayScreen() {
    val v = AppModel.version
    val feeds = AppModel.feeds
    val today = AppModel.today
    var tab by rememberSaveable { mutableIntStateOf(0) }
    var region by rememberSaveable { mutableStateOf<String?>(null) }
    var country by rememberSaveable { mutableStateOf<String?>(null) }
    var topic by rememberSaveable { mutableStateOf<String?>(null) }
    var showFilter by rememberSaveable { mutableStateOf(false) }
    val filter = NewsFilter(region, country, topic)
    val plan = remember(feeds, today, filter) { runCatching { Daily.newsPlan(filter) }.getOrElse { Daily.NewsPlan(emptyList(), emptyList(), emptyMap()) } }
    val all = remember(feeds, v, filter) { runCatching {
        val built = News.build(AppModel.newsItems().filter { filter.matches(it) }, worthwhileOnly = true)
        (built.top.map { it.lead to it.outlets.size } + built.rest.map { it to 1 }).sortedByDescending { it.first.published ?: 0 }
    }.getOrElse { emptyList() } }
    val minutes = remember(plan) { plan.stories.size + plan.background.sumOf { minOf(it.minutes ?: 3, 4) } }
    val stand = if (AppModel.lastFetch > 0) "Stand ${Daily.clock(AppModel.lastFetch)} · etwa ${maxOf(2, minutes)} Min" else null

    LazyColumn(Modifier.fillMaxSize()) {
        item {
            DayHeader("News", stand)
            Segmented(listOf("Das Wichtigste", "Alle Meldungen"), tab) { tab = it }
            Row(Modifier.padding(start = 20.dp, end = 12.dp, top = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                val active = listOfNotNull(region, country?.let { c -> NewsFacets.COUNTRIES.firstOrNull { it.first == c }?.let { "Medien aus ${it.second}" } }, topic)
                Text(if (active.isEmpty()) "Alle Regionen und Themen" else active.joinToString(" · "), style = T.sans(13),
                    color = if (active.isEmpty()) T.c.mute else T.c.fg, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (!filter.isEmpty) TextButton(onClick = { region = null; country = null; topic = null }) { Text("Zurücksetzen", style = T.sans(13), color = T.c.mute) }
                TextButton(onClick = { showFilter = !showFilter }) { Text(if (showFilter) "Fertig" else "Filter", style = T.sans(13, FontWeight.Medium)) }
            }
            if (showFilter) {
                FilterRow("Region", NewsFacets.REGIONS.map { it to it }, region) { region = it }
                FilterRow("Medien", NewsFacets.COUNTRIES.map { it.first to Kontrast.flag(it.first) + " " + it.second }, country) { country = it }
                FilterRow("Thema", NewsFacets.TOPICS.map { it to it }, topic) { topic = it }
                Spacer(Modifier.height(8.dp))
            }
            Hairline()
        }
        if (tab == 0) {
            if (plan.stories.isEmpty()) item {
                Empty(when {
                    AppModel.fetching -> "Lade die Nachrichten …"
                    !filter.isEmpty -> "Dazu gibt es gerade keine Meldungen."
                    else -> "Gerade keine Meldungen. Unter Bibliothek → Einstellungen → Quellen kannst du Nachrichtenquellen einschalten."
                })
            }
            plan.stories.forEachIndexed { i, f ->
                item(key = "st" + f.id) {
                    val outlets = plan.counts[f.id] ?: 1
                    val until = Daily.until(f, 2).removePrefix("aktuell ")
                    if (i == 0) LeadCard(f, outlets, until) else NewsCard(f, outlets, until)
                }
            }
            if (plan.background.isNotEmpty()) {
                item { Label("Hintergrund") }
                items(plan.background, key = { "bg" + it.id }) { f ->
                    NewsCard(f, 1, Daily.until(f, 7).removePrefix("aktuell "),
                        eyebrow = (Daily.format(f) + (f.minutes?.let { " · $it Min" } ?: "")).uppercase())
                }
            }
            if (plan.stories.isNotEmpty()) item {
                Row(Modifier.padding(start = 20.dp, end = 20.dp, top = 28.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(22.dp).clip(CircleShape).background(T.c.accentSoft), contentAlignment = Alignment.Center) {
                        Text("✓", style = T.sans(12, FontWeight.Bold), color = T.c.accent)
                    }
                    Text("Du bist auf dem Stand. Neue Meldungen kommen morgen früh.", style = T.serif(15).copy(fontStyle = FontStyle.Italic),
                        color = T.c.mute, modifier = Modifier.padding(start = 10.dp))
                }
                Text("Doppelte Meldungen erscheinen nur einmal, jede läuft von selbst ab. Punkte = Vertrauen, Strich = politische Ausrichtung (antippen für die Quellen). Andere Sichten findest du im Artikel unter ◐.",
                    style = T.sans(12), color = T.c.faint, modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 10.dp, bottom = 32.dp))
            }
        } else {
            if (all.isEmpty()) item { Empty(if (AppModel.fetching) "Lade die Nachrichten …" else "Keine Meldungen für diese Auswahl.") }
            var last: String? = null
            for ((f, outlets) in all.take(80)) {
                val g = News.dayGroup(f.published)
                if (g != last) { val label = g; item(key = "g$label") { Label(label) }; last = g }
                item(key = "a" + f.id) { NewsCard(f, outlets, Daily.until(f, 2).removePrefix("aktuell ")) }
            }
            item { Spacer(Modifier.height(32.dp)) }
        }
    }
}
