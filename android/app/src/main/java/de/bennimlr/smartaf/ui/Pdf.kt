package de.bennimlr.smartaf.ui

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.ParcelFileDescriptor
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import de.bennimlr.smartaf.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/** The Android WebView cannot show PDFs: download once and render the pages in the app (PdfRenderer) */
object PdfFiles {
    fun isPDF(url: String) = runCatching { URL(url).path.lowercase().endsWith(".pdf") }.getOrDefault(false)

    suspend fun file(ctx: android.content.Context, url: String): File? = withContext(Dispatchers.IO) {
        val f = File(ctx.cacheDir, "pdf-" + Integer.toHexString(url.hashCode()) + ".pdf")
        if (f.exists() && f.length() > 0) return@withContext f
        var u = url
        repeat(6) {
            val c = (URL(u).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = false; connectTimeout = 20000; readTimeout = 60000
                setRequestProperty("User-Agent", Net.UA)
            }
            try {
                val code = c.responseCode
                if (code in 300..399) { u = URL(URL(u), c.getHeaderField("Location") ?: return@withContext null).toString(); return@repeat }
                if (code !in 200..299) return@withContext null
                val tmp = File(f.path + ".part")
                c.inputStream.use { input -> tmp.outputStream().use { input.copyTo(it) } }
                tmp.renameTo(f)
                return@withContext f
            } catch (_: Exception) { return@withContext null } finally { c.disconnect() }
        }
        null
    }
}

@Composable
fun PdfScreen(item0: LearnItem) {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val v = AppModel.version
    val item = remember(v) { AppModel.progress.item(item0.id) ?: item0 }
    var file by remember { mutableStateOf<File?>(null) }
    var failed by remember { mutableStateOf(false) }
    var showDone by remember { mutableStateOf(false) }
    val renderer = remember(file) { file?.let { runCatching { PdfRenderer(ParcelFileDescriptor.open(it, ParcelFileDescriptor.MODE_READ_ONLY)) }.getOrNull() } }
    val lock = remember { Mutex() }
    val list = rememberLazyListState()
    LaunchedEffect(item0.id) {
        AppModel.change { it.markSeen(item0.id, AppModel.today) }
        file = PdfFiles.file(ctx, item0.url)
        failed = file == null
    }
    DisposableEffect(renderer) {
        onDispose {
            val pages = renderer?.pageCount ?: 0
            if (pages > 0 && AppModel.progress.status(item0.id) != ItemStatus.DONE) {
                val p = (list.firstVisibleItemIndex + 1).toDouble() / pages
                if (p > 0.02) AppModel.change { it.setProgress(item, p, AppModel.today) }
            }
            runCatching { renderer?.close() }
        }
    }
    fun openExternally() {
        runCatching { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(item0.url))) }
    }
    Column(Modifier.fillMaxSize().background(T.c.bg)) {
        TopBar(item.source, onBack = { nav.pop() }) {
            TextButton(onClick = { openExternally() }) { Text("Extern öffnen", style = T.sans(13)) }
        }
        Box(Modifier.weight(1f)) {
            when {
                renderer != null -> LazyColumn(Modifier.fillMaxSize().background(T.c.side), state = list) {
                    items(renderer.pageCount) { i -> PdfPage(renderer, i, lock) }
                }
                failed -> Column(Modifier.padding(28.dp)) {
                    Text(item.title, style = T.serif(22, FontWeight.SemiBold), color = T.c.fg)
                    Text("Das PDF ließ sich nicht laden.", style = T.sans(14), color = T.c.mute, modifier = Modifier.padding(top = 10.dp))
                    Button(onClick = { openExternally() }, modifier = Modifier.padding(top = 12.dp)) { Text("Im Browser öffnen") }
                }
                else -> Column(Modifier.padding(28.dp)) {
                    Text(item.title, style = T.serif(22, FontWeight.SemiBold), color = T.c.fg)
                    Text("Lade das PDF …", style = T.sans(14), color = T.c.mute, modifier = Modifier.padding(top = 12.dp))
                    LinearProgressIndicator(Modifier.fillMaxWidth().padding(top = 12.dp), color = T.c.accent, trackColor = T.c.line)
                }
            }
        }
        Hairline()
        Row(Modifier.fillMaxWidth().background(T.c.side).padding(horizontal = 8.dp, vertical = 4.dp)) {
            val status = AppModel.progress.status(item0.id)
            TextButton(onClick = { AppModel.change { it.setStatus(item, if (status == ItemStatus.QUEUED) ItemStatus.IN_PROGRESS else ItemStatus.QUEUED, AppModel.today) } }) {
                Text(if (status == ItemStatus.QUEUED) "✓ Auf der Liste" else "Später")
            }
            Spacer(Modifier.weight(1f))
            renderer?.let { Text("${list.firstVisibleItemIndex + 1} / ${it.pageCount}", style = T.mono(12), color = T.c.faint, modifier = Modifier.align(androidx.compose.ui.Alignment.CenterVertically).padding(end = 12.dp)) }
            Button(onClick = { showDone = true }) { Text(if (status == ItemStatus.DONE) "Erledigt ✓" else "Fertig") }
        }
    }
    if (showDone) DoneDialog(item, null, emptyList(), emptyList()) { showDone = false }
}

@Composable
private fun PdfPage(renderer: PdfRenderer, index: Int, lock: Mutex) {
    val width = (LocalContext.current.resources.displayMetrics.widthPixels).coerceAtMost(1600)
    val bitmap by produceState<Bitmap?>(null, index) {
        value = withContext(Dispatchers.IO) {
            lock.withLock {
                runCatching {
                    val page = renderer.openPage(index)
                    try {
                        val h = (width.toFloat() * page.height / page.width).toInt()
                        Bitmap.createBitmap(width, h, Bitmap.Config.ARGB_8888).also {
                            it.eraseColor(Color.WHITE)
                            page.render(it, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        }
                    } finally { page.close() }
                }.getOrNull()
            }
        }
    }
    val b = bitmap
    if (b != null) Image(b.asImageBitmap(), "Seite ${index + 1}", contentScale = ContentScale.FillWidth,
        modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp))
    else Box(Modifier.fillMaxWidth().aspectRatio(0.707f).padding(vertical = 4.dp).background(T.c.raise))
}
