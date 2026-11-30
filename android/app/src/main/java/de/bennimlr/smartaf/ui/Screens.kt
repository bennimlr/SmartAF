package de.bennimlr.smartaf.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import de.bennimlr.smartaf.*
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Locale


private val budgets = listOf(0 to "egal", 5 to "< 5 Min", 15 to "15 Min", 30 to "30 Min", 60 to "Deep Dive")

private fun fits(minutes: Int?, budget: Int) = when (budget) { 0 -> true; 60 -> minutes != null && minutes >= 15; else -> minutes != null && minutes <= budget }

/** "Dein Tag": a few picks across different topics from the inbox (rules only: your stars, freshness, one per topic) */
fun dayPicks(inbox: List<FeedItem>, limit: Int = 5): List<FeedItem> {
    val topics = mutableSetOf<String>()
    val sources = mutableSetOf<String>()
    val out = mutableListOf<FeedItem>()
    for (f in inbox) {
        val t = AppModel.topicOf(f) ?: "other"
        if (t in topics || f.sourceName in sources) continue
        out += f; topics += t; sources += f.sourceName
        if (out.size >= limit) break
    }
    return out
}

fun progressText(it: LearnItem): String? = when {
    it.format == "video" || it.format == "podcast" -> if (it.progress > 5) "bei ${Transcript.clock(it.progress)}" else null
    it.progress > 0.02 -> "${(it.progress * 100).toInt()} %"
    else -> null
}

fun findItem(h: Highlight): LearnItem = AppModel.progress.item(h.itemId) ?: AppModel.feedItem(h.itemId)?.let { AppModel.learnItem(it) }
    ?: LearnItem(h.itemId, h.itemTitle, h.source, if (h.format == "video") "youtube" else "feed", h.format, h.url, null, h.topicId,
        ItemStatus.NEW, h.created, 0.0, false, 0.0)

/** Inbox like the Mac: everything new from your non-news sources, by signal; quick filters on top */
@Composable
fun InboxScreen(embedded: Boolean = false) {
    val v = AppModel.version
    val feeds = AppModel.feeds
    var budget by remember { mutableIntStateOf(0) }
    var kind by remember { mutableStateOf("alle") }
    var topic by remember { mutableStateOf<String?>(null) }
    var highSignal by remember { mutableStateOf(false) }
    val all = remember(v, feeds) { AppModel.inboxItems() }
    val shown = remember(all, budget, kind, topic, highSignal) {
        all.filter { fits(it.minutes, budget) }
            .filter { when (kind) { "text" -> !it.isVideo && !it.isPodcast; "video" -> it.isVideo; "audio" -> it.isPodcast; else -> true } }
            .filter { topic == null || AppModel.topicOf(it) == topic }
            .filter { !highSignal || (AppModel.signal(it) ?: 0.0) >= 4.0 }
    }
    val minutes = remember(shown) { shown.sumOf { it.minutes ?: 0 } }
    LazyColumn(Modifier.fillMaxSize()) {
        item {
            val summary = "${shown.size} von ${all.size} passen · zusammen ${if (minutes >= 120) "${minutes / 60} Std" else "$minutes Min"}"
            if (embedded) Text("Neues aus deinen Quellen, nach deinen Sternen · $summary", style = T.sans(13), color = T.c.mute, modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 10.dp, bottom = 4.dp))
            else PageTitle("Inbox", summary)
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 4.dp)) {
                for ((k, label) in listOf("alle" to "Alles", "text" to "Lesen", "video" to "Videos", "audio" to "Podcasts")) Pill(label, kind == k) { kind = k }
            }
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 4.dp)) {
                for ((b, label) in budgets) Pill(label, budget == b) { budget = b }
                Pill("★ 4+", highSignal) { highSignal = !highSignal }
            }
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 4.dp)) {
                Pill("Alle Themen", topic == null) { topic = null }
                for (t in Catalog.topics.filter { it.id != "news" }) Pill(t.emoji + " " + t.name.substringBefore(" "), topic == t.id) { topic = if (topic == t.id) null else t.id }
            }
            Hairline()
        }
        if (shown.isEmpty()) item { Empty(if (all.isEmpty()) (if (AppModel.fetching) "Lade …" else "Alles gesichtet. Neues kommt von deinen Quellen.") else "Nichts passt zum Filter.") }
        items(shown.take(150), key = { it.id }) { f -> ItemRow(AppModel.learnItem(f), f.published, f.summary, extra = AppModel.signal(f)?.let { "★ %.1f".format(it) }) }
        item { Spacer(Modifier.height(24.dp)) }
    }
}

