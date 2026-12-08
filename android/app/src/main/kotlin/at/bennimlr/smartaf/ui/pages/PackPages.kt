package at.bennimlr.smartaf.ui.pages

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.CheckBox
import androidx.compose.material.icons.outlined.CheckBoxOutlineBlank
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import at.bennimlr.smartaf.core.NewsFilter
import at.bennimlr.smartaf.core.Pack
import at.bennimlr.smartaf.core.PackProgress
import at.bennimlr.smartaf.core.PackPrompt
import at.bennimlr.smartaf.ui.BackBar
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.SectionTitle
import at.bennimlr.smartaf.ui.StoryRow
import at.bennimlr.smartaf.ui.card

/** Lernpakete im Lernen-Tab: Karten mit Fortschritt und „Paket einfügen“. */
@Composable
fun LearnPacksSection() {
    val app = LocalApp.current
    val state = LocalState.current
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle("Lernpakete", action = "Paket einfügen") { state.open(Page.PastePack) }
        if (app.packs.packs.isEmpty()) {
            Text(
                "Noch keine Pakete. Unter „Paket einfügen“ gibst du ein Thema ein, kopierst den Prompt für Claude und fügst die Antwort ein.",
                style = MaterialTheme.typography.bodySmall,
            )
        }
        for (p in app.packs.packs) PackCard(p) { state.open(Page.PackPage(p.id)) }
    }
}

@Composable
private fun PackCard(p: Pack, onClick: () -> Unit) {
    val (done, total) = LocalApp.current.packs.progress(p)
    val color = p.color?.let(::hexColor) ?: C.accent
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(color.copy(alpha = 0.10f)).clickable(onClick = onClick).padding(14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(Modifier.size(42.dp).clip(RoundedCornerShape(10.dp)).background(color), contentAlignment = Alignment.Center) {
            Icon(categoryIcon(p.id), contentDescription = null, tint = Color.White)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(p.title, style = MaterialTheme.typography.titleMedium)
            Text("${p.steps.size} Schritte · ${p.steps.sumOf { it.resources.size }} Quellen · $done von $total erledigt", style = MaterialTheme.typography.labelSmall, color = C.mute)
            LinearProgressIndicator(progress = { if (total == 0) 0f else done.toFloat() / total }, color = color, trackColor = C.line, modifier = Modifier.fillMaxWidth())
        }
    }
}

/** Ein Paket: Lernpfad mit Schritten zum Abhaken, weitere Quellen, Feeds und aktuelle Meldungen dazu. */
@Composable
fun PackPage(page: Page.PackPage) {
    val app = LocalApp.current
    val state = LocalState.current
    val p = app.packs.pack(page.id)
    var confirm by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        BackBar("Lernen", { state.back() }) {
            if (p != null) TextButton(onClick = { confirm = true }) { Text("Entfernen", color = Color(0xFFC0392B)) }
        }
        if (p == null) { EmptyNote("Paket nicht gefunden.", Modifier.padding(20.dp)); return }
        val (done, total) = app.packs.progress(p)
        val news = remember(app.news.stories, p.id) {
            val ids = p.newsFeeds.map { it.id }.toSet()
            if (ids.isEmpty()) emptyList() else app.news.filtered(NewsFilter(feedIds = ids, packTitle = p.title)).sortedByDescending { it.latest }.take(5)
        }
        LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 40.dp)) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.padding(bottom = 8.dp)) {
                    Kicker("Lernpaket", p.color?.let(::hexColor) ?: C.accent)
                    Text(p.title, style = MaterialTheme.typography.displaySmall)
                    Text("$done von $total erledigt", style = MaterialTheme.typography.bodySmall)
                }
            }
            p.steps.forEachIndexed { i, step ->
                item(key = "s$i") { Text("${i + 1}. ${step.title}", style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(top = 18.dp, bottom = 4.dp)) }
                items(step.resources.withIndex().toList(), key = { "s$i-" + it.index }) { (j, r) ->
                    val key = PackProgress.key(p, r)
                    val isDone = app.packs.isDone(key)
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        IconButton(onClick = { app.packs.toggleDone(key) }) {
                            Icon(if (isDone) Icons.Outlined.CheckBox else Icons.Outlined.CheckBoxOutlineBlank, contentDescription = if (isDone) "Erledigt" else "Als erledigt markieren", tint = if (isDone) C.good else C.mute)
                        }
                        Box(Modifier.weight(1f)) { ResourceRow(p.resource(r, i * 100 + j)) }
                    }
                }
            }
            if (!p.more.isNullOrEmpty()) {
                item { SectionTitle("Zum Weiterlesen", Modifier.padding(top = 20.dp)) }
                items(p.more!!.withIndex().toList(), key = { "m" + it.index }) { (j, r) -> ResourceRow(p.resource(r, 10_000 + j)) }
            }
            if (news.isNotEmpty()) {
                item { SectionTitle("Aktuelle Meldungen dazu", Modifier.padding(top = 20.dp)) }
                items(news, key = { "n" + it.id }) { s -> StoryRow(s, app.catalog) { state.open(Page.Story(s.id, s.lead.id)) } }
            }
            if (!p.feeds.isNullOrEmpty()) item {
                Text(
                    "Feeds in den News: " + p.feeds!!.joinToString { it.name },
                    style = MaterialTheme.typography.labelSmall, color = C.faint, modifier = Modifier.padding(top = 16.dp),
                )
            }
        }
    }
    if (confirm && p != null) {
        AlertDialog(
            onDismissRequest = { confirm = false }, containerColor = C.raise,
            title = { Text("„${p.title}“ entfernen?") },
            text = { Text("Das Paket und seine Feeds verschwinden aus der App. Du kannst es jederzeit wieder einfügen.") },
            confirmButton = { TextButton(onClick = { confirm = false; state.back(); app.packs.remove(p) }) { Text("Entfernen", color = Color(0xFFC0392B)) } },
            dismissButton = { TextButton(onClick = { confirm = false }) { Text("Abbrechen") } },
        )
    }
}

