package de.bennimlr.smartaf.ui

import android.content.Intent
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import de.bennimlr.smartaf.*
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/*
 * "Nur Heute" – the same layout as on the Mac: three places (Heute · News · Bibliothek).
 * Heute = cards first, one thing to read, two in reserve, then it ends.
 * News = at most 3 stories and 2 background pieces, each with its own "aktuell bis …".
 * Everything is picked by plain rules (your stars, freshness, one per topic) – nothing is generated.
 */

object Daily {
    private fun finished(id: String) = AppModel.progress.status(id).let { it == ItemStatus.DONE || it == ItemStatus.ARCHIVED || it == ItemStatus.DROPPED }

    fun isFinished(f: FeedItem) = finished(f.id)

    /** Hero + 2 reserves; stays the same for the whole day once picked */
    fun todayPlan(): List<FeedItem> {
        AppModel.dayList("today")?.takeIf { it.isNotEmpty() }?.let { return it }
        val inbox = AppModel.inboxItems()
        if (inbox.isEmpty()) return emptyList()
        val picks = dayPicks(inbox, 8)
        val hero = picks.firstOrNull { !it.isVideo && it.summary.length > 60 && (it.minutes ?: 0) in 5..35 } ?: picks.first()
        val rest = picks.filter { it.id != hero.id && it.sourceName != hero.sourceName }.take(2)
        val plan = listOf(hero) + rest
        AppModel.saveDayList("today", plan)
        return plan
    }

    data class NewsPlan(val stories: List<FeedItem>, val background: List<FeedItem>, val counts: Map<String, Int>)

    /** At most 3 stories (what several outlets report, duplicates only once) and 2 background pieces.
     *  Without a filter the picks stay the same all day; with a filter they are picked live from that part of the news. */
    fun newsPlan(filter: NewsFilter = NewsFilter()): NewsPlan {
        if (filter.isEmpty) {
            val saved = AppModel.dayList("news-v2")
            val savedBg = AppModel.dayList("news-bg-v2")
            if (!saved.isNullOrEmpty()) return NewsPlan(saved, savedBg ?: emptyList(), countsFor(saved))
        }
        val built = News.build(AppModel.newsItems().filter { filter.matches(it) }, worthwhileOnly = !filter.wantsAll)
        val stories = (built.top.map { it.lead } + built.rest).take(3)
        if (stories.isEmpty()) return NewsPlan(emptyList(), emptyList(), emptyMap())
        val today = todayPlan().map { it.id }.toSet()
        val keys = stories.map { Contrast.keywords(it.title + " " + it.summary.take(200)) }
        val candidates = AppModel.inboxItems().filter { it.id !in today && !it.isVideo }
        val related = candidates.map { c -> c to keys.maxOf { k -> Contrast.similarity(k, Contrast.keywords(c.title + " " + c.summary.take(200))) } }
            .filter { it.second >= 0.06 }.sortedByDescending { it.second }.map { it.first }
        val deep = if (filter.isEmpty) candidates.filter { (it.minutes ?: 0) >= 10 || it.isPodcast } else emptyList()
        val bg = (related + deep).distinctBy { it.id }.distinctBy { it.sourceName }.take(2)
        if (filter.isEmpty) {
            AppModel.saveDayList("news-v2", stories)
            AppModel.saveDayList("news-bg-v2", bg)
        }
        return NewsPlan(stories, bg, countsFor(stories))
    }

    /** How many outlets carry each story (for "3 Quellen") */
    private fun countsFor(stories: List<FeedItem>): Map<String, Int> {
        val pool = AppModel.newsItems()
        return stories.associate { s -> s.id to (AppModel.outletCount(s.id) ?: (Contrast.others(s, pool, 20).map { Contrast.outlet(it.sourceName) } + Contrast.outlet(s.sourceName)).distinct().size) }
    }