@Composable
fun TopicsScreen() {
    val nav = LocalNav.current
    val v = AppModel.version
    val feeds = AppModel.feeds
    val counts = remember(v, feeds) {
        val entries = AppModel.enabledSources()
        Catalog.topics.associate { t -> t.id to entries.filter { it.topicId == t.id }.sumOf { feeds[it.source.id]?.count { f -> AppModel.progress.status(f.id) == ItemStatus.NEW } ?: 0 } }
    }
    Column(Modifier.fillMaxSize()) {
        TopBar("Themen", onBack = { nav.pop() })
        LazyColumn(Modifier.fillMaxSize()) {
            items(Catalog.topics, key = { it.id }) { t ->
                Row(Modifier.fillMaxWidth().clickable { nav.push(if (t.id == Markets.TOPIC) Screen.Markets else Screen.Topic(t.id)) }.padding(horizontal = 20.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(t.emoji, style = T.sans(20), modifier = Modifier.width(38.dp))
                    Column(Modifier.weight(1f)) {
                        Text(t.name, style = T.serif(17, FontWeight.Medium), color = T.c.fg)
                        Text(t.blurb, style = T.sans(13), color = T.c.mute)
                    }
                    Text("${counts[t.id] ?: 0}", style = T.mono(12), color = T.c.faint)
                }
                Hairline()
            }
        }
    }
}

@Composable
fun TopicScreen(id: String) {
    val nav = LocalNav.current
    val topic = Catalog.topic(id) ?: return
    val v = AppModel.version
    val feeds = AppModel.feeds
    var kind by remember { mutableStateOf("alle") }
    var source by remember { mutableStateOf<String?>(null) }
    val sources = remember(v) { AppModel.enabledSources().filter { it.topicId == id } }
    val list = remember(v, feeds, kind, source) {
        sources.filter { source == null || it.source.id == source }.flatMap { feeds[it.source.id] ?: emptyList() }
            .filter { !AppModel.progress.status(it.id).hidden }
            .filter { when (kind) { "text" -> !it.isVideo && !it.isPodcast; "video" -> it.isVideo; "audio" -> it.isPodcast; else -> true } }
            .distinctBy { it.id }.sortedByDescending { it.published ?: 0L }.take(150)
    }
    Column(Modifier.fillMaxSize()) {
        TopBar(topic.emoji + " " + topic.name, onBack = { nav.pop() })
        LazyColumn(Modifier.fillMaxSize()) {
            item {
                Text(topic.blurb, style = T.serif(15), color = T.c.mute, modifier = Modifier.padding(start = 20.dp, end = 20.dp, top = 12.dp))
                Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 10.dp)) {
                    for ((k, label) in listOf("alle" to "Alles", "text" to "Lesen", "video" to "Videos", "audio" to "Podcasts")) Pill(label, kind == k) { kind = k }
                }
                Row(Modifier.horizontalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, bottom = 6.dp)) {
                    Pill("Alle Quellen", source == null) { source = null }
                    for (e in sources) Pill(e.source.name, source == e.source.id) { source = if (source == e.source.id) null else e.source.id }
                }
                Hairline()
            }
            if (list.isEmpty()) item { Empty(if (AppModel.fetching) "Lade …" else "Hier ist gerade nichts. Unter Bibliothek → Einstellungen → Quellen kannst du welche einschalten.") }
            items(list, key = { it.id }) { f -> ItemRow(AppModel.learnItem(f), f.published, f.summary) }
        }
    }
}

