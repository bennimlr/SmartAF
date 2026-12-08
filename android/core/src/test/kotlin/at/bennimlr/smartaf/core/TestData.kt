package at.bennimlr.smartaf.core

import java.io.File

/** Liest Dateien aus dem gemeinsamen Ordner `data/` des Repos. */
object TestData {
    val dir = File(System.getProperty("smartaf.data") ?: "../../data")
    fun read(name: String): String = File(dir, name).readText()
    val catalog: Catalog by lazy { Catalog.load(::read) }

    /** Wortlisten (geo.json, themen.json) einmal laden */
    val shared: Unit by lazy { SharedData.load(::read) }

    fun parser(): org.xmlpull.v1.XmlPullParser = org.kxml2.io.KXmlParser()
}