    /** True while one of today's stories has not been opened yet – the small amber dot on "News" */
    fun newsPending(): Boolean = AppModel.dayList("news-v2")?.any { !AppModel.seen(it.id) && !finished(it.id) }
        ?: News.build(AppModel.newsItems(), worthwhileOnly = true).top.isNotEmpty()

    /** Each item expires on its own: news after two days, background after a week */
    fun until(f: FeedItem, days: Int): String {
        val base = f.published ?: System.currentTimeMillis()
        val end = Calendar.getInstance().apply { timeInMillis = base + days * 86_400_000L }
        val now = Calendar.getInstance()
        val diff = ((end.apply { set(Calendar.HOUR_OF_DAY, 12) }.timeInMillis - now.apply { set(Calendar.HOUR_OF_DAY, 12) }.timeInMillis) / 86_400_000L).toInt()
        return when {
            diff <= 0 -> "aktuell bis heute Abend"
            diff == 1 -> "aktuell bis morgen"
            diff < 7 -> "aktuell bis " + SimpleDateFormat("EEEE", Locale.GERMANY).format(end.time)
            else -> "aktuell bis " + SimpleDateFormat("d. MMMM", Locale.GERMANY).format(end.time)
        }
    }

    fun clock(millis: Long?): String = millis?.let { SimpleDateFormat("HH:mm", Locale.GERMANY).format(it) } ?: ""

    fun format(f: FeedItem) = when { f.isVideo -> "Video"; f.isPodcast -> "Podcast"; else -> "Artikel" }
}

/** Date over the title, like the Mac ("Sonntag, 29. November") */
@Composable
fun DayHeader(title: String, subtitle: String? = null) {
    val date = remember(AppModel.today) { SimpleDateFormat("EEEE, d. MMMM", Locale.GERMANY).format(System.currentTimeMillis()) }
    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 18.dp, bottom = 4.dp), verticalAlignment = Alignment.Top) {
        Column(Modifier.weight(1f)) {
            Text(date, style = T.sans(12.5f), color = T.c.mute)
            Text(title, style = T.serif(32, FontWeight.SemiBold), color = T.c.fg, modifier = Modifier.padding(top = 2.dp))
            subtitle?.let { Text(it, style = T.sans(13), color = T.c.mute, modifier = Modifier.padding(top = 2.dp)) }
        }
        ThemeToggle()
    }
}

/** ☀ / ☾ – switches between light and dark (follows the system until you tap it) */
@Composable
fun ThemeToggle() {
    val dark = T.c.dark
    TextButton(onClick = { AppModel.setTheme(if (dark) "light" else "dark") }) {
        Text(if (dark) "☀ Hell" else "☾ Dunkel", style = T.sans(12.5f), color = T.c.mute)
    }
}

@Composable
internal fun Label(text: String) {
    Text(text.uppercase(), style = T.sans(11, FontWeight.SemiBold).copy(letterSpacing = 0.8.sp), color = T.c.faint,
        modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 26.dp, bottom = 8.dp))
}

/** Schicht Habits on Android is "de.bennimlr.habits" (label "Habits"). Never any other habit app (e.g. SkyHabit). */
private const val HABITS_PACKAGE = "de.bennimlr.habits"

internal fun openHabits(ctx: android.content.Context) {
    val pm = ctx.packageManager
    val launch = pm.getLaunchIntentForPackage(HABITS_PACKAGE)
    if (launch != null) ctx.startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    else Toast.makeText(ctx, "Schicht Habits ist auf diesem Handy nicht installiert (habits-APK aus dem Projektordner).", Toast.LENGTH_LONG).show()
}

