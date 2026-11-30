package de.bennimlr.smartaf.ui

import android.annotation.SuppressLint
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.unit.dp
import androidx.webkit.WebViewAssetLoader
import de.bennimlr.smartaf.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileInputStream
import java.net.HttpURLConnection
import java.net.URL

/** The Android WebView cannot show PDFs: download once, then show them with pdf.js (assets/pdfjs), which renders
 *  every page with a real text layer, so text can be selected and marked, and the page can be pinch-zoomed. */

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

@SuppressLint("SetJavaScriptEnabled")
@Composable
fun PdfScreen(item0: LearnItem) {
    val nav = LocalNav.current
    val ctx = LocalContext.current
    val v = AppModel.version
    val item = remember(v) { AppModel.progress.item(item0.id) ?: item0 }
    var file by remember { mutableStateOf<File?>(null) }
    var failed by remember { mutableStateOf(false) }
    var showDone by remember { mutableStateOf(false) }
    var pages by remember { mutableIntStateOf(0) }
    var page by remember { mutableIntStateOf(1) }
    var selection by remember { mutableStateOf("") }
    var highlighting by remember { mutableStateOf<String?>(null) }
    // the text of every page shown so far: a highlight must stand verbatim in it
    val pageTexts = remember { mutableStateMapOf<Int, String>() }
    val main = remember { Handler(Looper.getMainLooper()) }
    val quotes = remember(item0.id) { AppModel.progress.highlights().filter { it.itemId == item0.id && it.quote.isNotEmpty() }.map { it.quote } }

    val webView = remember {
        WebView(ctx).apply {
            settings.javaScriptEnabled = true
            settings.allowFileAccess = false
            settings.setSupportZoom(true)
            settings.builtInZoomControls = true
            settings.displayZoomControls = false
            settings.useWideViewPort = true
            settings.loadWithOverviewMode = false
            setBackgroundColor(android.graphics.Color.rgb(232, 230, 225))
        }
    }
    DisposableEffect(Unit) {
        webView.addJavascriptInterface(object {
            @JavascriptInterface fun onPages(n: Int) { main.post { pages = n } }
            @JavascriptInterface fun onPage(n: Int) { main.post { page = n } }
            @JavascriptInterface fun onSelection(text: String) { main.post { selection = text } }
            @JavascriptInterface fun onText(n: Int, text: String) { main.post { pageTexts[n] = text } }
            @JavascriptInterface fun onError(message: String) { android.util.Log.w("SmartAF", "pdf: $message") }
        }, "SmartAF")
        onDispose {
            main.removeCallbacksAndMessages(null)
            if (pages > 0 && AppModel.progress.status(item0.id) != ItemStatus.DONE) {
                val p = page.toDouble() / pages
                if (p > 0.02) AppModel.change { it.setProgress(item, p, AppModel.today) }
            }
            webView.destroy()
        }
    }
    LaunchedEffect(item0.id) {
        AppModel.change { it.markSeen(item0.id, AppModel.today) }
        val f = PdfFiles.file(ctx, item0.url)
        failed = f == null
        file = f
        if (f != null) {
            val loader = WebViewAssetLoader.Builder()
                .addPathHandler("/assets/", WebViewAssetLoader.AssetsPathHandler(ctx))
                .addPathHandler("/doc/", WebViewAssetLoader.PathHandler { WebResourceResponse("application/pdf", null, FileInputStream(f)) })
                .build()
            webView.webViewClient = object : WebViewClient() {
                override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? = loader.shouldInterceptRequest(request.url)
                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                    // links inside the PDF open outside the app
                    runCatching { ctx.startActivity(Intent(Intent.ACTION_VIEW, request.url)) }
                    return true
                }
            }
            webView.loadUrl("https://appassets.androidplatform.net/assets/pdfjs/viewer.html?src=/doc/file.pdf&marks=" + Uri.encode(org.json.JSONArray(quotes).toString()))
        }
    }
    LaunchedEffect(pages) {
        // jump back to where you stopped, once the page count is known
        if (pages > 1 && item.progress in 0.02..0.98) {
            val target = (item.progress * pages).toInt().coerceIn(1, pages)
            webView.evaluateJavascript("document.querySelector('.page[data-n=\"$target\"]')?.scrollIntoView()", null)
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
                file != null -> AndroidView({ webView }, Modifier.fillMaxSize())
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
        Row(Modifier.fillMaxWidth().background(T.c.side).padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            if (selection.isNotEmpty()) {
                Text("„${selection.take(60)}${if (selection.length > 60) "…" else ""}“", style = T.serif(13).copy(fontStyle = FontStyle.Italic), color = T.c.mute,
                    maxLines = 1, modifier = Modifier.weight(1f).padding(start = 8.dp))
                TextButton(onClick = { highlighting = selection }) { Text("+ Notiz") }
                Button(onClick = {
                    val q = selection
                    val p = Highlights.markProblem(q, pageTexts.toSortedMap().values.joinToString("\n"))
                    if (p != null) android.widget.Toast.makeText(ctx, p, android.widget.Toast.LENGTH_LONG).show()
                    else {
                        AppModel.change { it.addHighlight(item, q, "", null, AppModel.today) }
                        selection = ""
                        webView.evaluateJavascript("smartafMarkSelection()", null)
                    }
                }, colors = ButtonDefaults.buttonColors(containerColor = T.c.amber)) { Text("Markieren") }
            } else {
                val status = AppModel.progress.status(item0.id)
                TextButton(onClick = { AppModel.change { it.setStatus(item, if (status == ItemStatus.QUEUED) ItemStatus.IN_PROGRESS else ItemStatus.QUEUED, AppModel.today) } }) {
                    Text(if (status == ItemStatus.QUEUED) "✓ Auf der Liste" else "Später")
                }
                Spacer(Modifier.weight(1f))
                if (pages > 0) Text("$page / $pages", style = T.mono(12), color = T.c.faint, modifier = Modifier.padding(end = 12.dp))
                Button(onClick = { showDone = true }) { Text(if (status == ItemStatus.DONE) "Erledigt ✓" else "Fertig") }
            }
        }
    }
    highlighting?.let { q ->
        HighlightDialog(item, q, null, pageTexts.toSortedMap().values.joinToString("\n"), onDismiss = { highlighting = null }) {
            highlighting = null
            selection = ""
            webView.evaluateJavascript("smartafMarkSelection()", null)
        }
    }
    if (showDone) DoneDialog(item, null, emptyList(), emptyList()) { showDone = false }
}
