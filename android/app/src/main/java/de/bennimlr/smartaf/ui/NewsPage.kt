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

/** Region · Land der Medien · Thema – plain keyword rules, the same taxonomy as the Mac (docs/ui-spec-a.md) */
data class NewsFilter(val region: String? = null, val country: String? = null, val topic: String? = null) {
    val isEmpty get() = region == null && country == null && topic == null
    /** Sport and celebrities are hidden by default – but when you ask for them, you get them */
    val wantsAll get() = topic == "Sport" || topic == "Promis"
    fun matches(f: FeedItem) = (region == null || region in NewsFacets.regions(f)) &&
        (country == null || NewsFacets.mediaCountry(f) == country) && (topic == null || NewsFacets.topic(f) == topic)
}

object NewsFacets {
    val REGIONS = listOf("Österreich", "Deutschland", "Schweiz", "Europa", "USA", "Nahost", "Russland & Ukraine", "Asien", "Afrika", "Lateinamerika")
    val COUNTRIES = listOf("AT" to "Österreich", "DE" to "Deutschland", "CH" to "Schweiz", "GB" to "Großbritannien", "US" to "USA", "FR" to "Frankreich")
    val TOPICS = listOf("Politik", "Wirtschaft", "Wissenschaft", "Technik", "Klima & Umwelt", "Gesundheit", "Kultur", "Sport", "Promis", "Panorama")

    private fun w(vararg x: String) = x.toList()

    private val regionWords: List<Pair<String, List<String>>> = listOf(
        "Österreich" to w("österreich", "wien", "wiener", "nationalrat", "övp", "spö", "fpö", "neos", "stocker", "babler", "kickl", "steiermark", "tirol",
            "salzburg", "kärnten", "vorarlberg", "burgenland", "niederösterreich", "oberösterreich", "linz", "graz", "innsbruck", "austria", "austrian"),
        "Deutschland" to w("deutschland", "deutsche ", "berlin", "bundestag", "bundesregierung", "merz", "scholz", "cdu", "csu", "spd", "afd", " fdp", "bsw",
            "bayern", "hamburg", "sachsen", "nrw", "münchen", "köln", "frankfurt", "germany", "german "),
        "Schweiz" to w("schweiz", "schweizer", "zürich", " bern ", "genf", "basel", "switzerland", "swiss"),
        "Europa" to w(" eu ", " eu-", "europa", "europäisch", "brüssel", "von der leyen", "frankreich", " paris", "macron", "italien", " rom ", "meloni",
            "spanien", "madrid", "polen", "ungarn", "orbán", "orban", "niederlande", "belgien", "griechenland", "tschechien", "slowakei", "rumänien",
            "großbritannien", "london", "starmer", "europe", "european", "brussels", "france", "french", "italy", "spain", "poland", "hungary",
            "britain", "british", " uk ", "netherlands", "ireland", "irland", "schweden", "sweden", "dänemark", "norwegen", "finnland"),
        "USA" to w(" usa", " us-", " u.s.", "united states", " amerika", "washington", "trump", "white house", "weißes haus", "kongress", "congress",
            "senat", "senate", "new york", "kalifornien", "california", "texas", "florida", "democrats", "republicans", "demokraten", "republikaner"),
        "Nahost" to w("israel", "gaza", "hamas", "hisbollah", "hezbollah", "libanon", "lebanon", "iran", "teheran", "syrien", "syria", "jemen", "yemen",
            "saudi", "netanjahu", "netanyahu", "westjordanland", "west bank", "irak", "iraq", "jordanien", "katar", "qatar", "türkei", "turkey", "erdogan"),
        "Russland & Ukraine" to w("russland", "russia", "russisch", "russian", "moskau", "moscow", "kreml", "kremlin", "putin", "ukraine", "ukrain",
            "kiew", "kyiv", "selenskyj", "zelensky", "belarus"),
        "Asien" to w("china", "chinesisch", "chinese", "peking", "beijing", "taiwan", "japan", "tokio", "tokyo", "korea", "indien", "india", "pakistan",
            "afghanistan", "taliban", "vietnam", "thailand", "indonesien", "indonesia", "philippinen", "philippines", "hongkong", "hong kong", "myanmar", "xi jinping"),
        "Afrika" to w("afrika", "africa", "nigeria", "kenia", "kenya", "südafrika", "south africa", "äthiopien", "ethiopia", "sudan", "kongo", "congo",
            " mali", "ägypten", "egypt", "libyen", "libya", "somalia", "ruanda", "rwanda", "ghana", "marokko", "morocco", "algerien", "tunesien"),
        "Lateinamerika" to w("brasilien", "brazil", "mexiko", "mexico", "argentinien", "argentina", "venezuela", "kolumbien", "colombia", "chile",
            "peru", "kuba", " cuba", "lula", "milei", "lateinamerika", "latin america", "ecuador", "bolivien", "haiti"),
    )

