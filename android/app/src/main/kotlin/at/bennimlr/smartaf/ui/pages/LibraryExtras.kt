package at.bennimlr.smartaf.ui.pages

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Bookmark
import androidx.compose.material.icons.outlined.BorderColor
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.automirrored.outlined.StickyNote2
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import at.bennimlr.smartaf.core.CountryNames
import at.bennimlr.smartaf.core.Glossary
import at.bennimlr.smartaf.core.LeaningBucket
import at.bennimlr.smartaf.core.ReaderKind
import at.bennimlr.smartaf.core.ReadingStats
import at.bennimlr.smartaf.core.Timeline
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.German
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.SectionTitle
import at.bennimlr.smartaf.ui.leaningColor
import at.bennimlr.smartaf.ui.sample
import java.time.LocalDate
import java.time.format.DateTimeFormatter

// MARK: Glossar

/** Eigenes Glossar, alphabetisch. Erklärungen nur über Links zu Britannica und bpb, dazu ein eigener Merksatz. */
@Composable
fun GlossaryList(query: String) {
    val lib = LocalApp.current.library
    val groups = remember(lib.terms, query) { lib.grouped(query) }
    LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 12.dp, bottom = 40.dp)) {
        if (groups.isEmpty()) item {
            EmptyNote(if (lib.terms.isEmpty()) "Noch keine Begriffe. Beim Lesen ein Wort lange antippen und „Ins Glossar“ wählen." else "Keine Treffer.")
        }
        for ((letter, terms) in groups) {
            item(key = "l-$letter") { Kicker(letter, C.accent, Modifier.padding(top = 14.dp, bottom = 4.dp)) }
            items(terms, key = { it.id }) { t -> TermRow(t) }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TermRow(t: Glossary.Term) {
    val app = LocalApp.current
    val state = LocalState.current
    var note by remember(t.id) { mutableStateOf(t.note) }
    Column(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(t.term, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
            IconButton(onClick = { app.library.removeTerm(t.id) }) { Icon(Icons.Outlined.Close, contentDescription = "Entfernen", tint = C.faint) }
        }
        BasicTextField(
            note, { note = it; app.library.setTermNote(t.id, it) },
            textStyle = TextStyle(color = C.fg, fontSize = 14.sp),
            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(C.field).padding(10.dp),
            decorationBox = { inner -> if (note.isEmpty()) Text("Eigener Merksatz …", color = C.faint, fontSize = 14.sp); inner() },
        )
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for (site in app.lookup) {
                Text(
                    site.name, style = MaterialTheme.typography.labelLarge, color = C.accent,
                    modifier = Modifier.clip(CircleShape).background(C.accentSoft).clickable { state.open(Page.Reader(site.url(t.term), "${site.name}: ${t.term}", site.name)) }
                        .padding(horizontal = 12.dp, vertical = 5.dp),
                )
            }
            if (t.url != null) {
                Text(
                    "gefunden in: " + (t.itemTitle ?: ReaderKind.host(t.url!!)).take(50), style = MaterialTheme.typography.labelSmall, color = C.mute,
                    maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.clickable { state.open(Page.Reader(t.url!!, t.itemTitle ?: "")) }.padding(vertical = 5.dp),
                )
            }
        }
        HorizontalDivider(color = C.line, modifier = Modifier.padding(top = 4.dp))
    }
}

// MARK: Zeitleiste

private val dayFormat = DateTimeFormatter.ofPattern("EEEE, d. MMMM", German)

/** Alles Gesammelte nach Tagen. Mit Suchbegriff die Chronik eines Themas. */
@Composable
fun TimelineList(query: String) {
    val lib = LocalApp.current.library
    val state = LocalState.current
    val days = remember(lib.data, query) { Timeline.byDay(Timeline.events(lib.data, query)) }
    LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 40.dp)) {
        if (days.isEmpty()) item {
            EmptyNote(if (query.isBlank()) "Noch nichts gesammelt. Gespeichertes, Markierungen und Notizen erscheinen hier nach Tagen." else "Nichts zu „$query“ gesammelt.")
        }
        if (query.isNotBlank() && days.isNotEmpty()) item {
            Text("Chronik zu „$query“", style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(bottom = 8.dp))
        }
        for ((day, events) in days) {
            item(key = "d-$day") { Kicker(dayTitle(day), C.mute, Modifier.padding(top = 16.dp, bottom = 6.dp)) }
            items(events, key = { it.id }) { e ->
                Row(
                    Modifier.fillMaxWidth().clickable(enabled = e.url != null) {
                        e.url?.let { state.open(Page.Reader(it, e.itemTitle ?: e.text, e.source, e.readerKind ?: ReaderKind.guess(it))) }
                    }.padding(vertical = 6.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    val (icon, color, label) = when (e.kind) {
                        Timeline.Kind.SAVED -> Triple(Icons.Outlined.Bookmark, C.accent, "Gespeichert")
                        Timeline.Kind.HIGHLIGHT -> Triple(Icons.Outlined.BorderColor, C.amber, "Markiert")
                        Timeline.Kind.NOTE -> Triple(Icons.AutoMirrored.Outlined.StickyNote2, C.mute, "Notiz")
                    }
                    Icon(icon, contentDescription = label, tint = color, modifier = Modifier.size(18.dp).padding(top = 2.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(e.text, style = MaterialTheme.typography.bodyMedium, maxLines = 4, overflow = TextOverflow.Ellipsis)
                        val meta = listOfNotNull(label, e.source, e.itemTitle?.takeIf { it != e.text }?.take(60)).joinToString(" · ")
                        Text(meta, style = MaterialTheme.typography.labelSmall, color = C.faint, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
    }
}

private fun dayTitle(d: LocalDate): String = when (d) {
    LocalDate.now() -> "Heute"
    LocalDate.now().minusDays(1) -> "Gestern"
    else -> d.format(dayFormat)
}

// MARK: Lesestatistik

private enum class Period(val title: String, val days: Long?) { WEEK("7 Tage", 7), MONTH("30 Tage", 30), ALL("Alles", null) }

/** Lesestatistik und Blase: reine Zählung, nur auf diesem Handy. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun StatsView() {
    val app = LocalApp.current
    var period by rememberSaveable { mutableStateOf(Period.MONTH) }
    val since = period.days?.let { System.currentTimeMillis() - it * 86_400_000 }
    val s = remember(app.library.history, period) { ReadingStats.compute(app.library.history, app.catalog, since) }
    LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 40.dp), verticalArrangement = Arrangement.spacedBy(22.dp)) {
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) { for (p in Period.entries) Chip(p.title, period == p) { period = p } }
        }
        if (s.total == 0) {
            item { EmptyNote("Noch nichts gelesen in diesem Zeitraum. Alles, was du in SmartAF öffnest, wird hier gezählt (nur auf diesem Handy).") }
        } else {
            item {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Tile("${s.total}", "geöffnet")
                    Tile("${s.finished}", "fertig")
                    Tile("${(s.byKind[ReaderKind.ARTICLE] ?: 0) + (s.byKind[ReaderKind.PDF] ?: 0)}", "Artikel & PDFs")
                    Tile("${s.byKind[ReaderKind.VIDEO] ?: 0}", "Videos")
                    Tile("${s.byKind[ReaderKind.AUDIO] ?: 0}", "Podcastfolgen")
                }
            }
            item { Bubble(s) }
            item { OutletBars(s) }
            if (s.countries.isNotEmpty()) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    SectionTitle("Herkunft der Medien")
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        for ((c, n) in s.countries.take(8)) {
                            Text("${CountryNames.name(c)} $n", style = MaterialTheme.typography.labelLarge,
                                modifier = Modifier.border(1.dp, C.line, CircleShape).padding(horizontal = 10.dp, vertical = 5.dp))
                        }
                    }
                }
            }
        }
        item {
            Text(
                "Ausrichtung nach eurotopics (bpb) und AllSides, wie bei den Meldungen. Gezählt wird jede geöffnete Seite, Video und Podcastfolge.",
                style = MaterialTheme.typography.labelSmall, color = C.faint,
            )
        }
    }
}

@Composable
private fun Tile(value: String, label: String) {
    Column(Modifier.width(100.dp).clip(RoundedCornerShape(10.dp)).background(C.bar).padding(12.dp)) {
        Text(value, style = MaterialTheme.typography.headlineMedium)
        Text(label, style = MaterialTheme.typography.labelSmall, color = C.mute)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Bubble(s: ReadingStats) {
    val app = LocalApp.current
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionTitle("Deine Blase")
        if (s.rated == 0) {
            Text("Noch keine Texte von Medien mit Ausrichtungs-Bewertung gelesen.", style = MaterialTheme.typography.bodySmall)
            return@Column
        }
        Row(Modifier.fillMaxWidth().height(170.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Bottom) {
            for (b in LeaningBucket.entries) {
                val share = (s.buckets[b] ?: 0).toFloat() / s.rated.coerceAtLeast(1)
                Column(Modifier.weight(1f).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.Bottom)) {
                    Text("${Math.round(share * 100)} %", style = MaterialTheme.typography.labelSmall, color = C.mute)
                    Box(Modifier.fillMaxWidth().height((4 + 110 * share).dp).clip(RoundedCornerShape(4.dp)).background(leaningColor(b.sample)))
                    Text(b.title, style = MaterialTheme.typography.labelSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        s.averageLeaning?.let { avg ->
            Text(
                "Im Schnitt liest du: ${LeaningBucket.of(avg).title}" +
                    if (s.unrated > 0) " · ${s.unrated} Texte von Medien ohne Bewertung (z. B. ORF, tagesschau) nicht mitgezählt" else "",
                style = MaterialTheme.typography.bodyMedium,
            )
        }
        val sugg = s.suggestions(app.catalog)
        if (sugg.isNotEmpty()) {
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(C.accentSoft).padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Wenig gelesen: ${s.underrepresented.joinToString { it.title }}. Seriöse Medien aus dieser Richtung:", style = MaterialTheme.typography.labelLarge)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (o in sugg) {
                        Row(
                            Modifier.clip(CircleShape).background(C.raise).padding(horizontal = 10.dp, vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp),
                        ) {
                            Spacer(Modifier.size(8.dp).clip(CircleShape).background(leaningColor(o.leaning?.value ?: 0.0)))
                            Text(o.name, style = MaterialTheme.typography.labelLarge)
                            o.trust?.let { Text("$it %", style = MaterialTheme.typography.labelSmall, color = C.mute) }
                        }
                    }
                }
                Text("In den News kannst du über die Zeitungs-Reiter einer Meldung direkt zu ihrem Bericht wechseln.", style = MaterialTheme.typography.labelSmall, color = C.faint)
            }
        }
    }
}

@Composable
private fun OutletBars(s: ReadingStats) {
    val top = s.outlets.take(12)
    val max = top.firstOrNull()?.count ?: 1
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionTitle("Nach Medium · ${s.outlets.size}")
        for (o in top) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(o.name, style = MaterialTheme.typography.bodySmall, color = C.fg, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.width(120.dp))
                Box(Modifier.weight(1f).height(12.dp)) {
                    Box(
                        Modifier.fillMaxWidth(o.count.toFloat() / max).fillMaxHeight().clip(RoundedCornerShape(3.dp))
                            .background(o.outlet?.leaning?.let { leaningColor(it.value) } ?: C.line)
                    )
                }
                Text("${o.count}", style = MaterialTheme.typography.labelSmall, color = C.mute, modifier = Modifier.width(28.dp))
            }
        }
    }
}

