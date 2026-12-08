package at.bennimlr.smartaf.core

/**
 * Welche Medien in den News erscheinen: einzelne Medien aus- und einschalten, dazu ein Filter nach Zugang.
 * Gilt für die festen Quellen; Feeds aus Lernpaketen (ohne bekanntes Medium) bleiben immer an.
 * Gleiche Regeln wie in der Mac-App (SourceSettings.swift).
 */
data class SourceSelection(val disabled: Set<String> = emptySet(), val access: AccessFilter = AccessFilter.ALLE) {
    enum class AccessFilter(val id: String, val label: String, val maxLevel: AccessLevel) {
        ALLE("alle", "Alle", AccessLevel.ABO),
        OHNE_PREMIUM("ohnePremium", "Ohne Premium", AccessLevel.TEILWEISE),
        NUR_GRATIS("nurGratis", "Nur gratis", AccessLevel.FREI);

        companion object {
            fun of(id: String?) = entries.firstOrNull { it.id == id } ?: ALLE
        }
    }

    /** Vom Nutzer selbst ein- oder ausgeschaltet (unabhängig vom Zugangsfilter) */
    fun isOn(id: String) = id !in disabled

    fun set(id: String, on: Boolean) = copy(disabled = if (on) disabled - id else disabled + id)

    fun setAll(ids: Collection<String>, on: Boolean) = copy(disabled = if (on) disabled - ids.toSet() else disabled + ids)

    /** Erscheint das Medium in den News? Unbekannte Medien (Paket-Feeds) immer. */
    fun shows(outletId: String, catalog: Catalog): Boolean {
        val o = catalog.outlet(outletId) ?: return true
        return isOn(outletId) && o.accessLevel <= access.maxLevel
    }
}
