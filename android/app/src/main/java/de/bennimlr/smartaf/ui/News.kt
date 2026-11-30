package de.bennimlr.smartaf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import de.bennimlr.smartaf.*
import java.util.Calendar

/**
 * The News page, structured like the Mac: "Top-Themen" (stories several outlets cover), then Ressorts, or by time.
 * All plain rules on the phone – nothing generated, no AI.
 */
object News {
    /** The phone's own merged stories (lead id → every article), so "n Quellen" works without the Redaktion too */
    var localStories: Map<String, List<FeedItem>> = emptyMap()

    val RESSORTS = listOf("Welt", "Europa", "Österreich & Deutschland", "Wirtschaft", "Wissenschaft & Tech", "Gesundheit", "Kultur")

    private fun kw(vararg w: String) = w.toList()
    private val byKeyword: List<Pair<String, List<String>>> = listOf(
        "Wirtschaft" to kw("wirtschaft", "konjunktur", "inflation", "zinsen", "ezb", "börse", "aktie", "dax", "unternehmen", "konzern", "bank",
            "arbeitsmarkt", "arbeitslos", "insolvenz", "zoll", "zölle", "handel", "budget", "haushalt", "steuer", "economy", "economic", "market",
            "stocks", "shares", "inflation", "interest rate", "tariff", "trade", "company", "profit", "earnings", "recession", "fed ", "gdp", "bip"),
        "Wissenschaft & Tech" to kw("forsch", "studie", "wissenschaft", "klima", "weltraum", "nasa", "esa", "rakete", "physik", "ki ", "künstliche intelligenz",
            "software", "internet", "digital", "smartphone", "apple", "google", "microsoft", "openai", "science", "research", "study", "climate",
            "space", "technology", "tech ", " ai ", "artificial intelligence", "cyber", "quantum", "chip"),
        "Gesundheit" to kw("gesundheit", "krankheit", "virus", "impf", "klinik", "spital", "krankenhaus", "ärzt", "medizin", "pflege", "health",
            "disease", "vaccine", "hospital", "doctor", "cancer", "krebs", "nhs", "patient"),
        "Kultur" to kw("kultur", "film", "kino", "musik", "konzert", "buch", "roman", "literatur", "theater", "oper", "museum", "ausstellung", "kunst",
            "culture", "music", "book", "novel", "theatre", "exhibition", "art ", "artist", "festival",
            " band", "sänger", "singer", "musiker", "musician", "album", " song", " hits", "schauspieler", "actor", "actress", "regisseur", "director",
            "oscar", "grammy", "rockstar", "popstar", "komponist", "composer", "dirigent", "beatles", "rolling stones"),
        "Österreich & Deutschland" to kw("österreich", "wien", "nationalrat", "övp", "spö", "fpö", "neos", "grüne", "bundeskanzler", "deutschland",
            "berlin", "bundestag", "bundesregierung", "merz", "scholz", "cdu", "csu", "spd", "afd", "fdp", "bayern", "steiermark", "tirol",
            "salzburg", "kärnten", "länder", "austria", "germany", "german "),
        "Europa" to kw("eu-", " eu ", "europa", "europäisch", "brüssel", "kommission", "von der leyen", "frankreich", "italien", "spanien", "polen",
            "ungarn", "niederlande", "nato", "europe", "european", "brussels", "france", "italy", "spain", "poland", "hungary", "ukraine", "ukrain"),
    )
    private val bySource: List<Pair<String, List<String>>> = listOf(
        "Wirtschaft" to kw("wirtschaft", "business", "markets", "companies", "economy", "finance"),
        "Wissenschaft & Tech" to kw("wissen", "science", "technolog"),
        "Gesundheit" to kw("health", "gesundheit"),
        "Kultur" to kw("culture", "kultur", "books", "art"),
        "Europa" to kw("europe"),
        "Welt" to kw("ausland", "world", "international"),
    )

