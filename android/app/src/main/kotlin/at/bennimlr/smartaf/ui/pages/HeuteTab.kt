package at.bennimlr.smartaf.ui.pages

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.items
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import at.bennimlr.smartaf.core.Story
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.Dot
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.HeroCard
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.PageHeader
import at.bennimlr.smartaf.ui.SearchField
import at.bennimlr.smartaf.ui.SectionTitle
import at.bennimlr.smartaf.ui.StoryRow
import at.bennimlr.smartaf.ui.Tab
import at.bennimlr.smartaf.ui.card
import at.bennimlr.smartaf.ui.greeting
import at.bennimlr.smartaf.ui.timeAgo
import at.bennimlr.smartaf.ui.todayKicker

/**
 * Heute: bewusst wenig auf einmal. Eilmeldungen (falls es welche gibt), ein Thema des Tages groß und vier weitere
 * Top-Meldungen. Alles andere liegt in den Tabs. Die Suche durchsucht die Meldungen (später auch Lernen und Notizen).
 */
@Composable
fun HeuteTab() {
    val app = LocalApp.current
    val state = LocalState.current
    val news = app.news
    var query by rememberSaveable { mutableStateOf("") }
    androidx.compose.runtime.LaunchedEffect(Unit) { app.learn.loadIfNeeded() }
    val open: (Story) -> Unit = { state.open(Page.Story(it.id, it.lead.id)) }
    val hidden = app.library.hidden
    val top = remember(news.stories, hidden) { news.top(limit = 5) }
    val breaking = remember(news.stories, hidden) { news.breaking().take(3) }

    TabPage {
        item { PageHeader(todayKicker(), greeting()) { SettingsButton() } }
        item { SearchField(query, { query = it }, "Suchen in News, Lernen, Notizen") }
        val q = query.trim()
        if (q.length >= 2) {
            val hits = news.visible.filter { s -> s.articles.any { it.title.contains(q, ignoreCase = true) || it.summary.contains(q, ignoreCase = true) } }.take(30)
            item { SectionTitle(if (hits.isEmpty()) "Nichts gefunden" else "News · ${hits.size}") }
            items(hits, key = { "s-" + it.id }) { s -> StoryRow(s, app.catalog) { open(s) } }
            return@TabPage
        }
        if (breaking.isNotEmpty()) {
            item {
                Column(Modifier.fillMaxWidth().card(C).padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Dot(androidx.compose.ui.graphics.Color(0xFFC0392B)); Kicker("  Eilmeldung", C.fg)
                    }
                    for (s in breaking) {
                        Column(Modifier.fillMaxWidth().clickable { open(s) }) {
                            Text(s.lead.title, style = MaterialTheme.typography.titleMedium, maxLines = 3, overflow = TextOverflow.Ellipsis)
                            Text(news.outletName(s.lead.outletId) + " · " + timeAgo(s.first), style = MaterialTheme.typography.bodySmall)
                        }
                    }
                }
            }
        }
        val hero = top.firstOrNull()
        if (hero == null) {
            item { EmptyNote(if (news.stories.isEmpty()) "Meldungen werden geladen …" else "Gerade keine Top-Meldungen aus den letzten 24 Stunden.") }
        } else {
            item(key = "hero") {
                HeroCard(hero, app.catalog, "Thema des Tages · ${hero.outletIds.size} Quellen", hero.lead.imageUrl ?: app.pageImages.image(hero.lead.link)) { open(hero) }
            }
            if (top.size > 1) {
                item { SectionTitle("Top-Meldungen", action = "Alle News") { state.select(Tab.NEWS) } }
                items(top.drop(1), key = { "t-" + it.id }) { s -> StoryRow(s, app.catalog) { open(s) } }
            }
        }
        // Lernen: eine Folge „An diesem Tag“
        item { OnThisDaySection(app.learn, limit = 1) }
        // Später lesen: bis zu drei gespeicherte, noch nicht fertige Stücke
        val later = app.library.data.saved.filter { app.library.entry(it.url)?.done != true }.take(3)
        if (later.isNotEmpty()) {
            item { SectionTitle("Später lesen", action = "Bibliothek") { state.select(Tab.BIBLIOTHEK) } }
            items(later, key = { "l-" + it.url }) { item ->
                Column(
                    Modifier.fillMaxWidth().clickable { state.open(Page.Reader(item.url, item.title, item.source, item.kind)) }.padding(vertical = 4.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Kicker(item.source ?: at.bennimlr.smartaf.core.ReaderKind.host(item.url))
                    Text(item.title, style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}
