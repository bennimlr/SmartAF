package at.bennimlr.smartaf.ui.pages

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Balance
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import at.bennimlr.smartaf.core.Article
import at.bennimlr.smartaf.core.Catalog
import at.bennimlr.smartaf.core.Desk
import at.bennimlr.smartaf.core.LeaningBucket
import at.bennimlr.smartaf.core.Lookup
import at.bennimlr.smartaf.core.Outlet
import at.bennimlr.smartaf.core.Story
import at.bennimlr.smartaf.core.Geo
import at.bennimlr.smartaf.core.StoryArchive
import at.bennimlr.smartaf.ui.BackBar
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.German
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.SectionTitle
import at.bennimlr.smartaf.ui.leaningColor
import at.bennimlr.smartaf.ui.rememberOpenLink
import at.bennimlr.smartaf.ui.sample
import at.bennimlr.smartaf.ui.share
import at.bennimlr.smartaf.ui.timeAgo
import coil.compose.AsyncImage
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** Eine Meldung: Zeitung umschalten, Bericht, Einordnung (als Blatt von unten), Nachschlagen, Story-Verlauf. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StoryPage(page: Page.Story) {
    val app = LocalApp.current
    val state = LocalState.current
    val news = app.news
    val context = LocalContext.current
    val open = rememberOpenLink()
    // Nach dem Nachladen kann die Meldung eine neue ID haben: dann über den gewählten Bericht wiederfinden
    val story = news.story(page.id)
        ?: page.article?.let { a -> news.stories.firstOrNull { s -> s.articles.any { it.id == a } } }
    if (story == null) {
        Column(Modifier.fillMaxSize()) {
            BackBar("Zurück", { state.back() })
            EmptyNote("Diese Meldung ist nicht mehr in der aktuellen Liste.", Modifier.padding(20.dp))
        }
        return
    }
    val current = story.articles.firstOrNull { it.id == page.article } ?: story.lead
    val catalog = app.catalog
    val outlet = catalog.outlet(current.outletId)
    val countries = news.info[story.id]?.countries ?: emptyList()
    var showSheet by rememberSaveable { mutableStateOf(false) }

    LazyColumn(Modifier.fillMaxSize()) {
        item {
            BackBar("Zurück", { state.back() }) {
                IconButton(onClick = { share(context, current.title, current.link) }) {
                    Icon(Icons.Outlined.Share, contentDescription = "Teilen")
                }
            }
        }
        item {
            Column(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                val where = countries.take(2).mapNotNull { Geo.byId[it]?.name }
                Kicker((listOf(story.topic.title) + where).joinToString(" · ") + " · " + sourceLabel(story.outletIds.size), C.accent)
                OutletSwitcher(story, current, catalog) { a -> state.replaceTop(Page.Story(story.id, a.id)) }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Kicker(outlet?.name ?: "Weitere Quelle", C.mute)
                    Text(dayTime(current.published), style = MaterialTheme.typography.bodySmall, color = C.faint)
                }
                Text(current.title, style = MaterialTheme.typography.headlineMedium)
                val image = current.imageUrl ?: app.pageImages.image(current.link)
                if (image != null) {
                    AsyncImage(
                        model = image, contentDescription = null, contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxWidth().height(210.dp).clip(RoundedCornerShape(14.dp)).background(C.field),
                    )
                }
                if (current.summary.isNotEmpty()) Text(current.summary, style = MaterialTheme.typography.bodyLarge)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Button(
                        onClick = { state.open(Page.Reader(current.link, current.title, outlet?.name)) },
                        colors = ButtonDefaults.buttonColors(containerColor = C.accent),
                    ) {
                        Icon(Icons.AutoMirrored.Outlined.MenuBook, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp)); Text("Artikel lesen")
                    }
                    OutlinedButton(onClick = { showSheet = true }) {
                        Icon(Icons.Outlined.Balance, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp)); Text("Einordnung")
                    }
                    if (catalog.feeds.firstOrNull { it.id == current.feedId }?.paid == true) {
                        Text(
                            "Abo", style = MaterialTheme.typography.labelSmall, color = C.mute,
                            modifier = Modifier.border(1.dp, C.line, RoundedCornerShape(5.dp)).padding(horizontal = 6.dp, vertical = 2.dp),
                        )
                    }
                }
            }
        }
        item { BackgroundSection(story, countries, Modifier.padding(start = 20.dp, end = 20.dp, top = 22.dp)) }
        item { LookupRow(Lookup.term(story.lead.title, countries), Modifier.padding(start = 20.dp, end = 20.dp, top = 14.dp)) }
        item { MentionedPeople(story.articles.take(8).map { it.title }, Modifier.padding(start = 20.dp, end = 20.dp, top = 22.dp)) }
        item { HistorySection(story, Modifier.padding(start = 20.dp, end = 20.dp, top = 22.dp)) }
        if (story.articles.size > 1) {
            item { SectionTitle("Alle Berichte · ${story.articles.size}", Modifier.padding(start = 20.dp, end = 20.dp, top = 22.dp, bottom = 6.dp)) }
            items(story.articles, key = { it.id }) { a ->
                val on = a.id == current.id
                Column(
                    Modifier.fillMaxWidth().padding(horizontal = 12.dp).clip(RoundedCornerShape(10.dp))
                        .background(if (on) C.accentSoft else Color.Transparent)
                        .clickable { state.replaceTop(Page.Story(story.id, a.id)) }
                        .padding(horizontal = 8.dp, vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Kicker(catalog.outlet(a.outletId)?.name ?: "Weitere Quelle")
                    Text(
                        a.title, style = MaterialTheme.typography.titleSmall.copy(fontWeight = if (on) FontWeight.Bold else FontWeight.Normal),
                        maxLines = 3, overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
        item { Spacer(Modifier.height(40.dp)) }
    }

    if (showSheet) {
        ModalBottomSheet(
            onDismissRequest = { showSheet = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = false),
            containerColor = C.raise,
        ) {
            Einordnung(story, current, outlet, catalog) { a ->
                showSheet = false
                if (story.articles.any { it.id == a.id }) {
                    state.replaceTop(Page.Story(story.id, a.id))
                } else {
                    news.stories.firstOrNull { s -> s.articles.any { it.id == a.id } }?.let { state.open(Page.Story(it.id, a.id)) }
                }
            }
        }
    }
}

private fun sourceLabel(n: Int) = if (n == 1) "1 Quelle" else "$n Quellen"

private val dayTimeFormat = DateTimeFormatter.ofPattern("d. MMM, HH:mm", German)
private fun dayTime(ms: Long) = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault()).format(dayTimeFormat)

/** Reiter je Zeitung, die berichtet (erster Bericht je Medium). */
@Composable
private fun OutletSwitcher(story: Story, current: Article, catalog: Catalog, onPick: (Article) -> Unit) {
    if (story.articles.size < 2) return
    val firstPerOutlet = remember(story) { story.articles.distinctBy { it.outletId } }
    LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        items(firstPerOutlet, key = { it.id }) { a ->
            val on = a.outletId == current.outletId
            Row(
                Modifier.clip(CircleShape)
                    .background(if (on) C.accentSoft else Color.Transparent)
                    .border(1.dp, if (on) Color.Transparent else C.line, CircleShape)
                    .clickable { onPick(a) }
                    .padding(horizontal = 11.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp),
            ) {
                catalog.outlet(a.outletId)?.leaning?.let { l ->
                    Spacer(Modifier.size(8.dp).clip(CircleShape).background(leaningColor(l.value)))
                }
                Text(
                    catalog.outlet(a.outletId)?.name ?: a.outletId,
                    style = MaterialTheme.typography.labelLarge.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
                    color = if (on) C.accent else C.fg,
                )
                if (LocalApp.current.library.entry(a.link)?.done == true) {
                    Text("✓", style = MaterialTheme.typography.labelSmall, color = C.good)
                }
            }
        }
    }
}

/** Einordnung: Ausrichtung des Mediums auf der Skala, Vertrauen mit Beleg, andere Perspektiven. */
@Composable
private fun Einordnung(story: Story, current: Article, outlet: Outlet?, catalog: Catalog, onArticle: (Article) -> Unit) {
    val news = LocalApp.current.news
    val open = rememberOpenLink()
    Column(
        Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).navigationBarsPadding().padding(bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Kicker("Einordnung")
        if (outlet != null) {
            Text(outlet.name, style = MaterialTheme.typography.titleLarge)
            LeaningScale(story.outletIds.mapNotNull { catalog.outlet(it) }, outlet.id)
            Text(
                outlet.leaning?.let { "Ausrichtung: ${LeaningBucket.of(it.value).title} (${it.label})" } ?: "Ausrichtung: keine Bewertung vorhanden",
                style = MaterialTheme.typography.bodySmall,
            )
            val t = outlet.trust
            if (t != null) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    LinearProgressIndicator(
                        progress = { t / 100f }, modifier = Modifier.width(120.dp),
                        color = if (t >= 55) C.good else if (t >= 40) C.amber else Color(0xFFC0392B), trackColor = C.line,
                    )
                    Text("$t % vertrauen", style = MaterialTheme.typography.labelLarge)
                }
                outlet.survey?.let { catalog.basis[it.basis] }?.let { b ->
                    Text(b.label, style = MaterialTheme.typography.labelSmall, color = C.accent, modifier = Modifier.clickable { open(b.url, b.label) })
                }
            } else {
                Text("Vertrauen: nicht erhoben", style = MaterialTheme.typography.bodySmall)
            }
            outlet.reprimands?.let { Text("Presserat-Rügen ${it.year}: ${it.count}", style = MaterialTheme.typography.bodySmall) }
        } else {
            Text("Zu diesem Medium gibt es keine Bewertung.", style = MaterialTheme.typography.bodySmall)
        }
        HorizontalDivider(color = C.line)
        Kicker("Andere Perspektiven", C.amberText)
        val groups = remember(story, news.stories) { Desk.perspectives(story, news.stories, catalog) }
        for (b in LeaningBucket.entries) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Spacer(Modifier.size(8.dp).clip(CircleShape).background(leaningColor(b.sample)))
                    Text(b.title, style = MaterialTheme.typography.labelLarge)
                }
                val list = groups[b].orEmpty().filter { it.id != current.id }.take(3)
                if (list.isEmpty()) {
                    Text("Kein Bericht gefunden", style = MaterialTheme.typography.bodySmall, color = C.faint)
                } else for (a in list) {
                    Column(Modifier.fillMaxWidth().clickable { onArticle(a) }.padding(vertical = 3.dp)) {
                        Kicker(catalog.outlet(a.outletId)?.name ?: "")
                        Text(a.title, style = MaterialTheme.typography.titleSmall, maxLines = 3, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
        Text(
            "Ausrichtung: eurotopics (bpb) und AllSides. Vertrauen: Reuters Digital News Report 2026. Belege in den Quelleninfos.",
            style = MaterialTheme.typography.labelSmall, color = C.faint,
        )
    }
}

/** Skala links bis rechts mit einem Punkt je berichtendem Medium; das gewählte umrandet. */
@Composable
private fun LeaningScale(outlets: List<Outlet>, highlight: String) {
    val ring = C.fg
    val rated = outlets.filter { it.leaning != null }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Canvas(Modifier.fillMaxWidth().height(16.dp)) {
            val mid = size.height / 2
            drawRoundRect(
                brush = Brush.horizontalGradient(listOf(leaningColor(-0.8), leaningColor(0.0), leaningColor(0.8))),
                topLeft = Offset(0f, mid - 3.dp.toPx()), size = Size(size.width, 6.dp.toPx()),
                cornerRadius = CornerRadius(3.dp.toPx()), alpha = 0.35f,
            )
            val ordered = rated.sortedBy { it.id == highlight }
            for (o in ordered) {
                val v = o.leaning!!.value
                val on = o.id == highlight
                val r = (if (on) 7 else 5).dp.toPx()
                val x = ((v + 1) / 2 * size.width).toFloat().coerceIn(r, size.width - r)
                drawCircle(leaningColor(v), r, Offset(x, mid))
                if (on) drawCircle(ring, r, Offset(x, mid), style = Stroke(2.dp.toPx()))
            }
        }
        Row(Modifier.fillMaxWidth()) {
            Text("links", style = MaterialTheme.typography.labelSmall, color = C.faint)
            Spacer(Modifier.weight(1f))
            Text("Mitte", style = MaterialTheme.typography.labelSmall, color = C.faint)
            Spacer(Modifier.weight(1f))
            Text("rechts", style = MaterialTheme.typography.labelSmall, color = C.faint)
        }
    }
}

