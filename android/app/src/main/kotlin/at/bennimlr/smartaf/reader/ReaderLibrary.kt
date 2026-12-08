package at.bennimlr.smartaf.reader

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Bookmark
import androidx.compose.material.icons.outlined.BookmarkBorder
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.EditNote
import androidx.compose.material.icons.outlined.RadioButtonUnchecked
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import at.bennimlr.smartaf.core.Highlight
import at.bennimlr.smartaf.core.Note
import at.bennimlr.smartaf.core.NoteColor
import at.bennimlr.smartaf.core.ReadHistory
import at.bennimlr.smartaf.core.ReaderKind
import at.bennimlr.smartaf.core.Transcript
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.Page

/** Lesezeichen (Speichern) und Haken (gelesen/angeschaut/gehört) in der Leiste. */
@Composable
fun LibraryActions(page: Page.Reader, title: String) {
    val lib = LocalApp.current.library
    val saved = lib.isSaved(page.url)
    IconButton(onClick = { lib.toggleSaved(page.url, title.ifEmpty { page.title }, page.source, page.kind) }) {
        Icon(if (saved) Icons.Outlined.Bookmark else Icons.Outlined.BookmarkBorder, contentDescription = if (saved) "Gespeichert" else "Speichern", tint = if (saved) C.accent else C.mute)
    }
    if (page.kind != ReaderKind.FEED) {
        val done = lib.entry(page.url)?.done == true
        IconButton(onClick = { lib.setDone(page.url, page.kind, !done) }) {
            Icon(
                if (done) Icons.Outlined.CheckCircle else Icons.Outlined.RadioButtonUnchecked,
                contentDescription = (if (done) "Als nicht " else "Als ") + ReadHistory.doneText(page.kind).lowercase() + " markieren",
                tint = if (done) C.good else C.mute,
            )
        }
    }
}

/** Runder Notiz-Knopf unten rechts beim Lesen */
@Composable
fun NoteFab(count: Int, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Box(modifier) {
        FloatingActionButton(onClick = onClick, containerColor = C.amberSoft, contentColor = C.fg, shape = CircleShape) {
            Icon(Icons.Outlined.EditNote, contentDescription = "Notizen und Markierungen")
        }
        if (count > 0) {
            Text(
                "$count", style = MaterialTheme.typography.labelSmall, color = Color.White,
                modifier = Modifier.align(Alignment.TopEnd).clip(CircleShape).background(C.accent).padding(horizontal = 6.dp, vertical = 1.dp),
            )
        }
    }
}

/** Blatt mit allem zu dieser Seite: Markierungen, Notizen, Haftnotizen. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PageNotesSheet(
    page: Page.Reader,
    title: String,
    onDismiss: () -> Unit,
    onSeek: ((Double) -> Unit)? = null,
    onAddSticky: (() -> Unit)? = null,
    stickiesVisible: Boolean = true,
    onToggleStickies: ((Boolean) -> Unit)? = null,
) {
    val lib = LocalApp.current.library
    var editing by remember { mutableStateOf<Highlight?>(null) }
    val highlights = lib.highlights(page.url)
    val notes = lib.notes(page.url)
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = C.raise) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).navigationBarsPadding().padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Kicker("Notizen zu dieser Seite")
            Text(title.ifEmpty { page.title }, style = MaterialTheme.typography.titleLarge, maxLines = 3, overflow = TextOverflow.Ellipsis)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TextButton(onClick = { lib.newNote(url = page.url, itemTitle = title.ifEmpty { page.title }) }) { Text("Neue Notiz") }
                if (onAddSticky != null) TextButton(onClick = { onAddSticky(); onDismiss() }) { Text("Haftnotiz auf die Seite") }
            }
            if (onToggleStickies != null && notes.any { it.isSticky }) {
                TextButton(onClick = { onToggleStickies(!stickiesVisible) }) { Text(if (stickiesVisible) "Haftnotizen ausblenden" else "Haftnotizen einblenden") }
            }
            for (n in notes) NoteEditorCard(n)
            if (highlights.isNotEmpty()) {
                HorizontalDivider(color = C.line)
                Kicker("Markierungen · ${highlights.size}", C.amberText)
                for (h in highlights) {
                    HighlightCard(h, onEdit = { editing = h }, onClick = h.timestamp?.let { t -> onSeek?.let { s -> { s(t); onDismiss() } } })
                }
            }
            if (notes.isEmpty() && highlights.isEmpty()) {
                Text(
                    if (page.kind == ReaderKind.ARTICLE) "Text lange antippen und „Markieren“ wählen. Notizen bleiben bei dieser Seite."
                    else "Im Transkript eine Zeile lange antippen, um sie mit Zeitstempel zu markieren.",
                    style = MaterialTheme.typography.bodySmall,
                )
            }
        }
    }
    editing?.let { h -> HighlightEditor(h) { editing = null } }
}

/** Markierung mit Zitat (gelb hinterlegt), Notiz und Zeitstempel. */
@Composable
fun HighlightCard(h: Highlight, onEdit: () -> Unit, onClick: (() -> Unit)? = null, showSource: Boolean = false) {
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).border(1.dp, C.line, RoundedCornerShape(10.dp))
            .clickable { (onClick ?: onEdit)() }.padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (showSource) Kicker((h.source ?: ReaderKind.host(h.url)) + " · " + h.itemTitle.take(60))
        Row(verticalAlignment = Alignment.Top) {
            if (h.timestamp != null) {
                Text(Transcript.clock(h.timestamp!!), style = MaterialTheme.typography.labelSmall, color = C.accent, modifier = Modifier.padding(end = 8.dp, top = 3.dp))
            }
            Text(
                h.quote, style = MaterialTheme.typography.bodyMedium.copy(fontStyle = FontStyle.Italic),
                modifier = Modifier.weight(1f).background(C.amberSoft).padding(horizontal = 4.dp, vertical = 2.dp),
                maxLines = 8, overflow = TextOverflow.Ellipsis,
            )
        }
        if (h.note.isNotBlank()) Text(h.note, style = MaterialTheme.typography.bodySmall, color = C.fg)
        Text("Notiz bearbeiten", style = MaterialTheme.typography.labelSmall, color = C.accent, modifier = Modifier.clickable(onClick = onEdit))
    }
}

