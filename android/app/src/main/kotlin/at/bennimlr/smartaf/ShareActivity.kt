package at.bennimlr.smartaf

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import at.bennimlr.smartaf.core.Pack
import at.bennimlr.smartaf.core.ReadLater
import at.bennimlr.smartaf.core.ReaderKind

/**
 * „Teilen → SmartAF“ aus jeder App, ohne SmartAF zu öffnen:
 * ein Link wird unter „Gespeichert“ abgelegt, ein Lernpaket (Text oder .json-Datei) wird eingefügt.
 */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val container = (application as SmartAFApp).container
        val i = intent
        val stream: Uri? = when {
            i?.action == Intent.ACTION_VIEW && i.data?.scheme != "smartaf" -> i.data
            i?.action == Intent.ACTION_SEND -> if (Build.VERSION.SDK_INT >= 33) i.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else @Suppress("DEPRECATION") i.getParcelableExtra(Intent.EXTRA_STREAM)
            else -> null
        }
        val text = stream?.let { u -> runCatching { contentResolver.openInputStream(u)?.bufferedReader()?.use { it.readText() } }.getOrNull() }
            ?: i?.getStringExtra(Intent.EXTRA_TEXT)

        val message = when {
            text != null && text.contains("smartaf-paket") -> try {
                "Lernpaket eingefügt: " + container.packs.add(text).title
            } catch (e: Exception) {
                e.message ?: "Ungültiges Lernpaket"
            }
            else -> {
                val found = if (i?.action == Intent.ACTION_VIEW) i.dataString?.let(ReadLater::parse)
                else ReadLater.fromShare(text, i?.getStringExtra(Intent.EXTRA_SUBJECT))
                if (found == null) "Kein Link gefunden" else {
                    val (url, title) = found
                    container.library.save(url, title, ReaderKind.host(url), ReaderKind.guess(url))
                    container.library.flush()
                    "Für später gespeichert: $title"
                }
            }
        }
        Toast.makeText(this, message, Toast.LENGTH_LONG).show()
        finish()
    }
}