@Composable
fun TodayScreen() {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val v = AppModel.version
    val feeds = AppModel.feeds
    val today = AppModel.today
    val plan = remember(feeds, today) { Daily.todayPlan() }
    val resurface = remember(v, today) { AppModel.progress.dueResurface(today, 1).firstOrNull() }
    val due = AppModel.dueCards
    val finished = remember(v, plan) { plan.map { Daily.isFinished(it) } }

    LazyColumn(Modifier.fillMaxSize()) {
        item { DayHeader("Heute") }
        item {
            Label("Zuerst")
            if (!AppModel.connected) {
                DueCard("Mit Schicht Habits verbinden", "Dann stehen hier deine fälligen Karten, und Liste und Highlights sind mit dem Mac gleich.", "Verbinden") { nav.push(Screen.Settings) }
            } else if (due == null) {
                DueCard("Karten wiederholen", "Wird gerade gezählt · aus Schicht Habits", "Starten") { openHabits(ctx) }
            } else if (due > 0) {
                DueCard("$due Karte${if (due == 1) "" else "n"} wiederholen", "etwa ${maxOf(1, (due + 1) / 2)} Minuten · aus Schicht Habits", "Starten") { openHabits(ctx) }
            } else {
                DueCard("Keine Karten fällig", "Schicht Habits ist für heute erledigt.", null) {}
            }
            resurface?.let { r -> ResurfaceLine(r) }
            Text("Nur 10 Minuten? Karten, eine alte Markierung, ein kurzer Text →", style = T.sans(13.5f, FontWeight.Medium), color = T.c.accent,
                modifier = Modifier.clickable { nav.push(Screen.Session) }.padding(start = 20.dp, end = 20.dp, top = 12.dp))
            Audio.nowItem?.let { p ->
                Label("Weiterhören")
                DueCard(p.title, p.source + " · Podcast", "Öffnen") { nav.open(p) }
            }
        }
        item { Label("Heute lesen") }
        if (plan.isEmpty()) item { Empty(if (AppModel.fetching) "Lade deine Quellen …" else "Gerade nichts Neues aus deinen Quellen.") }
        plan.firstOrNull()?.let { hero ->
            item(key = "hero" + hero.id) { Hero(hero, finished.getOrElse(0) { false }) }
        }
        if (plan.size > 1) {
            item { Label("Falls noch Zeit ist") }
            plan.drop(1).forEachIndexed { i, f ->
                item(key = "res" + f.id) { PlanRow(f, finished.getOrElse(i + 1) { false }, Daily.format(f)) }
            }
        }
        if (plan.isNotEmpty()) item {
            val all = finished.all { it }
            Text(if (all) "✓ Für heute bist du fertig." else "Nach diesen drei Dingen ist für heute Schluss.",
                style = T.serif(15).copy(fontStyle = FontStyle.Italic), color = if (all) T.c.good else T.c.mute,
                modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 28.dp, bottom = 32.dp))
        }
    }
}

@Composable
private fun DueCard(title: String, subtitle: String, action: String?, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp).clip(RoundedCornerShape(12.dp)).background(T.c.raise)
        .border(1.dp, T.c.line, RoundedCornerShape(12.dp)).padding(start = 16.dp, end = 10.dp, top = 14.dp, bottom = 14.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = T.serif(19, FontWeight.SemiBold), color = T.c.fg)
            Text(subtitle, style = T.sans(13), color = T.c.mute, modifier = Modifier.padding(top = 2.dp))
        }
        if (action != null) Button(onClick = onClick, colors = ButtonDefaults.buttonColors(containerColor = T.c.fg, contentColor = T.c.bg)) { Text(action) }
    }
}