/** Notiz zu einer Markierung schreiben oder die Markierung löschen. */
@Composable
fun HighlightEditor(h: Highlight, onClose: () -> Unit) {
    val lib = LocalApp.current.library
    var text by remember(h.id) { mutableStateOf(h.note) }
    AlertDialog(
        onDismissRequest = onClose,
        containerColor = C.raise,
        title = { Text("Markierung", style = MaterialTheme.typography.titleLarge) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(h.quote, style = MaterialTheme.typography.bodyMedium.copy(fontStyle = FontStyle.Italic), maxLines = 6, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.background(C.amberSoft).padding(4.dp))
                OutlinedTextField(text, { text = it }, label = { Text("Deine Notiz") }, modifier = Modifier.fillMaxWidth().heightIn(min = 100.dp))
            }
        },
        confirmButton = { TextButton(onClick = { lib.updateHighlight(h.copy(note = text.trim())); onClose() }) { Text("Fertig") } },
        dismissButton = { TextButton(onClick = { lib.deleteHighlight(h.id); onClose() }) { Text("Löschen", color = Color(0xFFC0392B)) } },
    )
}

/** Zettel zum direkten Bearbeiten (Farbe, Anheften, Löschen). Speichert beim Tippen. */
@Composable
fun NoteEditorCard(n: Note, modifier: Modifier = Modifier, showPage: Boolean = false) {
    val lib = LocalApp.current.library
    var body by remember(n.id) { mutableStateOf(n.body) }
    val bg = Color(n.color.argb)
    Column(
        modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(bg).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (showPage && n.itemTitle != null) Text(n.itemTitle!!, style = MaterialTheme.typography.labelSmall, color = Color(0xFF5A5650), maxLines = 1, overflow = TextOverflow.Ellipsis)
        androidx.compose.foundation.text.BasicTextField(
            value = body,
            onValueChange = { body = it; lib.updateNote(n.copy(body = it)) },
            textStyle = MaterialTheme.typography.bodyMedium.copy(color = Color(0xFF2B2B2B)),
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
            decorationBox = { inner ->
                if (body.isEmpty()) Text("Notiz …", style = MaterialTheme.typography.bodyMedium, color = Color(0x802B2B2B))
                inner()
            },
        )
        Row(verticalAlignment = Alignment.CenterVertically) {
            for (c in NoteColor.entries) {
                Box(
                    Modifier.padding(end = 6.dp).size(18.dp).clip(CircleShape).background(Color(c.argb))
                        .border(if (c == n.color) 2.dp else 1.dp, if (c == n.color) Color(0xFF2B2B2B) else Color(0x332B2B2B), CircleShape)
                        .clickable { lib.updateNote(n.copy(color = c)) }
                )
            }
            Spacer(Modifier.weight(1f))
            if (n.isSticky) Text("Haftnotiz", style = MaterialTheme.typography.labelSmall, color = Color(0xFF5A5650), modifier = Modifier.padding(end = 8.dp))
            Text(
                if (n.pinned) "Gepinnt" else "Anpinnen", style = MaterialTheme.typography.labelSmall,
                color = if (n.pinned) Color(0xFF2E56C9) else Color(0xFF5A5650),
                modifier = Modifier.clickable { lib.updateNote(n.copy(pinned = !n.pinned)) }.padding(4.dp),
            )
            Spacer(Modifier.width(4.dp))
            Icon(Icons.Outlined.Delete, contentDescription = "Notiz löschen", tint = Color(0xFF5A5650), modifier = Modifier.size(20.dp).clickable { lib.deleteNote(n.id) })
        }
    }
}