    private val topicWords: List<Pair<String, List<String>>> = listOf(
        "Sport" to w("fußball", "fussball", "bundesliga", "champions league", "europa league", "premier league", "tennis", "formel 1", "formel-1", "formula 1",
            "ski-", "skirennen", "weltcup", "world cup", "olympia", "olympic", "nba", "nfl", "nhl", "spieltag", "trainer", "torjäger", "elfmeter",
            "football", "soccer", " match ", " goal", " tor ", "sieg gegen", "win over", "medaille", "medal", " rennen", " race ", "wm-", "em-", " finale"),
        "Wirtschaft" to w("wirtschaft", "konjunktur", "inflation", "zinsen", "ezb", "börse", "aktie", "dax", "unternehmen", "konzern", "bank", "arbeitsmarkt",
            "arbeitslos", "insolvenz", "zoll", "zölle", " handel", "steuer", "economy", "economic", "market", "stocks", "shares", "interest rate", "tariff",
            "trade", "company", "profit", "earnings", "recession", "gdp", "bip", "umsatz", " gewinn", " jobs ", "pleite", "investor", "preise", "prices"),
        "Technik" to w(" ki ", "künstliche intelligenz", " ai ", "artificial intelligence", "software", "internet", "digital", "smartphone", "apple", "google",
            "microsoft", "openai", "meta ", " chip", "halbleiter", "cyber", "hacker", " app ", "social media", "tiktok", "roboter", "robot", "tesla", "elektroauto",
            "electric car", "computer", " daten", " data ", "quantum", "quanten"),
        "Klima & Umwelt" to w("klima", "climate", "erderwärmung", "global warming", "co2", "emission", "umwelt", "environment", "hitze", "heatwave",
            "dürre", "drought", "überschwemmung", "hochwasser", "flood", "waldbrand", "wildfire", "artensterben", "biodiversity", "energiewende",
            "solar", "windkraft", "wind power", "plastik", "plastic", "gletscher", "glacier", "cop3"),
        "Wissenschaft" to w("forsch", "studie", "wissenschaft", "weltraum", "nasa", " esa ", "rakete", "physik", "astronom", "science", "research", "study",
            "space", "scientist", "archäolog", "archaeolog", "fossil", "dinosaur", "universität", "university", "entdeckt", "discovered", "teleskop", "telescope"),
        "Gesundheit" to w("gesundheit", "krankheit", "virus", "impf", "klinik", "spital", "krankenhaus", "ärzt", "medizin", "pflege", "health", "disease",
            "vaccine", "hospital", "doctor", "cancer", "krebs", "nhs", "patient", "pandemie", "pandemic", "medikament", "drug", "therapie"),
        "Kultur" to w("kultur", "film", "kino", "musik", "konzert", "buch", "roman", "literatur", "theater", " oper", "museum", "ausstellung", "kunst",
            "culture", "music", "book", "novel", "theatre", "exhibition", "artist", "festival", " band", "sänger", "singer", "musiker", "musician",
            "album", " song", " hits", "schauspieler", "actor", "actress", "regisseur", "oscar", "grammy", "rockstar", "popstar", "komponist",
            "composer", "dirigent", "serie", "netflix", "streaming"),
        "Politik" to w(" wahl", "election", "regierung", "government", "minister", "parlament", "parliament", "präsident", "president", "partei", "party",
            "koalition", "coalition", "krieg", " war in ", " war on ", "warfare", "gesetz", "senat", "senate", "kanzler", "chancellor", "abstimmung",
            "vote", "sanktion", "sanction", "diplomat", "gipfel", "summit", " nato", " eu ", " uno ", "united nations", "protest", "militär", "military",
            "armee", "army", "angriff", "attack", "waffenruhe", "ceasefire", "leadership", "regime", "politik", "politic", "bundestag", "nationalrat",
            "kongress", "congress", "asyl", "asylum", "migration", "grenze", "border", "trump", "putin", "selenskyj", "zelensky", "netanjahu", "netanyahu"),
    )