    /** Proper names in a title, split at hyphens and lowercased ("Beach-Boys-Sänger Mike Love" → beach, boys, sänger, mike, love) */
    fun names(title: String): Set<String> = Kontrast.entities(title).flatMap { it.split("-") }.map { it.lowercase() }.filter { it.length >= 3 }.toSet()

    fun ressort(f: FeedItem): String {
        val src = f.sourceName.lowercase().substringAfter(" – ", "")
        bySource.firstOrNull { (_, words) -> words.any { src.contains(it) } }?.let { return it.first }
        val text = " " + (f.title + " " + f.summary.take(200)).lowercase() + " "
        val scored = byKeyword.map { (r, words) -> r to words.count { text.contains(it) } }.filter { it.second > 0 }
        return scored.maxByOrNull { it.second }?.first ?: "Welt"
    }

    /** Sport results, weather, police briefs, live tickers, quizzes: hidden by "Nur Lohnendes" */
    private val lowValue = Regex(listOf("bundesliga", "champions league", "europa league", "premier league", "fußball", "fussball", "spieltag",
        "tennis", "formel 1", "formel-1", "ski-", "skirennen", "weltcup", "nba", "nfl", "\\bmatch\\b", "transfer", "torjäger", "\\btor\\b", "elfmeter",
        "football", "soccer", "\\bwetter\\b", "wetterbericht", "weather", "forecast", "polizei", "festgenommen", "unfall", "verletzt", "einbruch",
        "raub", "messerangriff", "police", "arrested", "crash", "liveblog", "live-blog", "liveticker", "\\+\\+\\+", "^live:", "\\blive\\b:",
        "horoskop", "lotto", "quiz", "rätsel", "in bildern", "in pictures", "bilder des tages", "gewinnspiel", "newsletter", "podcast:").joinToString("|"),
        RegexOption.IGNORE_CASE)

    fun worthwhile(f: FeedItem) = !lowValue.containsMatchIn(f.title)

    data class Story(val items: List<FeedItem>) {
        val outlets = items.map { Contrast.outlet(it.sourceName) }.distinct()
        val freshest = items.maxOfOrNull { it.published ?: 0L }
        /** The lead: a free article with a teaser if there is one, else the freshest */
        val lead = items.filter { !it.paid && it.summary.length > 40 }.maxByOrNull { it.published ?: 0L } ?: items.maxByOrNull { it.published ?: 0L }!!
        val names = items.map { it.sourceName.substringBefore(" – ") }.distinct()
    }

    data class Built(val top: List<Story>, val rest: List<FeedItem>, val hidden: Int, val all: List<FeedItem>)

    fun build(items: List<FeedItem>, worthwhileOnly: Boolean, language: String? = null): Built {
        val lang = items.filter { language == null || it.language == language }
        val shown = if (worthwhileOnly) lang.filter { worthwhile(it) } else lang
        // a story = items with similar words, or the same names across languages ("Mike Love" in BBC and ZDF)
        class Cluster(val words: MutableSet<String>, val names: MutableSet<String>, val items: MutableList<FeedItem>)
        val clusters = mutableListOf<Cluster>()
        for (f in shown.sortedByDescending { it.published ?: 0L }) {
            val k = Contrast.keywords(f.title + " " + f.summary.take(120))
            val n = names(f.title)
            if (k.size < 2) { clusters += Cluster(mutableSetOf(), n.toMutableSet(), mutableListOf(f)); continue }
            fun fit(c: Cluster): Double {
                val sim = Contrast.similarity(k, c.words)
                val shared = n.count { it in c.names }
                return if (shared >= 3 || (shared >= 2 && sim >= 0.08)) maxOf(sim, 0.3) else sim
            }
            val best = clusters.maxByOrNull { fit(it) }
            if (best != null && fit(best) >= 0.22 && best.items.none { Contrast.outlet(it.sourceName) == Contrast.outlet(f.sourceName) && it.title == f.title }) {
                best.items += f
                if (best.words.size < 24) best.words.addAll(k)
                best.names.addAll(n)
            } else clusters += Cluster(k.toMutableSet(), n.toMutableSet(), mutableListOf(f))
        }
        val stories = clusters.map { Story(it.items) }
        val top = stories.filter { it.outlets.size >= 2 }.sortedWith(compareByDescending<Story> { it.outlets.size }.thenByDescending { it.freshest ?: 0L }).take(8)
        val inTop = top.flatMap { s -> s.items.map { it.id } }.toSet()
        return Built(top, shown.filter { it.id !in inTop }, lang.size - shown.size, shown)
    }

