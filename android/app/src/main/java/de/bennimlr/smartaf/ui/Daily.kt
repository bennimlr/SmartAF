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

    /** At most 3 stories (what several outlets report, duplicates only once) and 2 background pieces */
    fun newsPlan(): NewsPlan {
        val saved = AppModel.dayList("news")
        val savedBg = AppModel.dayList("news-bg")
        if (!saved.isNullOrEmpty()) return NewsPlan(saved, savedBg ?: emptyList(), countsFor(saved))
        val built = News.build(AppModel.newsItems(), worthwhileOnly = true)
        val stories = (built.top.map { it.lead } + built.rest).take(3)
        if (stories.isEmpty()) return NewsPlan(emptyList(), emptyList(), emptyMap())
        val today = todayPlan().map { it.id }.toSet()
        val keys = stories.map { Contrast.keywords(it.title + " " + it.summary.take(200)) }
        val candidates = AppModel.inboxItems().filter { it.id !in today && !it.isVideo }
        val related = candidates.map { c -> c to keys.maxOf { k -> Contrast.similarity(k, Contrast.keywords(c.title + " " + c.summary.take(200))) } }
            .filter { it.second >= 0.06 }.sortedByDescending { it.second }.map { it.first }
        val deep = candidates.filter { (it.minutes ?: 0) >= 10 || it.isPodcast }
        val bg = (related + deep).distinctBy { it.id }.distinctBy { it.sourceName }.take(2)
        AppModel.saveDayList("news", stories)
        AppModel.saveDayList("news-bg", bg)
        return NewsPlan(stories, bg, countsFor(stories))
    }

    /** How many outlets carry each story (for "3 Quellen") */
    private fun countsFor(stories: List<FeedItem>): Map<String, Int> {
        val pool = AppModel.newsItems()
        return stories.associate { s -> s.id to (Contrast.others(s, pool, 20).map { Contrast.outlet(it.sourceName) } + Contrast.outlet(s.sourceName)).distinct().size }
    }

    /** True while one of today's stories has not been opened yet – the small amber dot on "News" */
    fun newsPending(): Boolean = AppModel.dayList("news")?.any { !AppModel.seen(it.id) && !finished(it.id) }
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
private fun Label(text: String) {
    Text(text.uppercase(), style = T.sans(11, FontWeight.SemiBold).copy(letterSpacing = 0.8.sp), color = T.c.faint,
        modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 26.dp, bottom = 8.dp))
}

private fun openHabits(ctx: android.content.Context) {
    val pm = ctx.packageManager
    val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
    val found = runCatching { pm.queryIntentActivities(launcher, 0) }.getOrNull()?.firstOrNull {
        val label = it.loadLabel(pm).toString().lowercase()
        label.contains("schicht") || (label.contains("habit") && it.activityInfo.packageName != ctx.packageName)
    }
    if (found != null) {
        ctx.startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
            .setClassName(found.activityInfo.packageName, found.activityInfo.name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    } else Toast.makeText(ctx, "Schicht Habits ist auf diesem Handy nicht installiert.", Toast.LENGTH_SHORT).show()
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
private fun Meta(f: FeedItem, bits: List<String>, modifier: Modifier = Modifier) {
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
private fun PlanRow(f: FeedItem, done: Boolean, kind: String, trailing: String? = null) {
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

@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
fun NewsTodayScreen() {
    val nav = LocalNav.current
    val v = AppModel.version
    val feeds = AppModel.feeds
    val today = AppModel.today
    val plan = remember(feeds, today) { Daily.newsPlan() }
    val minutes = remember(plan) { plan.stories.size + plan.background.sumOf { minOf(it.minutes ?: 3, 4) } }
    val stand = if (AppModel.lastFetch > 0) "Stand ${Daily.clock(AppModel.lastFetch)} · etwa ${maxOf(2, minutes)} Min" else null

    LazyColumn(Modifier.fillMaxSize()) {
        item { DayHeader("News", stand) }
        if (plan.stories.isEmpty()) item {
            Empty(if (AppModel.fetching) "Lade die Nachrichten …" else "Gerade keine Meldungen. Unter Bibliothek → Einstellungen → Quellen kannst du Nachrichtenquellen einschalten.")
        }
        if (plan.stories.isNotEmpty()) item { Label("Das Wichtigste heute") }
        plan.stories.forEachIndexed { i, f ->
            item(key = "st" + f.id) {
                val item = remember(f.id, v) { AppModel.learnItem(f) }
                val read = remember(f.id, v) { AppModel.seen(f.id) || Daily.isFinished(f) }
                val outlets = plan.counts[f.id] ?: 1
                Column(Modifier.fillMaxWidth().combinedClickable(onClick = { nav.open(item) }, onLongClick = { nav.sheet = item })
                    .padding(horizontal = 20.dp, vertical = if (i == 0) 8.dp else 12.dp)) {
                    Text(f.title, style = if (i == 0) T.serif(23, FontWeight.SemiBold) else T.serif(17.5f, FontWeight.Medium),
                        color = if (read) T.c.mute else T.c.fg, maxLines = 4, overflow = TextOverflow.Ellipsis)
                    if (i == 0 && f.summary.isNotBlank()) Text(firstSentence(f.summary), style = T.serif(15.5f), color = T.c.mute, maxLines = 4,
                        overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 6.dp))
                    Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                        val bits = listOfNotNull(f.sourceName.substringBefore(" – "), Daily.clock(f.published).ifEmpty { null },
                            if (outlets > 1) "$outlets Quellen" else null)
                        Text(bits.joinToString(" · ") + " · ", style = T.sans(12.5f), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f, false))
                        Text(Daily.until(f, 2).removePrefix("aktuell "), style = T.sans(12.5f), color = T.c.amber, maxLines = 1)
                        TrustBadge(f.sourceName, f.title, f.link, f.summary, item.topicId, outlets, modifier = Modifier.padding(start = 4.dp))
                        if (read) Text("  ✓", style = T.sans(12.5f), color = T.c.good)
                    }
                }
                Box(Modifier.padding(horizontal = 20.dp)) { Hairline() }
            }
        }
        if (plan.background.isNotEmpty()) {
            item { Label("Hintergrund") }
            items(plan.background, key = { "bg" + it.id }) { f ->
                PlanRow(f, Daily.isFinished(f), Daily.format(f), Daily.until(f, 7).removePrefix("aktuell "))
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
            Text("Doppelte Meldungen erscheinen nur einmal, jede läuft von selbst ab. Andere Sichten findest du im Artikel unter ◐.",
                style = T.sans(12), color = T.c.faint, modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 10.dp))
            TextButton(onClick = { nav.push(Screen.AllNews) }, modifier = Modifier.padding(start = 8.dp, top = 4.dp, bottom = 24.dp)) {
                Text("Alle Meldungen der letzten Tage", style = T.sans(13), color = T.c.mute)
            }
        }
    }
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