    /** Section of the feed ("tagesschau – Wirtschaft") wins over keywords */
    private val sectionTopic = listOf("sport" to "Sport", "wirtschaft" to "Wirtschaft", "business" to "Wirtschaft", "economy" to "Wirtschaft",
        "markets" to "Wirtschaft", "technolog" to "Technik", "tech" to "Technik", "digital" to "Technik", "climate" to "Klima & Umwelt",
        "klima" to "Klima & Umwelt", "environment" to "Klima & Umwelt", "science" to "Wissenschaft", "wissen" to "Wissenschaft",
        "health" to "Gesundheit", "gesundheit" to "Gesundheit", "kultur" to "Kultur", "culture" to "Kultur", "entertainment" to "Kultur",
        "arts" to "Kultur", "panorama" to "Panorama", "politik" to "Politik", "politics" to "Politik")

    private val cache = java.util.concurrent.ConcurrentHashMap<String, Pair<String, Set<String>>>()

    private fun text(f: FeedItem) = " " + (f.title + " " + f.summary.take(300)).lowercase() + " "

    private fun classify(f: FeedItem): Pair<String, Set<String>> = cache.getOrPut(f.id) {
        val t = text(f)
        val section = f.sourceName.lowercase().substringAfter(" – ", "")
        val topic = sectionTopic.firstOrNull { section.contains(it.first) }?.second
            ?: topicWords.map { (name, words) -> name to words.count { t.contains(it) } }.filter { it.second > 0 }
                .maxWithOrNull(compareBy<Pair<String, Int>> { it.second }.thenBy { if (it.first == "Politik") 0 else 1 })?.first
            ?: "Panorama"
        val regions = regionWords.filter { (_, words) -> words.any { t.contains(it) } }.map { it.first }.toMutableSet()
        if (regions.isEmpty() && (section.contains("inland") || section.isEmpty())) {
            when (mediaCountry(f)) { "AT" -> regions += "Österreich"; "DE" -> regions += "Deutschland"; "CH" -> regions += "Schweiz" }
        }
        topic to regions
    }

    /** From the Redaktion when it knows the story (same everywhere), else the phone's own keyword rules */
    // an older edition has no theme / regions: then the phone's own keywords decide
    fun topic(f: FeedItem) = AppModel.story(f.id)?.let { if (it.celebrity) "Promis" else it.theme.ifEmpty { null } } ?: classify(f).first

    /** A story can be about several places ("Trump trifft Putin" = USA and Russland & Ukraine) */
    fun regions(f: FeedItem): Set<String> = AppModel.story(f.id)?.regions?.takeIf { it.isNotEmpty() }?.toSet() ?: classify(f).second

    fun region(f: FeedItem) = regions(f).firstOrNull() ?: "Welt"

    /** Where the outlet is from: the shared outlet catalog first, then the built-in list */
    fun mediaCountry(f: FeedItem): String = AppModel.story(f.id)?.mediaCountry ?: Trust.outlet(f.sourceName)?.country?.uppercase()?.takeIf { it.length == 2 } ?: Kontrast.country(f.sourceName)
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
    var showOutlets by remember { mutableStateOf(false) }
    // every outlet's article: from the Redaktion, else from the phone's own merged story
    val list = AppModel.story(f.id)?.outlets?.takeIf { it.size > 1 } ?: News.localStories[f.id]?.let { items ->
        items.distinctBy { Contrast.outlet(it.sourceName) }.map { EditionOutlet(it.sourceName, it.title, it.link, null, null, it.paid) }
    }?.takeIf { it.size > 1 }
    if (showOutlets && list != null) OutletsDialog(f, list) { showOutlets = false }
    Row(verticalAlignment = Alignment.CenterVertically) {
        val bits = listOfNotNull(f.sourceName.substringBefore(" – "), Daily.clock(f.published).ifEmpty { null })
        Text(bits.joinToString(" · "), style = T.sans(12.5f), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, false))
        if (outlets > 1) Text(" · $outlets Quellen", style = T.sans(12.5f, FontWeight.Medium), color = if (list != null) T.c.accent else T.c.mute, maxLines = 1,
            modifier = if (list != null) Modifier.clickable { showOutlets = true } else Modifier)
        until?.let { Text(" · $it", style = T.sans(12.5f), color = T.c.amber, maxLines = 1) }
        if (read) Text("  ✓", style = T.sans(12.5f), color = T.c.good)
        Spacer(Modifier.weight(1f))
        TrustBadge(f.sourceName, f.title, f.link, f.summary, topicId, outlets)
    }
}

