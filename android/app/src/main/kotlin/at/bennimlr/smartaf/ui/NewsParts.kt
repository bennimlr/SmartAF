package at.bennimlr.smartaf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import at.bennimlr.smartaf.core.Catalog
import at.bennimlr.smartaf.core.LeaningBucket
import at.bennimlr.smartaf.core.Story
import coil.compose.AsyncImage

/** „vor 30 Min.“, „vor 2 Std.“, „gestern“ */
fun timeAgo(ms: Long, now: Long = System.currentTimeMillis()): String {
    val min = (now - ms) / 60_000
    return when {
        min < 1 -> "gerade eben"
        min < 60 -> "vor $min Min."
        min < 24 * 60 -> "vor ${min / 60} Std."
        min < 48 * 60 -> "gestern"
        else -> "vor ${min / (24 * 60)} Tagen"
    }
}

/** Fünf kleine Striche für links … rechts, die Stufe des Mediums dunkel. */
@Composable
fun LeaningMini(bucket: LeaningBucket?, modifier: Modifier = Modifier) {
    Row(modifier.width(44.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        for (b in LeaningBucket.entries) {
            Box(
                Modifier.weight(1f).height(4.dp).clip(RoundedCornerShape(2.dp))
                    .background(if (b == bucket) C.fg else C.line)
            )
        }
    }
}

/** „6 Quellen“ */
@Composable
fun SourceCount(n: Int) {
    Text(
        if (n == 1) "1 Quelle" else "$n Quellen", style = MaterialTheme.typography.labelMedium, color = C.mute,
        modifier = Modifier.clip(RoundedCornerShape(6.dp)).background(C.field).padding(horizontal = 7.dp, vertical = 2.dp),
    )
}

/** Eine Meldung in der Liste: Medium, Zeit, Titel, Anriss, Quellen-Zähler, Bild rechts. Lange drücken: ausblenden. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun StoryRow(story: Story, catalog: Catalog, onClick: () -> Unit) {
    val lead = story.lead
    val outlet = catalog.outlet(lead.outletId)
    val lib = LocalApp.current.library
    var menu by remember { mutableStateOf(false) }
    val read = story.articles.any { lib.entry(it.link)?.done == true }
    Box {
    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
        DropdownMenuItem(text = { Text("Meldung ausblenden") }, onClick = { menu = false; lib.hide(story) })
        DropdownMenuItem(
            text = { Text(if (lib.isSaved(lead.link)) "Nicht mehr merken" else "Für später speichern") },
            onClick = { menu = false; lib.toggleSaved(lead.link, lead.title, outlet?.name, at.bennimlr.smartaf.core.ReaderKind.guess(lead.link)) },
        )
    }
    Column(Modifier.fillMaxWidth().combinedClickable(onClick = onClick, onLongClick = { menu = true })) {
        Row(Modifier.padding(vertical = 14.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Kicker(outlet?.name ?: "Weitere Quelle", C.fg, Modifier.weight(1f, fill = false))
                    Text("· " + timeAgo(story.latest), style = MaterialTheme.typography.bodySmall, maxLines = 1)
                }
                Text(lead.title, style = MaterialTheme.typography.titleMedium, maxLines = 4, overflow = TextOverflow.Ellipsis)
                if (lead.summary.isNotEmpty()) {
                    Text(lead.summary, style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    SourceCount(story.outletIds.size)
                    LeaningMini(outlet?.leaning?.let { LeaningBucket.of(it.value) })
                    if (read) Text("✓ Gelesen", style = MaterialTheme.typography.labelSmall, color = C.good)
                    if (lib.isSaved(lead.link)) Text("Gespeichert", style = MaterialTheme.typography.labelSmall, color = C.accent)
                }
            }
            lead.imageUrl?.let { url ->
                AsyncImage(
                    model = url, contentDescription = null, contentScale = ContentScale.Crop,
                    modifier = Modifier.size(84.dp).clip(RoundedCornerShape(10.dp)).background(C.field),
                )
            }
        }
        HorizontalDivider(color = C.line)
    }
    }
}

/** Große Karte mit Bild und Titel darauf (Top-Meldung, Thema des Tages). */
@Composable
fun HeroCard(story: Story, catalog: Catalog, kicker: String, image: String?, onClick: () -> Unit) {
    Box(
        Modifier.fillMaxWidth().height(240.dp).clip(RoundedCornerShape(16.dp))
            .background(Brush.linearGradient(listOf(Color(0xFF8C9BAA), Color(0xFF29313A))))
            .clickable(onClick = onClick)
    ) {
        if (image != null) {
            AsyncImage(model = image, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        }
        Column(
            Modifier.align(Alignment.BottomStart).fillMaxWidth()
                .background(Brush.verticalGradient(listOf(Color.Transparent, Color(0xB3000000))))
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Kicker(kicker, Color(0xFFF4E2B8))
            Text(
                story.lead.title, style = MaterialTheme.typography.headlineSmall, color = Color.White,
                maxLines = 4, overflow = TextOverflow.Ellipsis,
            )
            Text(
                (catalog.outlet(story.lead.outletId)?.name ?: "") + " · " + timeAgo(story.latest),
                style = MaterialTheme.typography.labelMedium, color = Color(0xDDFFFFFF),
            )
        }
    }
}

/** Kleiner farbiger Punkt (z. B. Eilmeldung). */
@Composable
fun Dot(color: Color, size: Int = 8) {
    Box(Modifier.size(size.dp).clip(CircleShape).background(color))
}

/** Farbe je Ausrichtung wie am Mac: blau-violett (links) über grau zu ocker (rechts), bewusst ohne Parteifarben. */
fun leaningColor(v: Double): Color = when (LeaningBucket.of(v)) {
    LeaningBucket.LINKS -> Color(0xFF5C54BF)
    LeaningBucket.MITTE_LINKS -> Color(0xFF8C8CD1)
    LeaningBucket.MITTE -> Color(0xFF999999)
    LeaningBucket.MITTE_RECHTS -> Color(0xFFD9A861)
    LeaningBucket.RECHTS -> Color(0xFFB87826)
}

/** Typischer Wert je Stufe (für Punkte in Überschriften) */
val LeaningBucket.sample: Double
    get() = when (this) {
        LeaningBucket.LINKS -> -0.8
        LeaningBucket.MITTE_LINKS -> -0.33
        LeaningBucket.MITTE -> 0.0
        LeaningBucket.MITTE_RECHTS -> 0.33
        LeaningBucket.RECHTS -> 0.8
    }
