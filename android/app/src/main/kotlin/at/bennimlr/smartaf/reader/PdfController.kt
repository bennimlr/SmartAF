package at.bennimlr.smartaf.reader

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.data.Http
import at.bennimlr.smartaf.ui.Retained
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.Request
import java.io.File
import java.security.MessageDigest

/** PDF in der App: einmal laden (Zwischenspeicher), Seiten mit dem Android-PDF-Renderer als Bilder zeigen. */
class PdfController(context: Context, val url: String) : Retained {
    var pageCount by mutableIntStateOf(0); private set
    var failed by mutableStateOf<String?>(null); private set
    var loading by mutableStateOf(true); private set
    /** Seitenverhältnis (Höhe/Breite) je Seite, für Platzhalter in richtiger Größe */
    var ratios by mutableStateOf<List<Float>>(emptyList()); private set

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val lock = Mutex()
    private var renderer: PdfRenderer? = null
    private var fd: ParcelFileDescriptor? = null
    private val file = File(File(context.cacheDir, "pdf").apply { mkdirs() }, hash(url) + ".pdf")

    init {
        scope.launch {
            val ok = withContext(Dispatchers.IO) {
                runCatching {
                    if (!file.exists() || file.length() == 0L) download()
                    val f = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
                    val r = PdfRenderer(f)
                    fd = f; renderer = r
                    val rs = (0 until r.pageCount).map { i -> r.openPage(i).use { p -> p.height.toFloat() / p.width.coerceAtLeast(1) } }
                    rs
                }
            }
            ok.onSuccess { ratios = it; pageCount = it.size }.onFailure { failed = "PDF konnte nicht geladen werden"; file.delete() }
            loading = false
        }
    }

    private fun download() {
        val req = Request.Builder().url(url).header("User-Agent", Http.USER_AGENT).build()
        Http.client.newBuilder().readTimeout(60, java.util.concurrent.TimeUnit.SECONDS).callTimeout(120, java.util.concurrent.TimeUnit.SECONDS).build()
            .newCall(req).execute().use { r ->
                if (r.code >= 400) error("HTTP ${r.code}")
                val tmp = File(file.path + ".part")
                tmp.outputStream().use { out -> r.body!!.byteStream().copyTo(out) }
                tmp.renameTo(file)
            }
    }

    /** Eine Seite in der gegebenen Breite (Pixel) zeichnen */
    suspend fun render(index: Int, width: Int): Bitmap? = withContext(Dispatchers.IO) {
        lock.withLock {
            val r = renderer ?: return@withLock null
            runCatching {
                r.openPage(index).use { p ->
                    val w = width.coerceIn(200, 2400)
                    val h = (w * p.height.toFloat() / p.width).toInt().coerceAtLeast(1)
                    Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888).also { b ->
                        b.eraseColor(Color.WHITE)
                        p.render(b, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    }
                }
            }.getOrNull()
        }
    }

    override fun close() {
        scope.launch {
            lock.withLock {
                withContext(Dispatchers.IO) { runCatching { renderer?.close(); fd?.close() } }
                renderer = null
            }
            scope.cancel()
        }
    }

    private fun hash(s: String): String =
        MessageDigest.getInstance("SHA-1").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }.take(20)
}