/** Who reports a story: every outlet with its own headline, trust (1–5, from surveys and press councils) and leaning */
@Composable
private fun OutletsDialog(f: FeedItem, outlets: List<EditionOutlet>, close: () -> Unit) {
    val nav = LocalNav.current
    AlertDialog(onDismissRequest = close, confirmButton = { TextButton(onClick = close) { Text("Fertig") } },
        title = { Text("${outlets.size} Medien berichten · wähle, was du liest", style = T.serif(19, FontWeight.SemiBold)) },
        text = {
            LazyColumn {
                items(outlets, key = { it.url }) { o ->
                    Column(Modifier.fillMaxWidth().clickable {
                        close()
                        nav.open(AppModel.learnItem(FeedItem(title = o.title, link = o.url, summary = "", published = f.published, imageURL = null,
                            sourceName = o.name, isVideo = false, paid = o.paid, sourceID = "edition")))
                    }.padding(vertical = 8.dp)) {
                        Text(o.title, style = T.serif(15.5f, FontWeight.SemiBold), color = T.c.fg, maxLines = 3, overflow = TextOverflow.Ellipsis)
                        val bits = listOfNotNull(o.name.substringBefore(" – "), o.trust?.let { "Vertrauen " + String.format(java.util.Locale.GERMANY, "%.1f", it) + " / 5" },
                            o.leaning, if (o.paid) "Abo" else null)
                        Text(bits.joinToString(" · "), style = T.sans(12.5f), color = T.c.mute)
                    }
                    Hairline()
                }
            }
        })
}