/** One highlight or old list item coming back (3, 10, 30 days) – a single quiet line */
@Composable
private fun ResurfaceLine(r: Progress.Resurface) {
    val nav = LocalNav.current
    val day = AppModel.today
    Column(Modifier.fillMaxWidth().padding(start = 20.dp, end = 12.dp, top = 12.dp)) {
        Row(verticalAlignment = Alignment.Top) {
            Box(Modifier.width(3.dp).height(36.dp).background(T.c.amber))
            Column(Modifier.padding(start = 10.dp).weight(1f).clickable {
                r.highlight?.let { nav.open(findItem(it), it.timestamp) } ?: r.item?.let { nav.open(it) }
            }) {
                val h = r.highlight
                Text(if (h != null) (if (h.quote.isNotEmpty()) "„${h.quote}“" else h.note) else r.item?.title ?: "",
                    style = T.serif(14.5f).copy(fontStyle = FontStyle.Italic), color = T.c.fg, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text("Wiederentdecken · " + (h?.itemTitle ?: r.item?.source ?: ""), style = T.sans(11.5f), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        Row {
            TextButton(onClick = { AppModel.change { it.resurfaceKeep(r, day) } }) { Text("Behalten", style = T.sans(13)) }
            TextButton(onClick = { AppModel.change { it.resurfaceFinish(r) } }) { Text("Archivieren", style = T.sans(13), color = T.c.mute) }
        }
    }
}

private fun stars(f: FeedItem): String? = AppModel.signal(f)?.let { "★ " + String.format(Locale.GERMANY, "%.1f", it) }

@Composable
private fun Hero(f: FeedItem, done: Boolean) {
    val nav = LocalNav.current
    val item = remember(f.id, AppModel.version) { AppModel.learnItem(f) }
    Column(Modifier.fillMaxWidth().clickable { nav.open(item) }.padding(horizontal = 20.dp, vertical = 4.dp)) {
        Text((if (done) "✓ " else "") + f.title, style = T.serif(24, FontWeight.SemiBold).copy(textDecoration = if (done) TextDecoration.LineThrough else null),
            color = if (done) T.c.mute else T.c.fg)
        if (f.summary.isNotBlank()) Text(firstSentence(f.summary), style = T.serif(16), color = T.c.mute, maxLines = 4, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 8.dp))
        Meta(f, listOfNotNull(f.sourceName.substringBefore(" – "), f.minutes?.let { "$it Min" } ?: Daily.format(f)), modifier = Modifier.padding(top = 10.dp))
        Row(Modifier.padding(top = 6.dp)) {
            Button(onClick = { nav.open(item) }, colors = ButtonDefaults.buttonColors(containerColor = T.c.fg, contentColor = T.c.bg)) {
                Text(when { f.isVideo -> "Ansehen"; f.isPodcast -> "Anhören"; else -> "Lesen" })
            }
            Spacer(Modifier.width(4.dp))
            TextButton(onClick = { nav.sheet = item }) { Text("Mehr", color = T.c.mute) }
        }
    }
}

@Composable
internal fun Meta(f: FeedItem, bits: List<String>, modifier: Modifier = Modifier) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        Text(bits.joinToString(" · "), style = T.sans(12.5f), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, false))
        TrustBadge(f.sourceName, f.title, f.link, f.summary, AppModel.learnItem(f).topicId, modifier = Modifier.padding(start = 4.dp))
        stars(f)?.let { Text(" · $it", style = T.sans(12.5f), color = T.c.amber) }
        if (f.paid) { Spacer(Modifier.width(6.dp)); AboBadge() }
    }
}

/** Title left, "Quelle · Format · Min" under it – a quiet row, long-press for the details */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
internal fun PlanRow(f: FeedItem, done: Boolean, kind: String, trailing: String? = null) {
    val nav = LocalNav.current
    val item = remember(f.id, AppModel.version) { AppModel.learnItem(f) }
    Column(Modifier.fillMaxWidth().combinedClickable(onClick = { nav.open(item) }, onLongClick = { nav.sheet = item })
        .padding(horizontal = 20.dp, vertical = 12.dp)) {
        Text((if (done) "✓ " else "") + f.title, style = T.serif(17, FontWeight.Medium).copy(textDecoration = if (done) TextDecoration.LineThrough else null),
            color = if (done) T.c.mute else T.c.fg, maxLines = 3, overflow = TextOverflow.Ellipsis)
        Meta(f, listOfNotNull(f.sourceName.substringBefore(" – "), kind, f.minutes?.let { "$it Min" }, trailing), modifier = Modifier.padding(top = 4.dp))
    }
    Box(Modifier.padding(horizontal = 20.dp)) { Hairline() }
}