private fun clipboardText(context: Context): String? {
    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    return cm.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(context)?.toString()
}

private fun copy(context: Context, text: String) {
    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    cm.setPrimaryClip(ClipData.newPlainText("SmartAF-Prompt", text))
}

/** Lernpaket einfügen: 1. Thema → Prompt kopieren, 2. Antwort einfügen, Vorschau prüfen, hinzufügen. */
@Composable
fun PastePackPage() {
    val app = LocalApp.current
    val state = LocalState.current
    val context = LocalContext.current
    var topic by rememberSaveable { mutableStateOf("") }
    var text by rememberSaveable { mutableStateOf("") }
    var copied by remember { mutableStateOf(false) }
    val parsed = remember(text) { if (text.isBlank()) null else runCatching { Pack.parse(text) } }
    Column(Modifier.fillMaxSize()) {
        BackBar("Lernpaket einfügen", { state.back() })
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 40.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("1. Thema eingeben und den Prompt kopieren. Ihn in einen Chat mit Claude einfügen.", style = MaterialTheme.typography.bodyMedium)
            OutlinedTextField(topic, { topic = it; copied = false }, label = { Text("Thema, z. B. Kalter Krieg") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            OutlinedButton(onClick = { copy(context, PackPrompt.text(topic, app.packPrompt)); copied = true }, enabled = topic.isNotBlank() && app.packPrompt.isNotEmpty()) {
                Text(if (copied) "Prompt kopiert ✓" else "Prompt kopieren")
            }
            HorizontalDivider(color = C.line)
            Text("2. Die Antwort von Claude hier einfügen. Auch möglich: in Claude „Teilen → SmartAF“ oder eine .json-Datei öffnen.", style = MaterialTheme.typography.bodyMedium)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = { clipboardText(context)?.let { text = it } }) { Text("Aus Zwischenablage einfügen") }
                if (text.isNotEmpty()) TextButton(onClick = { text = "" }) { Text("Leeren") }
            }
            OutlinedTextField(text, { text = it }, label = { Text("Paket (JSON)") }, modifier = Modifier.fillMaxWidth().heightIn(min = 140.dp), maxLines = 12)
            parsed?.onFailure { e -> Text(e.message ?: "Ungültiges Paket", style = MaterialTheme.typography.bodySmall, color = Color(0xFFC0392B)) }
            parsed?.onSuccess { p ->
                Column(Modifier.fillMaxWidth().card(C).padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Kicker("Vorschau")
                    Text(p.title, style = MaterialTheme.typography.titleLarge)
                    Text("${p.steps.size} Schritte · ${p.allResources.size} Quellen · ${p.feeds.orEmpty().size} News-Feeds", style = MaterialTheme.typography.bodySmall)
                    for (s in p.steps.take(6)) Text("• " + s.title, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    val sources = p.allResources.map { it.source }.distinct()
                    Text("Quellen: " + sources.take(8).joinToString() + if (sources.size > 8) " …" else "", style = MaterialTheme.typography.labelSmall, color = C.mute)
                    for (w in p.warnings(app.learning.categories.map { it.id }.toSet())) Text("Hinweis: $w", style = MaterialTheme.typography.labelSmall, color = C.amberText)
                    if (app.packs.pack(p.id) != null) Text("Ein Paket mit dieser ID gibt es schon, es wird ersetzt.", style = MaterialTheme.typography.labelSmall, color = C.mute)
                }
                Button(
                    onClick = { runCatching { app.packs.add(text) }.onSuccess { added -> state.replaceTop(Page.PackPage(added.id)) } },
                    colors = ButtonDefaults.buttonColors(containerColor = C.accent),
                ) {
                    Icon(Icons.Outlined.Add, contentDescription = null); Text(" Paket hinzufügen")
                }
            }
            Text("Die App schreibt keine Inhalte: Ein Paket enthält nur Titel und Links zu seriösen Quellen. Nur https-Adressen.", style = MaterialTheme.typography.labelSmall, color = C.faint)
        }
    }
}
