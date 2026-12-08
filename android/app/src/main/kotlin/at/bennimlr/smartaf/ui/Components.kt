package at.bennimlr.smartaf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.util.Locale

val German: Locale = Locale.GERMAN

/** Kleine Überschrift in Großbuchstaben („TOP-MELDUNGEN“) */
@Composable
fun Kicker(text: String, color: Color = C.mute, modifier: Modifier = Modifier) {
    Text(
        text.uppercase(German), style = MaterialTheme.typography.labelSmall, color = color, modifier = modifier,
        maxLines = 1, overflow = TextOverflow.Ellipsis,
    )
}

/** Seitenkopf: Kicker (z. B. Datum) und große Serifen-Überschrift, rechts optional Knöpfe. */
@Composable
fun PageHeader(kicker: String, title: String, modifier: Modifier = Modifier, trailing: @Composable () -> Unit = {}) {
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Kicker(kicker, C.accent)
            Text(title, style = MaterialTheme.typography.displaySmall)
        }
        trailing()
    }
}

/** Kopfzeile einer Unterseite mit Zurück-Pfeil. */
@Composable
fun BackBar(title: String, onBack: () -> Unit, actions: @Composable () -> Unit = {}) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, contentDescription = "Zurück") }
        Text(title, style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        actions()
    }
}

/** Abschnitt mit Überschrift (Serifen) und optionalem Link rechts. */
@Composable
fun SectionTitle(title: String, modifier: Modifier = Modifier, action: String? = null, onAction: () -> Unit = {}) {
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
        Text(title, style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
        if (action != null) {
            Text(
                action, style = MaterialTheme.typography.labelMedium, color = C.accent,
                modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickableNoRipple(onAction).padding(4.dp),
            )
        }
    }
}

/** Runde Suchleiste. */
@Composable
fun SearchField(query: String, onChange: (String) -> Unit, placeholder: String, modifier: Modifier = Modifier) {
    Row(
        modifier.fillMaxWidth().height(48.dp).clip(RoundedCornerShape(24.dp)).background(C.field).padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Outlined.Search, contentDescription = null, tint = C.mute, modifier = Modifier.size(20.dp))
        Spacer(Modifier.size(10.dp))
        BasicTextField(
            value = query, onValueChange = onChange, singleLine = true,
            textStyle = TextStyle(color = C.fg, fontSize = 15.sp), cursorBrush = SolidColor(C.accent),
            modifier = Modifier.weight(1f),
            decorationBox = { inner ->
                if (query.isEmpty()) Text(placeholder, color = C.mute, fontSize = 15.sp, maxLines = 1)
                inner()
            },
        )
    }
}

/** Karte mit 1-px-Rahmen statt Schatten (wie am Mac). */
fun Modifier.card(c: SmartColors, radius: Int = 14): Modifier =
    this.clip(RoundedCornerShape(radius.dp)).background(c.raise).border(1.dp, c.line, RoundedCornerShape(radius.dp))

/** Hinweis, solange ein Bereich noch leer ist. */
@Composable
fun EmptyNote(text: String, modifier: Modifier = Modifier) {
    Text(text, style = MaterialTheme.typography.bodySmall, modifier = modifier.fillMaxWidth().card(C).padding(16.dp))
}

/** „Montag, 7. Dezember“ */
fun todayKicker(date: LocalDate = LocalDate.now()): String =
    date.format(DateTimeFormatter.ofPattern("EEEE, d. MMMM", German))

/** Begrüßung je nach Tageszeit (wie am Mac) */
fun greeting(time: LocalTime = LocalTime.now()): String = when (time.hour) {
    in 5..10 -> "Guten Morgen"
    in 11..17 -> "Guten Tag"
    in 18..22 -> "Guten Abend"
    else -> "Gute Nacht"
}