@Composable
fun HighlightsList() {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val v = AppModel.version
    var query by remember { mutableStateOf("") }
    var editing by remember { mutableStateOf<Highlight?>(null) }
    var info by remember { mutableStateOf<String?>(null) }
    val list = remember(v, query) {
        val q = query.trim().lowercase()
        AppModel.progress.highlights().filter { q.isEmpty() || listOf(it.quote, it.note, it.itemTitle, it.source).any { s -> s.lowercase().contains(q) } }
    }
    LazyColumn(Modifier.fillMaxSize()) {
        item {
            Text("${list.size} Stellen mit deinen eigenen Worten", style = T.sans(13), color = T.c.mute, modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp))
            OutlinedTextField(query, { query = it }, placeholder = { Text("Suchen in Zitat, Notiz, Titel") }, singleLine = true,
                leadingIcon = { Icon(Icons.Filled.Search, null) }, modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 6.dp))
            info?.let { Text(it, style = T.sans(13), color = T.c.good, modifier = Modifier.padding(horizontal = 20.dp)) }
        }
        if (list.isEmpty()) item { Empty("Markiere beim Lesen eine Stelle oder merk dir einen Moment in einem Video oder Podcast.") }
        items(list, key = { it.id }) { h ->
            Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp)) {
                Row {
                    Box(Modifier.width(3.dp).heightIn(min = 24.dp).background(T.c.amber))
                    Column(Modifier.padding(start = 12.dp).weight(1f)) {
                        if (h.quote.isNotEmpty()) Text("„${h.quote}“", style = T.serif(16).copy(fontStyle = FontStyle.Italic), color = T.c.fg)
                        h.timestamp?.let { Text("bei ${Transcript.clock(it)}", style = T.mono(12), color = T.c.amber) }
                        Text(h.note, style = T.sans(14), color = T.c.fg, modifier = Modifier.padding(top = 6.dp))
                        Text("${h.itemTitle} · ${h.source} · ${h.created}", style = T.sans(12), color = T.c.mute, modifier = Modifier.padding(top = 6.dp))
                    }
                }
                Row(Modifier.padding(start = 6.dp)) {
                    TextButton(onClick = { nav.open(findItem(h), h.timestamp) }) { Text("Öffnen") }
                    TextButton(onClick = { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(h.sourceLink))) }) { Text("Original") }
                    TextButton(onClick = { editing = h }) { Text("Notiz") }
                    TextButton(onClick = {
                        scope.launch {
                            val text = (if (h.quote.isNotEmpty()) "„${h.quote}“\n\n" else "") + h.note
                            info = if (AppModel.saveToInbox(text, h.sourceLink, h.format == "video")) "In der Schicht-Habits-Inbox – wird dort zur Karte." else "Nicht verbunden oder offline."
                        }
                    }) { Text("→ Karte") }
                }
            }
            Hairline()
        }
    }
    editing?.let { h ->
        var note by remember(h.id) { mutableStateOf(h.note) }
        AlertDialog(onDismissRequest = { editing = null },
            title = { Text("Notiz") },
            text = { OutlinedTextField(note, { note = it }, minLines = 3) },
            confirmButton = { TextButton(onClick = { if (note.trim().length >= Highlights.MIN_NOTE) { AppModel.change { it.updateNote(h, note) }; editing = null } }) { Text("Sichern") } },
            dismissButton = { TextButton(onClick = { AppModel.change { it.deleteHighlight(h) }; editing = null }) { Text("Löschen", color = MaterialTheme.colorScheme.error) } })
    }
}