    fun dayGroup(millis: Long?): String {
        if (millis == null) return "Älter"
        val c = Calendar.getInstance()
        c.set(Calendar.HOUR_OF_DAY, 0); c.set(Calendar.MINUTE, 0); c.set(Calendar.SECOND, 0); c.set(Calendar.MILLISECOND, 0)
        val today = c.timeInMillis
        return when { millis >= today -> "Heute"; millis >= today - 86_400_000 -> "Gestern"; else -> "Älter" }
    }
}

@Composable
fun NewsScreen() {
    val v = AppModel.version
    val feeds = AppModel.feeds
    var byTime by remember { mutableIntStateOf(0) }
    var lang by remember { mutableStateOf<String?>(null) }
    var worthwhileOnly by remember { mutableStateOf(true) }
    val expanded = remember { mutableStateMapOf<String, Boolean>() }
    val built = remember(v, feeds, lang, worthwhileOnly) { News.build(AppModel.newsItems(), worthwhileOnly, lang) }
    val outlets = remember(built) { built.all.map { Contrast.outlet(it.sourceName) }.distinct().size }

    LazyColumn(Modifier.fillMaxSize()) {
        item {
            PageTitle("News", "${built.all.size} Meldungen aus $outlets Redaktionen · höchstens 3 Tage alt")
            Segmented(listOf("Nach Thema", "Nach Zeit"), byTime) { byTime = it }
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 6.dp)) {
                Pill("Alle Sprachen", lang == null) { lang = null }
                Pill("Deutsch", lang == "de") { lang = if (lang == "de") null else "de" }
                Pill("Englisch", lang == "en") { lang = if (lang == "en") null else "en" }
                Pill("Nur Lohnendes", worthwhileOnly) { worthwhileOnly = !worthwhileOnly }
            }
            if (worthwhileOnly && built.hidden > 0) {
                Text("${built.hidden} ausgeblendet (Sport, Wetter, Polizeimeldungen, Ticker) · anzeigen", style = T.sans(12), color = T.c.faint,
                    modifier = Modifier.clickable { worthwhileOnly = false }.padding(horizontal = 20.dp, vertical = 2.dp))
            }
        }
        if (built.all.isEmpty()) item { Empty(if (AppModel.fetching) "Lade die Nachrichten …" else "Keine aktuellen News. Unter Mehr → Quellen kannst du Nachrichtenquellen einschalten.") }

        if (built.top.isNotEmpty()) {
            item { Section("Top-Themen", "Worüber mehrere Redaktionen berichten") }
            items(built.top, key = { "top" + it.lead.id }) { s -> StoryCard(s, expanded[s.lead.id] == true) { expanded[s.lead.id] = expanded[s.lead.id] != true } }
        }

        if (byTime == 0) {
            val groups = built.rest.groupBy { News.ressort(it) }
            for (r in News.RESSORTS) {
                val list = groups[r] ?: continue
                val open = expanded[r] == true
                item(key = "r$r") {
                    Section(r, trailing = { Text("${list.size}", style = T.mono(12), color = T.c.faint, modifier = Modifier.padding(end = 8.dp)) })
                }
                items(if (open) list else list.take(5), key = { "r$r" + it.id }) { f -> ItemRow(AppModel.learnItem(f), f.published, f.summary) }
                if (list.size > 5) item(key = "more$r") {
                    TextButton(onClick = { expanded[r] = !open }, modifier = Modifier.padding(start = 8.dp)) {
                        Text(if (open) "weniger" else "alle ${list.size} anzeigen", style = T.sans(13))
                    }
                }
            }
        } else {
            val groups = built.rest.groupBy { News.dayGroup(it.published) }
            for (d in listOf("Heute", "Gestern", "Älter")) {
                val list = groups[d] ?: continue
                item(key = "d$d") { Section(d, trailing = { Text("${list.size}", style = T.mono(12), color = T.c.faint, modifier = Modifier.padding(end = 8.dp)) }) }
                items(list, key = { "d$d" + it.id }) { f -> ItemRow(AppModel.learnItem(f), f.published) }
            }
        }
        item { Spacer(Modifier.height(24.dp)) }
    }
}