/** Bibliothek: everything that is not "today" – your list, highlights, browsing your sources, what is done */
@Composable
fun LibraryScreen() {
    val nav = LocalNav.current
    val v = AppModel.version
    var tab by rememberSaveable { mutableIntStateOf(0) }
    val list = remember(v, tab) {
        when (tab) {
            0 -> AppModel.progress.items().filter { it.status == ItemStatus.QUEUED || it.status == ItemStatus.IN_PROGRESS }.sortedByDescending { it.updatedAt }
            3 -> AppModel.progress.items().filter { it.status == ItemStatus.DONE || it.status == ItemStatus.ARCHIVED }.sortedByDescending { it.updatedAt }
            else -> emptyList()
        }
    }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 4.dp, top = 18.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Bibliothek", style = T.serif(32, FontWeight.SemiBold), color = T.c.fg, modifier = Modifier.weight(1f))
            ThemeToggle()
            IconButton(onClick = { nav.push(Screen.Settings) }) { Icon(Icons.Filled.Settings, "Einstellungen", tint = T.c.mute) }
        }
        Segmented(listOf("Später", "Highlights", "Stöbern", "Erledigt"), tab) { tab = it }
        Hairline()
        when (tab) {
            1 -> HighlightsList()
            2 -> InboxScreen(embedded = true)
            else -> LazyColumn(Modifier.fillMaxSize()) {
                if (list.isEmpty()) item { Empty(if (tab == 0) "Noch nichts für später. Tippe ＋ bei einem Eintrag oder teile einen Link an SmartAF." else "Noch nichts erledigt.") }
                items(list, key = { it.id }) { ItemRow(it, extra = progressText(it) ?: if (it.status == ItemStatus.ARCHIVED) "archiviert" else null) }
                if (tab == 0) item {
                    Row(Modifier.horizontalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, top = 18.dp, bottom = 24.dp)) {
                        Pill("Themen", false) { nav.push(Screen.Topics) }
                        Pill("Quellen", false) { nav.push(Screen.Sources) }
                        Pill("In Videos suchen", false) { nav.push(Screen.VideoSearch) }
                    }
                }
            }
        }
    }
}

/** In settings: Hell · Dunkel · wie das System */
@Composable
fun ThemeChoice() {
    val modes = listOf("light" to "Hell", "dark" to "Dunkel", "system" to "Wie das System")
    Segmented(modes.map { it.second }, modes.indexOfFirst { it.first == AppModel.themeMode }.coerceAtLeast(0)) { AppModel.setTheme(modes[it].first) }
}



/** "Ich habe 10 Minuten" (as on the Mac, Core TenMinutes): your due cards, one older highlight of yours to reflect on, one short read.
 *  Everything shown is your own cards / highlights or original sources; the reflection question is a fixed template. */
