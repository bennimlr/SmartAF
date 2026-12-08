package at.bennimlr.smartaf.ui

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable

/** Öffnet einen Link in der App (Lesemodus, PDF, Video, Podcast je nach Art). Nie ein externes Fenster. */
@Composable
fun rememberOpenLink(): (url: String, title: String) -> Unit {
    val state = LocalState.current
    return { url, title -> state.open(Page.Reader(url, title)) }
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
