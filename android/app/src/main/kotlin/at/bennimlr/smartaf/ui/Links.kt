package at.bennimlr.smartaf.ui

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalUriHandler

/** Öffnet einen Link. Bis zum Lesemodus (Schritt 5) im Browser des Handys. */
@Composable
fun rememberOpenLink(): (url: String, title: String) -> Unit {
    val uri = LocalUriHandler.current
    return { url, _ -> runCatching { uri.openUri(url) } }
}

/** Android-Teilen-Menü mit Titel und Link */
fun share(context: Context, title: String, url: String) {
    val send = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_SUBJECT, title)
        putExtra(Intent.EXTRA_TEXT, "$title\n$url")
    }
    context.startActivity(Intent.createChooser(send, "Teilen").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}
