package at.bennimlr.smartaf.ui.pages

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ShowChart
import androidx.compose.material.icons.outlined.AccountBalance
import androidx.compose.material.icons.automirrored.outlined.Article
import androidx.compose.material.icons.outlined.Balance
import androidx.compose.material.icons.outlined.ChevronRight
import androidx.compose.material.icons.outlined.Eco
import androidx.compose.material.icons.outlined.Functions
import androidx.compose.material.icons.outlined.Gavel
import androidx.compose.material.icons.outlined.GraphicEq
import androidx.compose.material.icons.outlined.Language
import androidx.compose.material.icons.outlined.Memory
import androidx.compose.material.icons.outlined.Movie
import androidx.compose.material.icons.outlined.Palette
import androidx.compose.material.icons.outlined.PlayCircle
import androidx.compose.material.icons.outlined.Psychology
import androidx.compose.material.icons.outlined.Public
import androidx.compose.material.icons.outlined.School
import androidx.compose.material.icons.outlined.Science
import androidx.compose.material.icons.outlined.TheaterComedy
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import at.bennimlr.smartaf.core.LearnCategory
import at.bennimlr.smartaf.core.ReaderKind
import at.bennimlr.smartaf.core.Resource
import at.bennimlr.smartaf.core.ResourceKind
import at.bennimlr.smartaf.data.LearnStore
import at.bennimlr.smartaf.ui.BackBar
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.PageHeader
import at.bennimlr.smartaf.ui.SearchField
import at.bennimlr.smartaf.ui.SectionTitle
import at.bennimlr.smartaf.ui.card

fun hexColor(hex: String): Color = Color(0xFF000000 or (hex.toLongOrNull(16) ?: 0x777777L))

/** Symbol je Lernkategorie (statt der SF Symbols am Mac) */
fun categoryIcon(id: String): ImageVector = when (id) {
    "geschichte" -> Icons.Outlined.AccountBalance
    "politik" -> Icons.Outlined.Balance
    "wirtschaft" -> Icons.AutoMirrored.Outlined.ShowChart
    "wissenschaft" -> Icons.Outlined.Science
    "kultur" -> Icons.Outlined.TheaterComedy
    "psychologie" -> Icons.Outlined.Psychology
    "technik" -> Icons.Outlined.Memory
    "mathe" -> Icons.Outlined.Functions
    "klima" -> Icons.Outlined.Eco
    "welt" -> Icons.Outlined.Public
    "recht" -> Icons.Outlined.Gavel
    "kunst" -> Icons.Outlined.Palette
    else -> Icons.Outlined.School
}

fun kindIcon(k: ResourceKind): ImageVector = when (k) {
    ResourceKind.ARTIKEL -> Icons.AutoMirrored.Outlined.Article
    ResourceKind.VIDEO -> Icons.Outlined.PlayCircle
    ResourceKind.PODCAST -> Icons.Outlined.GraphicEq
    ResourceKind.DOKU -> Icons.Outlined.Movie
    ResourceKind.KURS -> Icons.Outlined.School
    ResourceKind.WEBSITE -> Icons.Outlined.Language
}

/** Wie eine Lernquelle geöffnet wird: Podcasts mit Feed als Folgenliste, sonst als Seite/Video */
fun Resource.page(): Page.Reader =
    if (feed != null) Page.Reader(feed!!, title, source, ReaderKind.FEED) else Page.Reader(url, title, source)

/** Lernen: Suche, An diesem Tag, Kategorien, Heute entdecken. (Persönlichkeiten und Lernpakete folgen.) */
@Composable
fun LernenTab() {
    val app = LocalApp.current
    val state = LocalState.current
    val catalog = app.learning
    var query by rememberSaveable { mutableStateOf("") }
    LaunchedEffect(Unit) { app.learn.loadIfNeeded() }

    TabPage {
        item { PageHeader("Jeden Tag etwas Sinnvolles", "Lernen") { SettingsButton() } }
        item { SearchField(query, { query = it }, "In ${catalog.allResources.size} Lernquellen suchen, z. B. „Rom“") }
        if (query.isNotBlank()) {
            val hits = catalog.search(query)
            item { SectionTitle(if (hits.isEmpty()) "Nichts gefunden" else "${hits.size} Treffer") }
            items(hits, key = { "r-" + it.id }) { r -> ResourceRow(r, showCategory = true) }
            return@TabPage
        }
        item { LearnPacksSection() }
        item { OnThisDaySection(app.learn) }
        item { PeopleOnThisDay() }
        item { SectionTitle("Kategorien") }
        // Persönlichkeiten zuerst, dann die 12 Kategorien, je zwei nebeneinander
        val tiles: List<LearnCategory?> = listOf(null) + catalog.categories
        items(tiles.chunked(2), key = { "c-" + (it.first()?.id ?: "people") }) { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                for (c in row) {
                    if (c == null) PeopleCard(Modifier.weight(1f)) { state.open(Page.People) }
                    else CategoryCard(c, Modifier.weight(1f)) { state.open(Page.Category(c.id)) }
                }
                if (row.size == 1) Box(Modifier.weight(1f))
            }
        }
        item { SectionTitle("Heute entdecken") }
        items(catalog.daily(5), key = { "d-" + it.id }) { r -> ResourceRow(r, showCategory = true) }
    }
}

