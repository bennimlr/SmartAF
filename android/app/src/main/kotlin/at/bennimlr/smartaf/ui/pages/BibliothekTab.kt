package at.bennimlr.smartaf.ui.pages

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
import androidx.compose.foundation.lazy.staggeredgrid.LazyVerticalStaggeredGrid
import androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridCells
import androidx.compose.foundation.lazy.staggeredgrid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.GraphicEq
import androidx.compose.material.icons.outlined.PictureAsPdf
import androidx.compose.material.icons.outlined.PlayCircle
import androidx.compose.material.icons.outlined.Star
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import at.bennimlr.smartaf.core.Clusterer
import at.bennimlr.smartaf.core.ReadHistory
import at.bennimlr.smartaf.core.ReaderKind
import at.bennimlr.smartaf.core.SavedItem
import at.bennimlr.smartaf.reader.HighlightCard
import at.bennimlr.smartaf.reader.HighlightEditor
import at.bennimlr.smartaf.reader.NoteEditorCard
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.German
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.PageHeader
import at.bennimlr.smartaf.ui.SearchField
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** Bereiche der Bibliothek (wie am Mac) */
enum class LibrarySection(val title: String) {
    GESPEICHERT("Gespeichert"), MARKIERUNGEN("Markierungen"), NOTIZEN("Pinnwand"), GLOSSAR("Glossar"),
    ZEITLEISTE("Zeitleiste"), STATISTIK("Statistik"), QUELLEN("Quellen"), AUSGEBLENDET("Ausgeblendet")
}

/** Suche ohne Groß-/Kleinschreibung und Akzente */
fun matches(query: String, vararg fields: String?): Boolean {
    val q = query.trim()
    if (q.isEmpty()) return true
    val f = Clusterer.fold(q)
    return fields.any { it != null && Clusterer.fold(it).contains(f) }
}

private val savedFormat = DateTimeFormatter.ofPattern("d. MMM, HH:mm", German)
fun dayHM(ms: Long): String = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault()).format(savedFormat)

@Composable
fun BibliothekTab() {
    val app = LocalApp.current
    val lib = app.library
    var section by rememberSaveable { mutableStateOf(LibrarySection.entries.firstOrNull { it.name == app.prefs.string("librarySection") } ?: LibrarySection.GESPEICHERT) }
    var query by rememberSaveable { mutableStateOf("") }

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            Column(Modifier.padding(start = 20.dp, end = 20.dp, top = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                PageHeader("Nur auf diesem Handy", "Bibliothek") { SettingsButton() }
                SearchField(query, { query = it }, "In der Bibliothek suchen")
            }
            LazyRow(contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                items(LibrarySection.entries) { s ->
                    if (s != LibrarySection.AUSGEBLENDET || lib.hidden.isNotEmpty()) {
                        Chip(s.title, section == s) { section = s; app.prefs.putString("librarySection", s.name) }
                    }
                }
            }
            when (section) {
                LibrarySection.GESPEICHERT -> SavedList(query)
                LibrarySection.MARKIERUNGEN -> HighlightList(query)
                LibrarySection.NOTIZEN -> NoteBoard(query)
                LibrarySection.GLOSSAR -> GlossaryList(query)
                LibrarySection.ZEITLEISTE -> TimelineList(query)
                LibrarySection.STATISTIK -> StatsView()
                LibrarySection.QUELLEN -> FavoriteList(query)
                LibrarySection.AUSGEBLENDET -> HiddenList()
            }
        }
        if (section == LibrarySection.NOTIZEN) {
            FloatingActionButton(
                onClick = { lib.newNote() }, containerColor = C.amberSoft, contentColor = C.fg, shape = CircleShape,
                modifier = Modifier.align(Alignment.BottomEnd).padding(18.dp),
            ) { Icon(Icons.Outlined.Add, contentDescription = "Neue Notiz") }
        }
    }
}

@Composable
private fun SavedList(query: String) {
    val lib = LocalApp.current.library
    val state = LocalState.current
    val list = lib.data.saved.filter { matches(query, it.title, it.source, it.url) }
    LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 12.dp, bottom = 40.dp)) {
        if (list.isEmpty()) item {
            EmptyNote(
                if (lib.data.saved.isEmpty()) "Noch nichts gespeichert. Beim Lesen auf das Lesezeichen tippen, oder in einer anderen App „Teilen → SmartAF“ wählen."
                else "Keine Treffer.",
            )
        }
        items(list, key = { it.url }) { item ->
            Row(
                Modifier.fillMaxWidth().clickable { state.open(Page.Reader(item.url, item.title, item.source, item.kind)) }.padding(vertical = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Icon(kindIcon(item), contentDescription = null, tint = C.mute, modifier = Modifier.size(20.dp).padding(top = 2.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Kicker(item.source ?: ReaderKind.host(item.url), C.mute, Modifier.weight(1f, fill = false))
                        Text("· " + dayHM(item.savedAt), style = MaterialTheme.typography.labelSmall, color = C.faint)
                    }
                    Text(item.title, style = MaterialTheme.typography.titleMedium, maxLines = 3, overflow = TextOverflow.Ellipsis)
                    ProgressBadge(item.url, item.kind)
                }
                IconButton(onClick = { lib.removeSaved(item.url) }) { Icon(Icons.Outlined.Close, contentDescription = "Entfernen", tint = C.faint) }
            }
            HorizontalDivider(color = C.line)
        }
    }
}

