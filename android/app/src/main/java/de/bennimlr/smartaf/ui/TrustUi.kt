package de.bennimlr.smartaf.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import de.bennimlr.smartaf.*

/** 1–5 dots + a tiny left/right scale next to the source. Amber when low (marked, never hidden). Tap: why. */
@Composable
fun TrustBadge(source: String, title: String, link: String, summary: String = "", topicId: String? = null, outlets: Int? = null,
               modifier: Modifier = Modifier) {
    val v = AppModel.version
    val r = remember(source, title, outlets, v) { AppModel.trust(source, title, link, summary, outlets) }
    val lean = remember(source, topicId) { Trust.leaning(source, topicId) }
    var open by remember { mutableStateOf(false) }
    Row(modifier.clip(CircleShape).clickable { open = true }.padding(horizontal = 4.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically) {
        TrustDots(r)
        if (lean is Trust.LeaningState.Rated) { Spacer(Modifier.width(6.dp)); LeaningMini(lean.value) }
    }
    if (open) TrustSheet(source, r, lean) { open = false }
}

@Composable
fun TrustDots(r: Trust.Result, size: Int = 5) {
    val color = if (r.isLow) T.c.amber else T.c.mute
    Row(Modifier.alpha(if (r.thinData) 0.6f else 1f), horizontalArrangement = Arrangement.spacedBy(2.5.dp)) {
        for (n in 1..5) {
            Box(Modifier.size(size.dp).clip(CircleShape)
                .background(if (n <= r.dots) color else androidx.compose.ui.graphics.Color.Transparent)
                .border(0.8.dp, if (n <= r.dots) color else T.c.faint, CircleShape))
        }
    }
}

@Composable
fun LeaningMini(value: Double, width: Int = 24) {
    Box(Modifier.width(width.dp).height(6.dp), contentAlignment = Alignment.CenterStart) {
        Box(Modifier.fillMaxWidth().height(1.dp).background(T.c.faint))
        Box(Modifier.offset(x = (width / 2f - 0.5f).dp).width(1.dp).height(5.dp).background(T.c.faint))
        Box(Modifier.offset(x = (((value + 1) / 2) * (width - 5)).toFloat().dp).size(5.dp).clip(CircleShape).background(T.c.mute))
    }
}

@Composable
private fun Caption(text: String) {
    Text(text, style = T.sans(10.5f, FontWeight.SemiBold).copy(letterSpacing = 0.8.sp), color = T.c.mute, modifier = Modifier.padding(top = 18.dp, bottom = 6.dp))
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TrustSheet(source: String, r: Trust.Result, lean: Trust.LeaningState, onDismiss: () -> Unit) {
    val ctx = LocalContext.current
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = T.c.bg, dragHandle = { BottomSheetDefaults.DragHandle(color = T.c.line) }) {
        Column(Modifier.padding(horizontal = 20.dp).padding(bottom = 28.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(r.outlet?.name ?: source.substringBefore(" – "), style = T.serif(20, FontWeight.SemiBold), color = T.c.fg, modifier = Modifier.weight(1f))
                TrustDots(r, 8)
                Text("  " + r.label, style = T.sans(13), color = T.c.mute)
            }
            if (r.isLow) Text("Niedriger Wert: hier lieber eine zweite Quelle lesen. Die Meldung bleibt sichtbar.",
                style = T.sans(13), color = T.c.amber, modifier = Modifier.padding(top = 8.dp))

            Caption("VERTRAUEN")
            r.reasons.forEach { reason ->
                Row(Modifier.padding(vertical = 3.dp), verticalAlignment = Alignment.Top) {
                    Text(reason.text, style = T.sans(13.5f), color = T.c.fg, modifier = Modifier.weight(1f))
                    if (Math.abs(reason.delta) >= 0.05) Text((if (reason.delta > 0) "+" else "−") + Trust.label(Math.abs(reason.delta)),
                        style = T.sans(12.5f), color = if (reason.delta > 0) T.c.good else T.c.amber, modifier = Modifier.padding(start = 8.dp))
                }
            }
            if (r.thinData) Text("Wenig Daten: deine Sterne am Ende jedes Beitrags zählen hier mit.", style = T.sans(12.5f), color = T.c.mute,
                modifier = Modifier.padding(top = 4.dp))

            Caption("POLITISCHE AUSRICHTUNG")
            when (lean) {
                is Trust.LeaningState.Rated -> {
                    LeaningScale(lean.value)
                    Text("${lean.label} – laut ${lean.basis?.label ?: "externer Einstufung"}", style = T.sans(12.5f), color = T.c.mute, modifier = Modifier.padding(top = 6.dp))
                }
                Trust.LeaningState.Unrated -> {
                    LeaningScale(null)
                    Text("Noch nicht eingestuft. Es gibt keinen erfundenen Wert.", style = T.sans(12.5f), color = T.c.mute, modifier = Modifier.padding(top = 6.dp))
                }
                Trust.LeaningState.Unpolitical -> Text("Unpolitische Quelle (Wissenschaft, Erklärstück, Nachschlagewerk)", style = T.sans(13), color = T.c.mute)
            }

            val links = (r.reasons.mapNotNull { it.basis } + listOfNotNull((lean as? Trust.LeaningState.Rated)?.basis)).distinctBy { it.url }
            if (links.isNotEmpty()) {
                Caption("QUELLEN")
                links.forEach { b ->
                    Text(b.label, style = T.sans(12.5f).copy(textDecoration = TextDecoration.Underline), color = T.c.accent,
                        modifier = Modifier.padding(vertical = 3.dp).clickable { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(b.url))) })
                }
            }
        }
    }
}

@Composable
fun LeaningScale(value: Double?) {
    Column {
        BoxWithConstraints(Modifier.fillMaxWidth().height(12.dp), contentAlignment = Alignment.CenterStart) {
            val w = maxWidth
            Box(Modifier.fillMaxWidth().height(2.dp).background(T.c.line))
            for (i in 0..4) Box(Modifier.offset(x = (w - 1.dp) * (i / 4f)).width(1.dp).height(7.dp).background(T.c.faint))
            if (value != null) Box(Modifier.offset(x = (w - 10.dp) * ((value + 1) / 2).toFloat()).size(10.dp).clip(CircleShape).background(T.c.fg))
        }
        Row(Modifier.fillMaxWidth().padding(top = 4.dp)) {
            Text("links", style = T.sans(11), color = T.c.mute)
            Spacer(Modifier.weight(1f)); Text("Mitte", style = T.sans(11), color = T.c.mute); Spacer(Modifier.weight(1f))
            Text("rechts", style = T.sans(11), color = T.c.mute)
        }
    }
}
