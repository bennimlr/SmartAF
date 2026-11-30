package de.bennimlr.smartaf.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.ExperimentalLayoutApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import de.bennimlr.smartaf.*
import kotlinx.coroutines.launch

/**
 * "Börse & Wirtschaft" (same as the Mac's MarketsPage): the learning path with specialist sources and the newest
 * business news, each headline linked to the module that explains its terms. Progress syncs via the item ids.
 */
@OptIn(ExperimentalFoundationApi::class, ExperimentalLayoutApi::class)
@Composable
fun MarketsScreen() {
    val nav = LocalNav.current
    val v = AppModel.version
    val feeds = AppModel.feeds
    val path = remember(v) { Markets.progress { AppModel.isReadingDone(it) } }
    val news = remember(v, feeds) { AppModel.marketNews() }
    val media = remember(v, feeds) { AppModel.marketMedia() }
    var expanded by rememberSaveable { mutableStateOf<String?>(null) }
    val list = rememberLazyListState()
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) { AppModel.refreshFeedsIfOld() }

    // header items before the modules: title, progress, section label
    val moduleOffset = 3
    fun openModule(id: String) {
        expanded = id
        val i = Markets.modules.indexOfFirst { it.id == id }
        if (i >= 0) scope.launch { list.animateScrollToItem(moduleOffset + i) }
    }

    LazyColumn(Modifier.fillMaxSize(), state = list) {
        item { DayHeader("Börse & Wirtschaft", "Lernpfad aus Fachquellen und aktuelle Wirtschafts-News") }
        item {
            Column(Modifier.padding(horizontal = 20.dp, vertical = 8.dp).fillMaxWidth().clip(RoundedCornerShape(10.dp))
                .border(1.dp, T.c.line, RoundedCornerShape(10.dp)).padding(14.dp)) {
                Text(if (path.done == path.total) "Lernpfad abgeschlossen ✓" else "${path.done} von ${path.total} Texten gelernt",
                    style = T.sans(14, FontWeight.SemiBold), color = T.c.fg)
                LinearProgressIndicator(progress = { path.done.toFloat() / maxOf(1, path.total) }, color = T.c.good, trackColor = T.c.line,
                    modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp))
                val next = path.nextReading
                val m = path.nextModule?.let { Markets.module(it) }
                if (next != null && m != null) {
                    Text("Als Nächstes: ${next.title} · Modul ${m.number}", style = T.sans(12), color = T.c.mute, maxLines = 2)
                    Button(onClick = { nav.open(AppModel.readingItem(next)); expanded = m.id }, modifier = Modifier.padding(top = 8.dp)) {
                        Text(if (path.done == 0) "Anfangen" else "Weiterlernen")
                    }
                }
            }
        }
        item { Label("Lernpfad") }
        items(Markets.modules, key = { it.id }) { m ->
            ModuleBlock(m, expanded == m.id, v) { expanded = if (expanded == m.id) null else m.id }
        }
        item { Label("Aktuell") }
        if (news.isEmpty()) item { Empty("Noch keine Wirtschafts-News geladen.") }
        items(news, key = { "n:" + it.id }) { f -> MarketNewsRow(f, v) { openModule(it.module) } }
        if (media.isNotEmpty()) {
            item { Label("Zum Anschauen und Hören") }
            items(media, key = { "m:" + it.id }) { f -> PlanRow(f, Daily.isFinished(f), Daily.format(f)) }
        }
        item {
            Row(Modifier.padding(start = 20.dp, top = 14.dp, bottom = 28.dp)) {
                Pill("Alle Videos, Artikel und Podcasts", false) { nav.push(Screen.Topic(Markets.TOPIC)) }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ModuleBlock(m: Markets.Module, expanded: Boolean, version: Int, toggle: () -> Unit) {
    val nav = LocalNav.current
    val done = remember(version, m.id) { m.readings.count { AppModel.isReadingDone(it.id) } }
    val minutes = remember(version, m.id) { m.readings.filter { !AppModel.isReadingDone(it.id) }.sumOf { it.minutes } }
    val finished = done == m.readings.size
    Column(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().clickable(onClick = toggle).padding(horizontal = 20.dp, vertical = 12.dp), verticalAlignment = Alignment.Top) {
            Text("${m.number}", style = T.serif(20, FontWeight.SemiBold), color = if (finished) T.c.good else T.c.accent, modifier = Modifier.width(28.dp))
            Column(Modifier.weight(1f)) {
                Text(m.title, style = T.serif(17, FontWeight.SemiBold), color = T.c.fg)
                Text(m.blurb, style = T.sans(12.5f), color = T.c.mute)
                Text(if (finished) "✓ fertig" else "$done/${m.readings.size} · $minutes Min", style = T.sans(12),
                    color = if (finished) T.c.good else T.c.faint, modifier = Modifier.padding(top = 2.dp))
            }
            Text(if (expanded) "▾" else "▸", style = T.sans(14), color = T.c.faint)
        }
        if (expanded) {
            Column(Modifier.padding(start = 48.dp, end = 16.dp, bottom = 12.dp)) {
                for (r in m.readings) {
                    val rd = AppModel.isReadingDone(r.id)
                    val st = AppModel.progress.status(r.id)
                    Row(Modifier.fillMaxWidth().clickable { nav.open(AppModel.readingItem(r)) }.padding(vertical = 8.dp), verticalAlignment = Alignment.Top) {
                        Text(if (rd) "✓" else if (st == ItemStatus.IN_PROGRESS) "◐" else "○", style = T.sans(13), color = if (rd) T.c.good else T.c.faint,
                            modifier = Modifier.width(22.dp))
                        Column(Modifier.weight(1f)) {
                            Text(r.title, style = T.sans(14.5f, FontWeight.Medium), color = if (rd) T.c.mute else T.c.fg, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            Text("${r.source} · ${r.minutes} Min", style = T.sans(11.5f), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
                if (m.terms.isNotEmpty()) {
                    Text("Begriffe dieses Moduls", style = T.sans(11.5f, FontWeight.SemiBold), color = T.c.mute, modifier = Modifier.padding(top = 10.dp, bottom = 6.dp))
                    FlowRow(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        for (t in m.terms) TermChip(t.name) { nav.open(AppModel.termItem(t)) }
                    }
                }
            }
        }
        Box(Modifier.padding(horizontal = 20.dp)) { Hairline() }
    }
}

@Composable
private fun TermChip(text: String, onClick: () -> Unit) {
    Box(Modifier.padding(end = 6.dp).clip(RoundedCornerShape(14.dp)).background(T.c.accentSoft).clickable(onClick = onClick)
        .padding(horizontal = 10.dp, vertical = 4.dp)) {
        Text(text, style = T.sans(12, FontWeight.Medium), color = T.c.accent)
    }
}

@OptIn(ExperimentalFoundationApi::class, ExperimentalLayoutApi::class)
@Composable
private fun MarketNewsRow(f: FeedItem, version: Int, openModule: (Markets.Term) -> Unit) {
    val nav = LocalNav.current
    val item = remember(f.id, version) { AppModel.learnItem(f) }
    val title = Markets.cleanTitle(f.title)
    val terms = remember(f.id) { Markets.termsIn(title + " " + f.summary.take(200)) }
    val read = AppModel.progress.status(f.id) == ItemStatus.DONE
    Column(Modifier.fillMaxWidth().combinedClickable(onClick = { nav.open(item) }, onLongClick = { nav.sheet = item })
        .padding(horizontal = 20.dp, vertical = 12.dp)) {
        Text(listOfNotNull(f.sourceName.substringBefore(" – "), f.published?.let { ago(it) }, if (f.paid) "Abo" else null).joinToString(" · "),
            style = T.sans(11.5f), color = T.c.mute, maxLines = 1)
        Text(title, style = T.serif(17, FontWeight.SemiBold), color = if (read) T.c.mute else T.c.fg, maxLines = 3, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 2.dp))
        if (terms.isNotEmpty()) FlowRow(Modifier.padding(top = 6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for (t in terms) TermChip("${t.name} · Modul ${Markets.module(t.module)?.number ?: 0}") { openModule(t) }
        }
    }
    Box(Modifier.padding(horizontal = 20.dp)) { Hairline() }
}
