package at.bennimlr.smartaf.core

import java.io.File

/** Liest Dateien aus dem gemeinsamen Ordner `data/` des Repos. */
object TestData {
    val dir = File(System.getProperty("smartaf.data") ?: "../../data")
    fun read(name: String): String = File(dir, name).readText()
    val catalog: Catalog by lazy { Catalog.load(::read) }
}
