package at.bennimlr.smartaf.reader

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebStorage
import android.webkit.WebView

/** Gemeinsame Einstellungen aller Webansichten: dauerhafte Cookies und Logins (wie Safari am Mac). */
object WebSetup {
    @SuppressLint("SetJavaScriptEnabled")
    fun make(context: Context): SmartWebView = SmartWebView(context).apply {
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        settings.loadWithOverviewMode = true
        settings.useWideViewPort = true
        settings.builtInZoomControls = true
        settings.displayZoomControls = false
        settings.mediaPlaybackRequiresUserGesture = false
        CookieManager.getInstance().setAcceptCookie(true)
        CookieManager.getInstance().setAcceptThirdPartyCookies(this, true)
        layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
    }

    /** Vor dem erneuten Einhängen in eine Ansicht aus der alten lösen */
    fun detach(v: android.view.View): android.view.View {
        (v.parent as? ViewGroup)?.removeView(v)
        return v
    }

    /** Erst nach dem Ausblenden der Seite zerstören (die Überblendung zeigt sie noch kurz) */
    fun destroyLater(w: WebView) {
        CookieManager.getInstance().flush()
        w.postDelayed({
            detach(w)
            w.stopLoading()
            w.destroy()
        }, 800)
    }

    /** Links, die keine Webseiten sind (mailto:, intent:, App-Links), an Android geben */
    fun handleExternal(context: Context, url: String): Boolean {
        if (url.startsWith("http://") || url.startsWith("https://") || url.startsWith("about:") || url.startsWith("data:")) return false
        runCatching {
            val i = if (url.startsWith("intent:")) Intent.parseUri(url, Intent.URI_INTENT_SCHEME) else Intent(Intent.ACTION_VIEW, Uri.parse(url))
            context.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
        return true
    }

    /** Einstellungen → Website-Daten löschen (Logins, Cookies, gespeicherte Seitendaten) */
    fun clearAll() {
        CookieManager.getInstance().removeAllCookies(null)
        CookieManager.getInstance().flush()
        WebStorage.getInstance().deleteAllData()
    }
}

/**
 * Webansicht mit eigenen Einträgen im Menü, das bei markiertem Text erscheint („Markieren“, „Ins Glossar“ …).
 * Eine Aktion bekommt `done`, das sie aufruft, wenn sie die Auswahl gelesen hat; erst dann schließt das Menü.
 */
class SmartWebView(context: Context) : WebView(context) {
    var selectionActions: List<Pair<String, (done: () -> Unit) -> Unit>> = emptyList()

    override fun startActionMode(callback: android.view.ActionMode.Callback, type: Int): android.view.ActionMode? =
        super.startActionMode(Wrapped(callback), type)

    override fun startActionMode(callback: android.view.ActionMode.Callback): android.view.ActionMode? =
        super.startActionMode(Wrapped(callback))

    private inner class Wrapped(private val inner: android.view.ActionMode.Callback) : android.view.ActionMode.Callback2() {
        override fun onCreateActionMode(mode: android.view.ActionMode, menu: android.view.Menu): Boolean {
            val r = inner.onCreateActionMode(mode, menu)
            selectionActions.forEachIndexed { i, (title, _) -> menu.add(android.view.Menu.NONE, BASE + i, i, title) }
            return r
        }

        override fun onPrepareActionMode(mode: android.view.ActionMode, menu: android.view.Menu): Boolean = inner.onPrepareActionMode(mode, menu)

        override fun onActionItemClicked(mode: android.view.ActionMode, item: android.view.MenuItem): Boolean {
            val i = item.itemId - BASE
            if (i in selectionActions.indices) {
                selectionActions[i].second { mode.finish() }
                return true
            }
            return inner.onActionItemClicked(mode, item)
        }

        override fun onDestroyActionMode(mode: android.view.ActionMode) = inner.onDestroyActionMode(mode)

        override fun onGetContentRect(mode: android.view.ActionMode, view: android.view.View, outRect: android.graphics.Rect) {
            if (inner is android.view.ActionMode.Callback2) inner.onGetContentRect(mode, view, outRect) else super.onGetContentRect(mode, view, outRect)
        }
    }

    private companion object { const val BASE = 0x5A00 }
}
