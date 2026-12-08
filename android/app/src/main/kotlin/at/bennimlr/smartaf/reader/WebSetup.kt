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
    fun make(context: Context): WebView = WebView(context).apply {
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