/** An diesem Tag: die heutige Folge der Kalenderblatt-Sendungen (Hören, mit Transkript falls mitgeliefert). */
@Composable
fun OnThisDaySection(learn: LearnStore, limit: Int = 3) {
    val state = LocalState.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionTitle("An diesem Tag")
        val items = learn.onThisDay.take(limit)
        if (items.isEmpty()) {
            Text(if (learn.loading) "Kalenderblätter werden geladen …" else "Gerade keine Folge erreichbar.", style = MaterialTheme.typography.bodySmall)
        }
        for (it in items) {
            val e = it.episode
            Column(
                Modifier.fillMaxWidth().card(C).clickable {
                    val audio = e.audio
                    if (audio != null) state.open(Page.Reader(audio, e.title, it.source.name, ReaderKind.AUDIO, e.transcript))
                    else e.link?.let { l -> state.open(Page.Reader(l, e.title, it.source.name)) }
                }.padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Kicker(it.source.name, C.amberText)
                Text(e.title, style = MaterialTheme.typography.titleMedium, maxLines = 3, overflow = TextOverflow.Ellipsis)
                if (e.summary.isNotEmpty()) Text(e.summary, style = MaterialTheme.typography.bodySmall, maxLines = 3, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
private fun CategoryCard(c: LearnCategory, modifier: Modifier, onClick: () -> Unit) {
    val color = hexColor(c.color)
    Column(
        modifier.clip(RoundedCornerShape(14.dp)).background(color.copy(alpha = 0.10f)).clickable(onClick = onClick).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(Modifier.size(42.dp).clip(RoundedCornerShape(10.dp)).background(color), contentAlignment = Alignment.Center) {
            Icon(categoryIcon(c.id), contentDescription = null, tint = Color.White)
        }
        Text(c.title, style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
        Text("${c.resources.size} Quellen", style = MaterialTheme.typography.labelSmall, color = C.mute)
    }
}

/** Eine Lernquelle: Art, Kategorie, Sprache, Titel, Herausgeber, Lesestatus. */
@Composable
fun ResourceRow(r: Resource, showCategory: Boolean = false) {
    val app = LocalApp.current
    val state = LocalState.current
    Column {
        Row(
            Modifier.fillMaxWidth().clickable { state.open(r.page()) }.padding(vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(Modifier.size(34.dp).clip(RoundedCornerShape(8.dp)).background(C.accentSoft), contentAlignment = Alignment.Center) {
                Icon(kindIcon(r.kind), contentDescription = r.kind.title, tint = C.accent, modifier = Modifier.size(19.dp))
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Kicker(r.kind.title)
                    if (showCategory) app.learning.category(r)?.let { Text("· " + it.title, style = MaterialTheme.typography.labelSmall, color = C.faint, maxLines = 1) }
                    Text(
                        r.lang.uppercase(), style = MaterialTheme.typography.labelSmall, color = C.faint,
                        modifier = Modifier.border(1.dp, C.line, RoundedCornerShape(3.dp)).padding(horizontal = 4.dp),
                    )
                }
                Text(r.title, style = MaterialTheme.typography.titleMedium, maxLines = 3, overflow = TextOverflow.Ellipsis)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(r.source, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                    if (r.feed == null) ProgressBadge(r.url)
                }
            }
            Icon(Icons.Outlined.ChevronRight, contentDescription = null, tint = C.faint)
        }
        HorizontalDivider(color = C.line)
    }
}

/** Eine Kategorie: Filter nach Art und Unterthema, Quellen nach Unterthema gruppiert. */
@Composable
fun CategoryPage(page: Page.Category) {
    val app = LocalApp.current
    val state = LocalState.current
    val cat = app.learning.categories.firstOrNull { it.id == page.id }
    if (cat == null) { EmptyNote("Kategorie nicht gefunden.", Modifier.padding(20.dp)); return }
    var kind by rememberSaveable { mutableStateOf<String?>(null) }
    var topic by rememberSaveable { mutableStateOf<String?>(null) }
    val topics = remember(cat) { cat.resources.mapNotNull { it.topic }.distinct() }
    val kinds = remember(cat) { ResourceKind.entries.filter { k -> cat.resources.any { it.kind == k } } }
    val list = cat.resources.filter { (kind == null || it.kind.name == kind) && (topic == null || it.topic == topic) }
    val groups = (topics + "").mapNotNull { t -> list.filter { (it.topic ?: "") == t }.takeIf { it.isNotEmpty() }?.let { t to it } }

    Column(Modifier.fillMaxSize()) {
        BackBar("Lernen", { state.back() })
        LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 40.dp)) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.padding(bottom = 10.dp)) {
                    Kicker("Lernen", hexColor(cat.color))
                    Text(cat.title, style = MaterialTheme.typography.displaySmall)
                }
            }
            item {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp), contentPadding = PaddingValues(vertical = 6.dp)) {
                    item { Chip("Alle", kind == null) { kind = null } }
                    items(kinds) { k -> Chip(k.title, kind == k.name) { kind = if (kind == k.name) null else k.name } }
                }
            }
            if (topics.size > 1) item {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp), contentPadding = PaddingValues(bottom = 6.dp)) {
                    items(topics) { t -> Chip(t, topic == t) { topic = if (topic == t) null else t } }
                }
            }
            if (groups.isEmpty()) item { EmptyNote("Keine Quellen zu diesem Filter.") }
            for ((t, rs) in groups) {
                if (topics.size > 1) item(key = "t-$t") { SectionTitle(t.ifEmpty { "Kanäle & Sammlungen" }, Modifier.padding(top = 16.dp, bottom = 2.dp)) }
                items(rs, key = { it.id }) { r -> ResourceRow(r) }
            }
            item {
                Text(
                    "Alle Quellen sind frei zugänglich und stammen von Universitäten, öffentlich-rechtlichen Sendern, Fachmedien und Nachschlagewerken.",
                    style = MaterialTheme.typography.labelSmall, color = C.faint, modifier = Modifier.padding(top = 16.dp),
                )
            }
        }
    }
}
