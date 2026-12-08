package at.bennimlr.smartaf

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import at.bennimlr.smartaf.core.ReadLater
import at.bennimlr.smartaf.core.ReaderKind

/** Nimmt geteilte Links (und smartaf://save-Links) entgegen und legt sie unter „Gespeichert“ ab. */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val found = when (intent?.action) {
            Intent.ACTION_SEND -> ReadLater.fromShare(intent.getStringExtra(Intent.EXTRA_TEXT), intent.getStringExtra(Intent.EXTRA_SUBJECT))
            Intent.ACTION_VIEW -> intent.dataString?.let(ReadLater::parse)
            else -> null
        }
        if (found == null) {
            Toast.makeText(this, "Kein Link gefunden", Toast.LENGTH_SHORT).show()
        } else {
            val (url, title) = found
            val lib = (application as SmartAFApp).container.library
            lib.save(url, title, ReaderKind.host(url), ReaderKind.guess(url))
            lib.flush()
            Toast.makeText(this, "Für später gespeichert: $title", Toast.LENGTH_SHORT).show()
        }
        finish()
    }
}
