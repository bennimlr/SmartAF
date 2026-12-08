package at.bennimlr.smartaf.data

import android.content.Context
import androidx.core.content.edit

/** Kleine Einstellungen (letzter Tab, Quellenauswahl …). Bleiben nur auf diesem Gerät. */
class Prefs(context: Context) {
    private val sp = context.getSharedPreferences("smartaf", Context.MODE_PRIVATE)

    fun string(key: String): String? = sp.getString(key, null)
    fun putString(key: String, value: String?) = sp.edit { if (value == null) remove(key) else putString(key, value) }
    fun stringSet(key: String): Set<String> = sp.getStringSet(key, emptySet())?.toSet() ?: emptySet()
    fun putStringSet(key: String, value: Set<String>) = sp.edit { putStringSet(key, value) }
    fun bool(key: String, default: Boolean) = sp.getBoolean(key, default)
    fun putBool(key: String, value: Boolean) = sp.edit { putBoolean(key, value) }
}