@Composable
fun SessionScreen() {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val today = AppModel.today
    val highlight = remember(today) {
        val older = AppModel.progress.highlights().filter { it.created.isNotEmpty() && DayKey.diffDays(today, it.created) >= 3 }.sortedBy { it.created }
        if (older.isEmpty()) null else older[Math.abs(DayKey.diffDays(today, "2026-01-01")) % minOf(older.size, 5)]
    }
    val read = remember(today) {
        AppModel.inboxItems().filter { !it.isVideo && !it.isPodcast && (it.minutes ?: 99) <= 3 }
            .maxByOrNull { AppModel.signal(it) ?: 2.5 }
    }
    var step by rememberSaveable { mutableIntStateOf(0) }
    var left by rememberSaveable { mutableIntStateOf(600) }
    LaunchedEffect(Unit) { while (left > 0) { kotlinx.coroutines.delay(1000); left-- } }
    val due = AppModel.dueCards ?: 0
    val steps = listOfNotNull("cards".takeIf { due > 0 }, "reflect".takeIf { highlight != null }, "read".takeIf { read != null })
    Column(Modifier.fillMaxSize()) {
        TopBar("10 Minuten", onBack = { nav.pop() }) {
            Text(if (left > 0) "noch %d:%02d".format(left / 60, left % 60) else "Zeit um", style = T.sans(13), color = if (left > 0) T.c.mute else T.c.amber,
                modifier = Modifier.padding(end = 16.dp))
        }
        Hairline()
        Column(Modifier.padding(20.dp)) {
            if (steps.isEmpty() || step >= steps.size) {
                Text(if (steps.isEmpty()) "Gerade gibt es nichts für eine Session: keine fälligen Karten, keine ältere Markierung, kein kurzer Text." else "✓ Fertig für heute.",
                    style = T.serif(19), color = T.c.fg)
                TextButton(onClick = { nav.pop() }) { Text("Zurück") }
                return@Column
            }
            Text("SCHRITT ${step + 1} VON ${steps.size}", style = T.sans(11, FontWeight.SemiBold), color = T.c.faint)
            Spacer(Modifier.height(10.dp))
            when (steps[step]) {
                "cards" -> {
                    Text("$due Karte${if (due == 1) "" else "n"} wiederholen", style = T.serif(22, FontWeight.SemiBold), color = T.c.fg)
                    Text("In Schicht Habits, danach hierher zurück.", style = T.sans(14), color = T.c.mute, modifier = Modifier.padding(top = 6.dp))
                    Row(Modifier.padding(top = 16.dp)) {
                        Button(onClick = { openHabits(ctx) }) { Text("Karten öffnen") }
                        TextButton(onClick = { step++ }) { Text("Weiter") }
                    }
                }
                "reflect" -> highlight?.let { h ->
                    Text("Eine Markierung von dir", style = T.sans(13), color = T.c.mute)
                    Text("„${h.quote}“", style = T.serif(18), color = T.c.fg, modifier = Modifier.padding(top = 8.dp))
                    if (h.note.isNotBlank()) Text(h.note, style = T.sans(14), color = T.c.mute, modifier = Modifier.padding(top = 8.dp))
                    Text("${h.source} · ${h.created}", style = T.sans(12), color = T.c.faint, modifier = Modifier.padding(top = 6.dp))
                    Text("Was davon stimmt für dich heute noch – und wo hast du es seitdem gebraucht?", style = T.serif(16).copy(fontStyle = FontStyle.Italic),
                        color = T.c.accent, modifier = Modifier.padding(top = 18.dp))
                    TextButton(onClick = { step++ }, modifier = Modifier.padding(top = 12.dp)) { Text("Weiter") }
                }
                else -> read?.let { f ->
                    Text("Kurz lesen", style = T.sans(13), color = T.c.mute)
                    Text(f.title, style = T.serif(20, FontWeight.SemiBold), color = T.c.fg, modifier = Modifier.padding(top = 6.dp))
                    Text("${f.sourceName} · ${f.minutes ?: 3} Min", style = T.sans(12.5f), color = T.c.mute, modifier = Modifier.padding(top = 4.dp))
                    Row(Modifier.padding(top = 16.dp)) {
                        Button(onClick = { nav.open(AppModel.learnItem(f)) }) { Text("Lesen") }
                        TextButton(onClick = { step++ }) { Text("Fertig") }
                    }
                }
            }
        }
    }
}


