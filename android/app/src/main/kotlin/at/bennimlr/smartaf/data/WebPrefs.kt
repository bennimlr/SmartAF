package at.bennimlr.smartaf.data

import at.bennimlr.smartaf.core.ReaderKind

/**
 * Einstellungen je Website: ausgeblendete Elemente („Ablenkungen ausblenden“) und ob dort lieber die Webseite statt
 * des Lesemodus gezeigt wird. Bleiben auf diesem Handy, wie am Mac.
 */
class WebPrefs(private val prefs: Prefs) {
    fun hidden(url: String): List<String> = prefs.stringSet("hidden." + ReaderKind.host(url)).sorted()

    fun hide(url: String, selector: String) {
        val host = ReaderKind.host(url)
        if (host.isEmpty() || selector.isEmpty()) return
        prefs.putStringSet("hidden.$host", prefs.stringSet("hidden.$host") + selector)
    }

    fun clearHidden(url: String) = prefs.putStringSet("hidden." + ReaderKind.host(url), emptySet())

    fun prefersWeb(url: String): Boolean = ReaderKind.host(url) in prefs.stringSet("webSites")

    fun setPrefersWeb(url: String, web: Boolean) {
        val host = ReaderKind.host(url)
        if (host.isEmpty()) return
        val now = prefs.stringSet("webSites")
        prefs.putStringSet("webSites", if (web) now + host else now - host)
    }
}