private fun kindIcon(item: SavedItem) = when (item.kind) {
    ReaderKind.PDF -> Icons.Outlined.PictureAsPdf
    ReaderKind.VIDEO -> Icons.Outlined.PlayCircle
    ReaderKind.AUDIO, ReaderKind.FEED -> Icons.Outlined.GraphicEq
    else -> Icons.Outlined.Description
}

/** „Gelesen“, „Angefangen“, „40 % gehört“ … */
@Composable
fun ProgressBadge(url: String, kind: ReaderKind? = null) {
    val e = LocalApp.current.library.entry(url) ?: return
    val k = kind ?: e.kind
    Text(
        (if (e.done) "✓ " + ReadHistory.doneText(k) else ReadHistory.partText(k, e.progress)),
        style = MaterialTheme.typography.labelSmall, color = if (e.done) C.good else C.mute,
    )
}

@Composable
private fun HighlightList(query: String) {
    val lib = LocalApp.current.library
    val state = LocalState.current
    var editing by rememberSaveable { mutableStateOf<String?>(null) }
    val list = lib.data.highlights.filter { matches(query, it.quote, it.note, it.itemTitle, it.source) }.sortedByDescending { it.createdAt }
    LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 40.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (list.isEmpty()) item {
            EmptyNote(if (lib.data.highlights.isEmpty()) "Noch keine Markierungen. Beim Lesen Text lange antippen und „Markieren“ wählen." else "Keine Treffer.")
        }
        items(list, key = { it.id }) { h ->
            HighlightCard(h, onEdit = { editing = h.id }, onClick = { state.open(Page.Reader(h.url, h.itemTitle, h.source, h.kind)) }, showSource = true)
        }
    }
    editing?.let { id -> lib.data.highlights.firstOrNull { it.id == id }?.let { h -> HighlightEditor(h) { editing = null } } }
}

@Composable
private fun NoteBoard(query: String) {
    val lib = LocalApp.current.library
    val list = lib.board().filter { matches(query, it.title, it.body, it.itemTitle) }
    if (list.isEmpty()) {
        EmptyNote(
            if (lib.data.notes.isEmpty()) "Deine Pinnwand ist leer. Mit + einen Zettel anlegen; Notizen beim Lesen landen auch hier." else "Keine Treffer.",
            Modifier.padding(horizontal = 20.dp),
        )
        return
    }
    LazyVerticalStaggeredGrid(
        columns = StaggeredGridCells.Fixed(2),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 96.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalItemSpacing = 10.dp,
    ) {
        items(list, key = { it.id }) { n -> NoteEditorCard(n, showPage = true) }
    }
}

@Composable
private fun FavoriteList(query: String) {
    val lib = LocalApp.current.library
    val state = LocalState.current
    val list = lib.favorites.filter { matches(query, it.name, it.host) }
    LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 12.dp, bottom = 40.dp)) {
        if (list.isEmpty()) item { EmptyNote("Noch keine Lieblingsquellen. Beim Lesen im Menü „Zu Lieblingsquellen“ wählen.") }
        items(list, key = { it.id }) { s ->
            Row(
                Modifier.fillMaxWidth().clickable { state.open(Page.Reader(s.homepage, s.name, s.name)) }.padding(vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Icon(Icons.Outlined.Star, contentDescription = null, tint = C.amber, modifier = Modifier.size(20.dp))
                Column(Modifier.weight(1f)) {
                    Text(s.name, style = MaterialTheme.typography.titleMedium)
                    Text(s.host, style = MaterialTheme.typography.bodySmall)
                }
                IconButton(onClick = { lib.removeFavorite(s.id) }) { Icon(Icons.Outlined.Close, contentDescription = "Entfernen", tint = C.faint) }
            }
            HorizontalDivider(color = C.line)
        }
    }
}

@Composable
private fun HiddenList() {
    val lib = LocalApp.current.library
    LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 12.dp, bottom = 40.dp)) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Ausgeblendete Meldungen bleiben 30 Tage hier.", style = MaterialTheme.typography.bodySmall, modifier = Modifier.weight(1f))
                if (lib.hidden.isNotEmpty()) TextButton(onClick = { lib.restoreAll() }) { Text("Alle zeigen") }
            }
        }
        items(lib.hidden, key = { it.hiddenAt.toString() + it.title }) { e ->
            Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(e.title, style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Text("ausgeblendet " + dayHM(e.hiddenAt), style = MaterialTheme.typography.labelSmall, color = C.faint)
                }
                TextButton(onClick = { lib.restore(e) }) { Text("Wieder zeigen") }
            }
            HorizontalDivider(color = C.line)
        }
    }
}