@Composable
fun SettingsScreen() {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var code by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
    TopBar("Einstellungen", onBack = { nav.pop() })
    LazyColumn(Modifier.fillMaxSize()) {
        item {
            Section("Darstellung")
            ThemeChoice()
            Section("Sync mit dem Mac")
            Column(Modifier.padding(horizontal = 20.dp)) {
                if (AppModel.connected) {
                    Text(AppModel.syncState, style = T.sans(15), color = T.c.fg)
                    Text("Liste, Fortschritt, Highlights, Bewertungen und Quellen laufen über dein Schicht-Habits-Konto – dieselben Daten wie in SmartAF auf dem Mac.",
                        style = T.sans(13), color = T.c.mute, modifier = Modifier.padding(top = 4.dp))
                    Row(Modifier.padding(top = 8.dp)) {
                        Button(onClick = { scope.launch { AppModel.sync() } }) { Text("Jetzt synchronisieren") }
                        TextButton(onClick = { AppModel.disconnect() }) { Text("Trennen", color = T.c.mute) }
                    }
                } else {
                    Text("Öffne Schicht Habits → Profil → „SmartAF verbinden“, kopiere den Code und füge ihn hier ein (derselbe Code wie auf dem Mac).",
                        style = T.sans(14), color = T.c.fg)
                    OutlinedTextField(code, { code = it }, placeholder = { Text("smartaf:…") }, singleLine = true, modifier = Modifier.fillMaxWidth().padding(top = 8.dp))
                    error?.let { Text(it, style = T.sans(13), color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(top = 4.dp)) }
                    Row(Modifier.padding(top = 8.dp)) {
                        Button(enabled = !busy && code.isNotBlank(), onClick = { busy = true; scope.launch { error = AppModel.connect(code); busy = false } }) { Text(if (busy) "Verbinde …" else "Verbinden") }
                    }
                }
            }
            Section("Entdecken")
            MoreRow("Themen", "Alle 12 Themen mit ihren Quellen") { nav.push(Screen.Topics) }
            Section("Inhalte")
            MoreRow("Quellen", "Ein- und ausschalten, eigene hinzufügen (RSS, @YouTube, Podcast)") { nav.push(Screen.Sources) }
            MoreRow("Feeds neu laden", if (AppModel.lastFetch > 0) "Zuletzt ${ago(AppModel.lastFetch)}" else "Noch nie") { AppModel.refreshFeeds() }
            val crash = remember { runCatching { java.io.File(ctx.filesDir, "crash.txt").takeIf { it.exists() }?.readText() }.getOrNull() }
            if (crash != null) {
                Section("Letzter Absturz")
                Text(crash.lines().take(8).joinToString("\n"), style = T.mono(11), color = T.c.mute, modifier = Modifier.padding(horizontal = 20.dp))
                Row(Modifier.padding(horizontal = 12.dp)) {
                    TextButton(onClick = { ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, crash), null)) }) { Text("Teilen") }
                    TextButton(onClick = { java.io.File(ctx.filesDir, "crash.txt").delete() }) { Text("Löschen", color = T.c.mute) }
                }
            }
            Section("Über")
            Text("SmartAF für Android · ${BuildConfigInfo.version(ctx)}\nNur von Menschen gemachte Quellen. Nichts wird generiert: Sortierung nach einfachen Regeln und deinen Sternen, direkt auf dem Handy.",
                style = T.sans(13), color = T.c.mute, modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp))
            Spacer(Modifier.height(32.dp))
        }
    }
    }
}

object BuildConfigInfo {
    fun version(ctx: android.content.Context): String = try { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName ?: "" } catch (_: Exception) { "" }
}

