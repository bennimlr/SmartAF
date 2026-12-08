package at.bennimlr.smartaf.ui.pages

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import at.bennimlr.smartaf.data.NewsStore
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.PageHeader
import at.bennimlr.smartaf.ui.SearchField
import at.bennimlr.smartaf.ui.greeting
import at.bennimlr.smartaf.ui.todayKicker

/** Gemeinsamer Rahmen der Tabs: Liste mit Seitenrand und Abstand zwischen den Abschnitten. */
@Composable
fun TabPage(content: LazyListScope.() -> Unit) {
    LazyColumn(
        contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 20.dp, bottom = 32.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
        content = content,
    )
}

@Composable
fun SettingsButton() {
    val state = LocalState.current
    IconButton(onClick = { state.open(Page.Settings) }) { Icon(Icons.Outlined.Settings, contentDescription = "Einstellungen") }
}

@Composable
fun HeuteTab() {
    var query by rememberSaveable { mutableStateOf("") }
    TabPage {
        item { PageHeader(todayKicker(), greeting()) { SettingsButton() } }
        item { SearchField(query, { query = it }, "Suchen in News, Lernen, Notizen") }
        item { EmptyNote("Hier erscheinen das Thema des Tages, „An diesem Tag“ und „Später lesen“.") }
    }
}

@Composable
fun NewsTab() {
    val news = LocalApp.current.news
    TabPage {
        item { PageHeader(newsStatus(news), "News") { SettingsButton() } }
        if (news.stories.isEmpty()) item { EmptyNote(if (news.phase == NewsStore.Phase.FAILED) "Keine Verbindung. Ziehe später nochmal." else "Meldungen werden geladen …") }
        items(news.top(limit = 30), key = { it.id }) { s ->
            Text(s.lead.title, style = MaterialTheme.typography.titleMedium)
        }
    }
}

/** „412 Meldungen aus 61 Feeds · 14:05“ */
fun newsStatus(news: NewsStore): String {
    val time = news.updated?.let {
        java.time.Instant.ofEpochMilli(it).atZone(java.time.ZoneId.systemDefault()).toLocalTime()
            .format(java.time.format.DateTimeFormatter.ofPattern("HH:mm"))
    }
    val loading = if (news.phase == NewsStore.Phase.LOADING) " · lädt …" else ""
    return "${news.articleCount} Meldungen aus ${news.activeFeeds.size} Feeds" + (time?.let { " · $it" } ?: "") + loading
}

@Composable
fun LernenTab() {
    TabPage {
        item { PageHeader("12 Kategorien", "Lernen") }
        item { EmptyNote("Lernkategorien, Thema des Tages und Lernpakete folgen.") }
    }
}

@Composable
fun MonitorTab() {
    TabPage {
        item { PageHeader("Nachrichtenlage", "Monitor") }
        item { EmptyNote("Die Weltkarte folgt.") }
    }
}

@Composable
fun BibliothekTab() {
    TabPage {
        item { PageHeader("Nur auf diesem Handy", "Bibliothek") }
        item { EmptyNote("Gespeichertes, Markierungen und Notizen erscheinen hier.") }
    }
}