/** A story several outlets cover: one headline, "8 Quellen" with outlet chips, freshest time, expands to the single articles */
@Composable
private fun StoryCard(s: News.Story, open: Boolean, toggle: () -> Unit) {
    val nav = LocalNav.current
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 5.dp).clip(RoundedCornerShape(10.dp)).background(T.c.raise)
        .border(1.dp, T.c.line, RoundedCornerShape(10.dp))) {
        Column(Modifier.clickable { nav.open(AppModel.learnItem(s.lead)) }.padding(14.dp)) {
            Text(s.lead.title, style = T.serif(18, FontWeight.SemiBold), color = T.c.fg, maxLines = 3, overflow = TextOverflow.Ellipsis)
            if (s.lead.summary.isNotBlank()) Text(firstSentence(s.lead.summary), style = T.serif(14), color = T.c.mute, maxLines = 2,
                overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 4.dp))
            Row(Modifier.padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("${s.outlets.size} Quellen", style = T.sans(12, FontWeight.SemiBold), color = T.c.fg)
                Row(Modifier.padding(start = 8.dp).weight(1f).horizontalScroll(rememberScrollState())) {
                    for (n in s.names.take(8)) Box(Modifier.padding(end = 4.dp)) { MiniChip(abbreviation(n, false, false)) }
                }
                Text(ago(s.freshest), style = T.sans(12), color = T.c.mute)
            }
        }
        Hairline()
        Row(verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClick = toggle) { Text(if (open) "Artikel ausblenden" else "Alle ${s.items.size} Artikel", style = T.sans(13)) }
            Spacer(Modifier.weight(1f))
            TextButton(onClick = { nav.push(Screen.Kontrast(s.lead)) }) { Text("◐ Kontrast", style = T.sans(13), color = T.c.amber) }
        }
        if (open) for (f in s.items) {
            Hairline()
            Row(Modifier.fillMaxWidth().clickable { nav.open(AppModel.learnItem(f)) }.padding(horizontal = 14.dp, vertical = 10.dp)) {
                MiniChip(abbreviation(f.sourceName, f.isVideo, f.isPodcast))
                Column(Modifier.padding(start = 10.dp).weight(1f)) {
                    Text(f.title, style = T.sans(14, FontWeight.Medium), color = T.c.fg, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Text(listOf(f.sourceName, ago(f.published)).joinToString(" · "), style = T.sans(11.5f), color = T.c.mute)
                }
                if (f.paid) AboBadge()
            }
        }
    }
}

@Composable
fun MiniChip(text: String) {
    Box(Modifier.size(22.dp).clip(RoundedCornerShape(5.dp)).background(T.c.side).border(1.dp, T.c.line, RoundedCornerShape(5.dp)),
        contentAlignment = Alignment.Center) {
        Text(text, style = T.sans(if (text.length > 2) 7 else 9, FontWeight.Bold), color = T.c.mute, maxLines = 1)
    }
}