@Composable
private fun MoreRow(title: String, subtitle: String, onClick: () -> Unit) {
    Column(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 20.dp, vertical = 12.dp)) {
        Text(title, style = T.sans(16, FontWeight.Medium), color = T.c.fg)
        Text(subtitle, style = T.sans(13), color = T.c.mute)
    }
    Hairline()
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SourcesScreen() {
    val nav = LocalNav.current
    val scope = rememberCoroutineScope()
    val v = AppModel.version
    val entries = remember(v) { AppModel.entries() }
    var adding by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        TopBar("Quellen", onBack = { nav.pop() }) {
            IconButton(onClick = { adding = true }) { Icon(Icons.Filled.Add, "Quelle hinzufügen", tint = T.c.accent) }
        }
        LazyColumn(Modifier.fillMaxSize()) {
            for (t in Catalog.topics) {
                val list = entries.filter { it.topicId == t.id }
                if (list.isEmpty()) continue
                item(key = "t" + t.id) { Section(t.emoji + " " + t.name) }
                items(list, key = { t.id + it.source.id }) { e ->
                    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 12.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(e.source.name, style = T.sans(15), color = if (e.enabled) T.c.fg else T.c.mute)
                            Text(listOfNotNull(when (e.source.kind) { "youtube" -> "YouTube"; "podcast" -> "Podcast"; else -> "Feed" }, e.source.language.uppercase(),
                                if (e.source.paid) "Abo" else null, if (!e.builtIn) "eigene" else null).joinToString(" · "), style = T.sans(12), color = T.c.mute)
                        }
                        if (!e.builtIn) IconButton(onClick = { AppModel.change { it.removeOwnSource(e.source.id) } }) { Icon(Icons.Filled.Delete, "Entfernen", tint = T.c.faint) }
                        Switch(checked = e.enabled, onCheckedChange = { on -> AppModel.change { it.setEnabled(e.source, on) } })
                    }
                }
            }
            item { Spacer(Modifier.height(32.dp)) }
        }
    }
    if (adding) {
        var input by remember { mutableStateOf("") }
        var topic by remember { mutableStateOf(Catalog.topics.first().id) }
        var podcast by remember { mutableStateOf(false) }
        var error by remember { mutableStateOf<String?>(null) }
        var busy by remember { mutableStateOf(false) }
        var expanded by remember { mutableStateOf(false) }
        AlertDialog(onDismissRequest = { adding = false },
            title = { Text("Quelle hinzufügen") },
            text = {
                Column {
                    OutlinedTextField(input, { input = it }, placeholder = { Text("Feed-Link, @YouTube-Kanal oder Podcast-Feed") }, singleLine = true)
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 6.dp)) {
                        Checkbox(podcast, { podcast = it }); Text("Podcast", style = T.sans(14))
                    }
                    ExposedDropdownMenuBox(expanded, { expanded = it }) {
                        OutlinedTextField(Catalog.topic(topic)?.name ?: "", {}, readOnly = true, label = { Text("Thema") },
                            modifier = Modifier.menuAnchor(MenuAnchorType.PrimaryNotEditable).fillMaxWidth())
                        ExposedDropdownMenu(expanded, { expanded = false }) {
                            for (t in Catalog.topics) DropdownMenuItem(text = { Text(t.emoji + " " + t.name) }, onClick = { topic = t.id; expanded = false })
                        }
                    }
                    error?.let { Text(it, color = MaterialTheme.colorScheme.error, style = T.sans(13), modifier = Modifier.padding(top = 6.dp)) }
                }
            },
            confirmButton = {
                TextButton(enabled = !busy, onClick = {
                    busy = true
                    scope.launch {
                        val (s, err) = AppModel.probeSource(input, podcast)
                        busy = false
                        if (s != null) {
                            if (AppModel.entries().any { it.source.id == s.id }) error = "Diese Quelle gibt es schon."
                            else { AppModel.change { it.addSource(topic, s) }; adding = false; AppModel.refreshFeeds() }
                        } else error = err
                    }
                }) { Text(if (busy) "Prüfe …" else "Hinzufügen") }
            },
            dismissButton = { TextButton(onClick = { adding = false }) { Text("Abbrechen") } })
    }
}