/** Search across the transcripts of every video watched on this phone; a hit plays from about 5 seconds before the line */
@Composable
fun VideoSearchScreen() {
    val nav = LocalNav.current
    var query by rememberSaveable { mutableStateOf("") }
    val hits = remember(query) { runCatching { AppModel.searchTranscripts(query) }.getOrElse { emptyList() } }
    Column(Modifier.fillMaxSize()) {
        TopBar("In Videos suchen", onBack = { nav.pop() })
        OutlinedTextField(query, { query = it }, placeholder = { Text("Begriff, z. B. Photosynthese") }, singleLine = true,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp))
        LazyColumn(Modifier.fillMaxSize()) {
            if (query.trim().length >= 3 && hits.isEmpty()) item { Empty("Nichts gefunden. Gesucht wird in den Transkripten der Videos, die du hier schon geöffnet hast.") }
            if (query.trim().length < 3) item { Empty("Durchsucht die Transkripte aller Videos, die du schon geöffnet hast, und springt direkt zur Stelle.") }
            items(hits, key = { it.id + it.start }) { h ->
                Column(Modifier.fillMaxWidth().clickable {
                    val item = AppModel.progress.item(h.id) ?: AppModel.feedItem(h.id)?.let { AppModel.learnItem(it) }
                        ?: LearnItem(h.id, h.title, h.source, "youtube", "video", h.id, null, null, ItemStatus.NEW, AppModel.today, 0.0, false, 0.0)
                    nav.open(item, maxOf(0.0, h.start - 5), clip = true)
                }.padding(horizontal = 20.dp, vertical = 10.dp)) {
                    Text("%d:%02d · %s".format((h.start / 60).toInt(), (h.start % 60).toInt(), h.title), style = T.sans(12.5f, FontWeight.Medium), color = T.c.accent,
                        maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(h.text, style = T.serif(15), color = T.c.fg, maxLines = 3, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 3.dp))
                }
                Hairline()
            }
        }
    }
}

/** Daily goal: things learned today (news "Gelesen" does not count) */
const val DAILY_GOAL = 3

/**
 * Learning first: a slim strip above the news (and on Heute) with the day's goal, due cards,
 * "Weiterlesen" (what you started) and the 10-minute session.
 */
@Composable
fun LearnStrip() {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val v = AppModel.version
    val today = AppModel.today
    val learned = remember(v, today) { AppModel.progress.learnedOn(today) }
    val cont = remember(v) {
        AppModel.progress.items().filter { it.status == ItemStatus.IN_PROGRESS && it.topicId != "news" }.maxByOrNull { it.updatedAt }
    } ?: Audio.nowItem
    val due = AppModel.dueCards
    Column(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 4.dp, bottom = 8.dp)) {
            Text(if (learned >= DAILY_GOAL) "Heute gelernt: $learned ✓" else "Heute gelernt: $learned von $DAILY_GOAL",
                style = T.sans(13, FontWeight.SemiBold), color = if (learned >= DAILY_GOAL) T.c.good else T.c.fg)
            Spacer(Modifier.width(10.dp))
            for (i in 0 until DAILY_GOAL) Box(Modifier.padding(end = 4.dp).size(8.dp).clip(RoundedCornerShape(4.dp))
                .background(if (i < learned) T.c.good else T.c.line))
        }
        Row(Modifier.horizontalScroll(rememberScrollState())) {
            if (AppModel.connected && (due == null || due > 0)) {
                StripButton(if (due == null) "Karten" else "$due Karte${if (due == 1) "" else "n"}", "wiederholen") { openHabits(ctx) }
            }
            cont?.let { c -> StripButton("Weiterlesen", c.title) { nav.open(c, c.progress.takeIf { c.format == "video" && it > 5 }) } }
            StripButton("10 Minuten", "lernen") { nav.push(Screen.Session) }
        }
    }
}

@Composable
private fun StripButton(title: String, sub: String, onClick: () -> Unit) {
    Column(Modifier.padding(end = 8.dp).widthIn(max = 220.dp).clip(RoundedCornerShape(10.dp)).background(T.c.raise)
        .border(1.dp, T.c.line, RoundedCornerShape(10.dp)).clickable(onClick = onClick).padding(horizontal = 12.dp, vertical = 8.dp)) {
        Text(title, style = T.sans(13.5f, FontWeight.SemiBold), color = T.c.accent, maxLines = 1)
        Text(sub, style = T.sans(12), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