/** Breaking news: a calm amber line above the story */
@Composable
private fun BreakingLabel() {
    Text("EILMELDUNG", style = T.sans(10.5f, FontWeight.Bold), color = T.c.amber, modifier = Modifier.padding(start = 20.dp, top = 12.dp))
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
private fun FilterRow(label: String, options: List<Pair<String, String>>, counts: Map<String, Int>, selected: String?, onSelect: (String?) -> Unit) {
    Row(Modifier.horizontalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = T.sans(12), color = T.c.faint, modifier = Modifier.width(64.dp))
        Pill("Alle", selected == null) { onSelect(null) }
        for ((k, text) in options) {
            val n = counts[k] ?: 0
            // counts unknown (nothing loaded yet): show every option without a number
            if (counts.isNotEmpty() && n == 0 && selected != k) continue
            Pill(if (counts.isEmpty()) text else "$text $n", selected == k) { onSelect(if (selected == k) null else k) }
        }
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
    // how many messages each filter option would show, given the other two choices
    val pool = remember(feeds, v, AppModel.edition) { AppModel.newsItems() }
    fun counts(pick: (FeedItem) -> Collection<String>, without: NewsFilter): Map<String, Int> =
        pool.filter { without.matches(it) && (without.wantsAll || News.worthwhile(it)) }.flatMap(pick).groupingBy { it }.eachCount()
    val regionCounts = remember(pool, country, topic) { counts({ NewsFacets.regions(it) }, NewsFilter(null, country, topic)) }
    val countryCounts = remember(pool, region, topic) { counts({ listOf(NewsFacets.mediaCountry(it)) }, NewsFilter(region, null, topic)) }
    val topicCounts = remember(pool, region, country) {
        pool.filter { NewsFilter(region, country, null).matches(it) }.filter { News.worthwhile(it) || NewsFacets.topic(it) == "Sport" }
            .map { NewsFacets.topic(it) }.groupingBy { it }.eachCount()
    }
    val all = remember(feeds, v, filter) { runCatching {
        val built = News.build(pool.filter { filter.matches(it) }, worthwhileOnly = !filter.wantsAll)
        News.localStories = News.localStories + built.top.associate { it.lead.id to it.items }
        (built.top.map { it.lead to (AppModel.outletCount(it.lead.id) ?: it.outlets.size) } + built.rest.map { it to (AppModel.outletCount(it.id) ?: 1) }).sortedByDescending { it.first.published ?: 0L }
    }.getOrElse { emptyList() } }
    // With the Redaktion's edition: every relevant story (no cap), most important first; the rest under "Weitere Meldungen"
    var moreShown by rememberSaveable { mutableIntStateOf(20) }
    val edition = remember(feeds, v, filter, AppModel.editionUpdated) { runCatching {
        if (!AppModel.editionFresh()) null else {
            val items = pool.filter { filter.matches(it) }
            val main = items.filter { f -> AppModel.story(f.id)?.let { s -> s.relevant || (filter.wantsAll && s.count >= 1) } == true }
            val mainIds = main.map { it.id }.toSet()
            val rest = items.filter { f -> f.id !in mainIds && AppModel.story(f.id)?.let { s -> filter.wantsAll || (!s.celebrity && !s.lowValue && s.theme != "Sport") } == true }
            main to rest
        }
    }.getOrNull() }
    val minutes = remember(plan) { plan.stories.size + plan.background.sumOf { minOf(it.minutes ?: 3, 4) } }
    val standAt = if (AppModel.editionFresh()) AppModel.editionUpdated else AppModel.lastFetch
    val stand = if (standAt > 0) "Stand ${Daily.clock(standAt)} · etwa ${maxOf(2, minutes)} Min" else null

    LazyColumn(Modifier.fillMaxSize()) {
        item {
            DayHeader("News", stand)
            LearnStrip()
            Segmented(listOf("Das Wichtigste", "Alle Meldungen"), tab) { tab = it }
            Row(Modifier.padding(start = 20.dp, end = 12.dp, top = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                val active = listOfNotNull(region, country?.let { c -> NewsFacets.COUNTRIES.firstOrNull { it.first == c }?.let { "Medien aus ${it.second}" } }, topic)
                Text(if (active.isEmpty()) "Alle Regionen und Themen" else active.joinToString(" · "), style = T.sans(13),
                    color = if (active.isEmpty()) T.c.mute else T.c.fg, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (!filter.isEmpty) TextButton(onClick = { region = null; country = null; topic = null }) { Text("Zurücksetzen", style = T.sans(13), color = T.c.mute) }
                TextButton(onClick = { showFilter = !showFilter }) { Text(if (showFilter) "Fertig" else "Filter", style = T.sans(13, FontWeight.Medium)) }
            }
            if (showFilter) {
                FilterRow("Thema", NewsFacets.TOPICS.map { it to it }, topicCounts, topic) { topic = it }
                FilterRow("Region", NewsFacets.REGIONS.map { it to it }, regionCounts, region) { region = it }
                FilterRow("Medien", NewsFacets.COUNTRIES.map { it.first to Kontrast.flag(it.first) + " " + it.second }, countryCounts, country) { country = it }
                Spacer(Modifier.height(8.dp))
            }
            Hairline()
        }
        if (tab == 0 && edition != null) {
            val (main, rest) = edition
            if (main.isEmpty()) item { Empty(if (!filter.isEmpty) "Dazu gibt es gerade keine wichtigen Meldungen." else "Gerade keine wichtigen Meldungen.") }
            main.forEachIndexed { i, f ->
                item(key = "em" + f.id) {
                    val outlets = AppModel.outletCount(f.id) ?: 1
                    val until = Daily.until(f, 2).removePrefix("aktuell ")
                    if (AppModel.story(f.id)?.breaking == true) BreakingLabel()
                    if (i == 0) LeadCard(f, outlets, until) else NewsCard(f, outlets, until)
                }
            }
            if (plan.background.isNotEmpty() && filter.isEmpty) {
                item { Label("Hintergrund") }
                items(plan.background, key = { "ebg" + it.id }) { f ->
                    NewsCard(f, 1, Daily.until(f, 7).removePrefix("aktuell "),
                        eyebrow = (Daily.format(f) + (f.minutes?.let { " · $it Min" } ?: "")).uppercase())
                }
            }
            if (rest.isNotEmpty()) {
                item { Label("Weitere Meldungen · ${rest.size}") }
                items(rest.take(moreShown), key = { "er" + it.id }) { f -> NewsCard(f, AppModel.outletCount(f.id) ?: 1, Daily.until(f, 2).removePrefix("aktuell ")) }
                if (rest.size > moreShown) item {
                    TextButton(onClick = { moreShown += 40 }, modifier = Modifier.padding(start = 12.dp)) { Text("Mehr anzeigen (${rest.size - moreShown})", style = T.sans(13.5f)) }
                }
            }
            item {
                Text("Wichtig ist, worüber mehrere Medien berichten, und alles aus Österreich. Sport und Promis nur über den Filter. Tippe auf „Quellen“, um zu sehen, wer berichtet.",
                    style = T.sans(12), color = T.c.faint, modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 18.dp, bottom = 32.dp))
            }
        } else if (tab == 0) {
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
