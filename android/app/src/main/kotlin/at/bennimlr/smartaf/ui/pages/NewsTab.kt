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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ExpandMore
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import at.bennimlr.smartaf.core.NewsFilter
import at.bennimlr.smartaf.core.Region
import at.bennimlr.smartaf.core.Topic
import at.bennimlr.smartaf.data.NewsStore
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.HeroCard
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.PageHeader
import at.bennimlr.smartaf.ui.StoryRow

/** News: Rubriken, Filter nach Region, Land und Zeitung, Top-Meldung groß, darunter die Liste. Ziehen lädt neu. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NewsTab() {
    val app = LocalApp.current
    val state = LocalState.current
    val news = app.news
    var topic by rememberSaveable { mutableStateOf<String?>(null) }
    var region by rememberSaveable { mutableStateOf<String?>(null) }
    var country by rememberSaveable { mutableStateOf<String?>(null) }
    var outlet by rememberSaveable { mutableStateOf<String?>(null) }
    val filter = NewsFilter(
        topic = topic?.let { t -> Topic.entries.firstOrNull { it.name == t } },
        region = region?.let { r -> Region.entries.firstOrNull { it.name == r } },
        country = country, outlet = outlet,
    )
    val hidden = app.library.hidden
    val list = remember(news.stories, filter, hidden) {
        news.filtered(filter).sortedByDescending { at.bennimlr.smartaf.core.Desk.score(it, System.currentTimeMillis()) }.take(80)
    }

    PullToRefreshBox(
        isRefreshing = news.phase == NewsStore.Phase.LOADING,
        onRefresh = { news.refreshNow() },
        modifier = Modifier.fillMaxSize(),
    ) {
        LazyColumn(contentPadding = PaddingValues(bottom = 32.dp)) {
            item { PageHeader(newsStatus(news), "News", Modifier.padding(start = 20.dp, end = 20.dp, top = 20.dp)) { SettingsButton() } }
            item {
                LazyRow(contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    item { Chip("Alle", topic == null) { topic = null } }
                    items(Topic.entries.filter { it != Topic.ALLGEMEIN }) { t -> Chip(t.title, topic == t.name) { topic = if (topic == t.name) null else t.name } }
                }
            }
            item {
                val countries = remember(news.info) { news.availableCountries().take(40) }
                val outlets = remember(news.stories) { news.availableOutlets() }
                LazyRow(contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    item {
                        MenuChip("Region", Region.entries.firstOrNull { it.name == region }?.title,
                            Region.entries.map { it.name to it.title }) { region = it; if (it != null) country = null }
                    }
                    item {
                        MenuChip("Land", countries.firstOrNull { it.id == country }?.name ?: country,
                            countries.map { it.id to it.name }) { country = it; if (it != null) region = null }
                    }
                    item {
                        MenuChip("Zeitung", outlets.firstOrNull { it.first.id == outlet }?.first?.name,
                            outlets.map { (o, n) -> o.id to "${o.name} ($n)" }) { outlet = it }
                    }
                }
            }
            if (list.isEmpty()) {
                item {
                    EmptyNote(
                        when {
                            news.stories.isEmpty() && news.phase == NewsStore.Phase.FAILED -> "Keine Verbindung. Zum Neuladen nach unten ziehen."
                            news.stories.isEmpty() -> "Meldungen werden geladen …"
                            else -> "Keine Meldungen zu diesem Filter."
                        },
                        Modifier.padding(horizontal = 20.dp),
                    )
                }
            }
            list.firstOrNull()?.let { hero ->
                item(key = "hero-" + hero.id) {
                    Box(Modifier.padding(horizontal = 20.dp)) {
                        HeroCard(hero, app.catalog, "Top-Meldung", hero.lead.imageUrl ?: app.pageImages.image(hero.lead.link)) {
                            state.open(Page.Story(hero.id, hero.lead.id))
                        }
                    }
                }
            }
            items(list.drop(1), key = { it.id }) { s ->
                Box(Modifier.padding(horizontal = 20.dp)) {
                    StoryRow(s, app.catalog) { state.open(Page.Story(s.id, s.lead.id)) }
                }
            }
        }
    }
}

/** Runder Filter-Knopf */
@Composable
fun Chip(label: String, on: Boolean, onClick: () -> Unit) {
    Text(
        label,
        style = MaterialTheme.typography.labelLarge.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
        color = if (on) C.bg else C.fg,
        modifier = Modifier.clip(CircleShape).background(if (on) C.fg else Color.Transparent)
            .border(1.dp, if (on) Color.Transparent else C.line, CircleShape)
            .clickable(onClick = onClick).padding(horizontal = 13.dp, vertical = 7.dp),
    )
}

/** Filter-Knopf mit Auswahlliste; „Alle“ setzt zurück. */
@Composable
fun MenuChip(label: String, chosen: String?, options: List<Pair<String, String>>, onPick: (String?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Row(
            Modifier.clip(CircleShape).background(if (chosen != null) C.accentSoft else Color.Transparent)
                .border(1.dp, if (chosen != null) Color.Transparent else C.line, CircleShape)
                .clickable { open = true }.padding(start = 13.dp, end = 8.dp, top = 6.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(chosen ?: label, style = MaterialTheme.typography.labelLarge, color = if (chosen != null) C.accent else C.fg)
            Icon(Icons.Outlined.ExpandMore, contentDescription = null, tint = C.mute, modifier = Modifier.size(18.dp))
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            DropdownMenuItem(text = { Text("Alle") }, onClick = { onPick(null); open = false })
            if (options.isEmpty()) DropdownMenuItem(text = { Text("Noch keine Meldungen", color = C.mute) }, onClick = { open = false }, enabled = false)
            for ((id, title) in options) {
                DropdownMenuItem(text = { Text(title) }, onClick = { onPick(id); open = false })
            }
        }
    }
}