/** Nachschlagen bei Britannica und bpb (Links aus learning.json). Kein erzeugter Text. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun LookupRow(term: String, modifier: Modifier = Modifier) {
    val sites = LocalApp.current.lookup
    val open = rememberOpenLink()
    if (sites.isEmpty()) return
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Kicker("Nachschlagen")
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            for (s in sites) {
                Text(
                    "${s.name}: „$term“", style = MaterialTheme.typography.labelLarge, color = C.accent,
                    modifier = Modifier.clip(CircleShape).background(C.accentSoft).clickable { open(s.url(term), "${s.name}: $term") }
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                )
            }
        }
    }
}

/** Story-Verlauf: frühere Meldungen zum selben Thema aus den letzten 30 Tagen, älteste zuerst. */
@Composable
private fun HistorySection(story: Story, modifier: Modifier = Modifier) {
    val app = LocalApp.current
    val open = rememberOpenLink()
    val history by produceState(emptyList<StoryArchive.Record>(), story.id) { value = app.archive.history(story) }
    if (history.isEmpty()) return
    Column(modifier, verticalArrangement = Arrangement.spacedBy(0.dp)) {
        SectionTitle("Story-Verlauf", Modifier.padding(bottom = 8.dp))
        for ((i, r) in history.withIndex()) {
            Row(
                Modifier.fillMaxWidth().clickable { open(r.link, r.title) }.padding(vertical = 6.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.width(14.dp)) {
                    Spacer(Modifier.size(9.dp).clip(CircleShape).background(if (i == history.lastIndex) C.accent else C.line))
                }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        Instant.ofEpochMilli(r.first).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("EEE, d. MMM", German)) +
                            " · " + (app.catalog.outlet(r.outletId)?.name ?: "") + (if (r.outlets > 1) " · ${r.outlets} Quellen" else ""),
                        style = MaterialTheme.typography.labelSmall, color = C.mute,
                    )
                    Text(r.title, style = MaterialTheme.typography.titleSmall, maxLines = 3, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        Text(
            "Zugeordnet über gemeinsame Stichwörter, gespeichert nur auf diesem Handy (30 Tage).",
            style = MaterialTheme.typography.labelSmall, color = C.faint, modifier = Modifier.padding(top = 6.dp),
        )
    }
}

/** Hintergrund: passende Lernquellen aus dem kuratierten Katalog (Stichwörter, Länder, Rubrik). Kein erzeugter Text. */
@Composable
private fun BackgroundSection(story: Story, countries: List<String>, modifier: Modifier = Modifier) {
    val app = LocalApp.current
    val matches = remember(story.id) { at.bennimlr.smartaf.core.Background.matches(story, countries, app.learning) }
    if (matches.isEmpty()) return
    Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        SectionTitle("Hintergrund · ${matches.size} Lernquellen", Modifier.padding(bottom = 4.dp))
        for (m in matches) {
            Text("passt zu: ${m.reason}", style = MaterialTheme.typography.labelSmall, color = C.amberText, modifier = Modifier.padding(top = 6.dp))
            ResourceRow(m.resource, showCategory = true)
        }
        Text(
            "Ausgewählt aus dem kuratierten Lernkatalog anhand von Stichwörtern, Ländern und Rubrik.",
            style = MaterialTheme.typography.labelSmall, color = C.faint, modifier = Modifier.padding(top = 6.dp),
        )
    }
}
