package at.bennimlr.smartaf.reader

import android.content.Context
import android.graphics.Bitmap
import android.webkit.JavascriptInterface
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import at.bennimlr.smartaf.core.ReaderKind
import at.bennimlr.smartaf.data.WebPrefs
import at.bennimlr.smartaf.ui.Retained
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive

/**
 * Lädt eine Webseite in der App und zeigt den Artikeltext im Lesemodus (Mozilla Readability).
 * Klappt das nicht (Paywall, Startseite), bleibt die Originalseite sichtbar. Wie `ArticleController` am Mac.
 */
class ArticleController(
    private val context: Context,
    val url: String,
    private val web: WebPrefs,
    private val dark: Boolean,
) : Retained {
    enum class Mode { READER, WEB }

    val webView: WebView = WebSetup.make(context)
    var mode by mutableStateOf(Mode.READER); private set
    var loading by mutableStateOf(true); private set
    var failed by mutableStateOf<String?>(null); private set
    var title by mutableStateOf(""); private set
    var readerAvailable by mutableStateOf(false); private set
    var picking by mutableStateOf(false); private set
    var hiddenCount by mutableIntStateOf(web.hidden(url).size); private set

    /** Link im Lesetext angetippt: als neues Lesestück öffnen */
    var onLink: (String) -> Unit = {}
    /** Die Seite ist in Wahrheit ein PDF */
    var onPdf: (String) -> Unit = {}
    /** Wie weit gelesen (0 … 1) */
    var onProgress: (Double) -> Unit = {}
    /** Nach dem Darstellen (Markierungen wieder anzeigen) */
    var onRendered: () -> Unit = {}

    private var extracted: Extracted? = null
    private var byline: String? = null
    private var extracting = false
    private var rendering = false
    /** Erste Seite der Webseiten-Ansicht; davor wird nicht zurückgeblättert */
    private var webStart = -1

    private class Extracted(val title: String, val html: String)

    init {
        webView.addJavascriptInterface(Bridge(), "SmartAFReader")
        webView.webViewClient = Client()
        webView.setDownloadListener { link, _, _, mime, _ ->
            if (mime == "application/pdf" || link.lowercase().substringBefore('?').endsWith(".pdf")) onPdf(link)
        }
        webView.loadUrl(url)
    }

    private inner class Bridge {
        @JavascriptInterface fun hide(selector: String) {
            webView.post { web.hide(webView.url ?: url, selector); hiddenCount = web.hidden(webView.url ?: url).size }
        }
        @JavascriptInterface fun progress(f: Double) {
            webView.post { if (mode == Mode.READER || onStartPage()) onProgress(f) }
        }
    }

    private fun onStartPage(): Boolean = webView.copyBackForwardList().currentIndex == webStart

    private inner class Client : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            val target = request.url.toString()
            if (WebSetup.handleExternal(context, target)) return true
            if (mode == Mode.READER && extracted != null && request.isForMainFrame && request.hasGesture()) {
                onLink(target)
                return true
            }
            return false
        }

        override fun onPageStarted(view: WebView, u: String?, favicon: Bitmap?) {
            picking = false
        }

        override fun onPageCommitVisible(view: WebView, u: String?) {
            if (mode == Mode.WEB) applyHidden()
        }

        override fun onPageFinished(view: WebView, u: String?) {
            if (u == null || u == "about:blank") return
            when {
                mode == Mode.WEB -> {
                    if (webStart < 0) webStart = webView.copyBackForwardList().currentIndex
                    applyHidden()
                    webView.evaluateJavascript(Scripts.PROGRESS, null)
                    loading = false
                    title = view.title ?: title
                }
                rendering -> {
                    rendering = false
                    loading = false
                    webView.evaluateJavascript(Scripts.PROGRESS, null)
                    onRendered()
                }
                extracted == null && !extracting -> extract()
            }
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (request.isForMainFrame && extracted == null) {
                failed = error.description?.toString() ?: "Fehler"
                loading = false
            }
        }
    }

    private fun extract() {
        extracting = true
        webView.evaluateJavascript(Scripts.extract(context)) { raw ->
            extracting = false
            val obj = Scripts.result(raw)?.takeIf { it.isNotEmpty() }
                ?.let { runCatching { Json.parseToJsonElement(it) as? JsonObject }.getOrNull() }
            val content = obj?.get("content")?.jsonPrimitive?.contentOrNull
            val length = obj?.get("length")?.jsonPrimitive?.intOrNull ?: 0
            if (content == null || length <= 400) {
                // Kein Artikeltext: Original zeigen
                readerAvailable = false
                showWebAlreadyLoaded()
                return@evaluateJavascript
            }
            readerAvailable = true
            title = obj["title"]?.jsonPrimitive?.contentOrNull?.takeIf { it.isNotEmpty() } ?: webView.title ?: ""
            byline = obj["byline"]?.jsonPrimitive?.contentOrNull?.takeIf { it.isNotEmpty() }
            extracted = Extracted(title, content)
            if (web.prefersWeb(url)) showWebAlreadyLoaded() else render()
        }
    }

    private fun showWebAlreadyLoaded() {
        mode = Mode.WEB
        webStart = webView.copyBackForwardList().currentIndex
        applyHidden()
        webView.evaluateJavascript(Scripts.PROGRESS, null)
        loading = false
        title = webView.title ?: title
    }

    private fun render() {
        val e = extracted ?: return
        rendering = true
        webView.loadDataWithBaseURL(url, ReaderTemplate.page(e.title, byline, ReaderKind.host(url), e.html, dark), "text/html", "utf-8", null)
    }

    fun show(m: Mode) {
        if (m == mode) return
        web.setPrefersWeb(url, m == Mode.WEB)
        mode = m
        webStart = -1
        when (m) {
            Mode.WEB -> { loading = true; webView.loadUrl(url) }
            Mode.READER -> if (extracted != null) render() else { loading = true; webView.loadUrl(url) }
        }
    }

    /** Auf der Webseite eine Seite zurück, falls man darin weitergeklickt hat */
    fun goBackInPage(): Boolean {
        if (mode != Mode.WEB || webStart < 0) return false
        val i = webView.copyBackForwardList().currentIndex
        if (i <= webStart || !webView.canGoBack()) return false
        webView.goBack()
        return true
    }

    fun canGoBackInPage(): Boolean = mode == Mode.WEB && webStart >= 0 && webView.copyBackForwardList().currentIndex > webStart

    // Ablenkungen ausblenden

    private fun applyHidden() {
        val rules = web.hidden(webView.url ?: url)
        hiddenCount = rules.size
        if (rules.isNotEmpty()) webView.evaluateJavascript(Scripts.applyHidden(rules), null)
    }

    fun startPicking() {
        if (mode != Mode.WEB) return
        picking = true
        webView.evaluateJavascript(Scripts.PICK, null)
    }

    fun stopPicking() {
        picking = false
        webView.evaluateJavascript(Scripts.STOP_PICK, null)
    }

    fun showHiddenAgain() {
        web.clearHidden(webView.url ?: url)
        hiddenCount = 0
        webView.evaluateJavascript(Scripts.applyHidden(emptyList()), null)
    }

    /** Ausgewählter Text (für Markieren, Glossar) */
    fun selection(done: (String?) -> Unit) {
        webView.evaluateJavascript("window.getSelection().toString()") { done(Scripts.result(it)?.trim()?.takeIf { s -> s.isNotEmpty() }) }
    }

    fun eval(js: String, done: ((String?) -> Unit)? = null) {
        webView.evaluateJavascript(js) { done?.invoke(Scripts.result(it)) }
    }

    override fun close() {
        onLink = {}; onPdf = {}; onProgress = {}; onRendered = {}
        webView.removeJavascriptInterface("SmartAFReader")
        WebSetup.destroyLater(webView)
    }
}
