package de.bennimlr.smartaf

import android.app.Application
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import de.bennimlr.smartaf.ui.App
import de.bennimlr.smartaf.ui.SmartTheme

class SmartApp : Application() {
    override fun onCreate() {
        super.onCreate()
        // keep the last crash on the phone so it can be shown (and copied) under Einstellungen
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            runCatching { java.io.File(filesDir, "crash.txt").writeText(java.text.SimpleDateFormat("d.M. HH:mm", java.util.Locale.GERMANY).format(System.currentTimeMillis()) + "\n" + e.stackTraceToString().take(6000)) }
            previous?.uncaughtException(t, e)
        }
        AppModel.init(this)
        // whenever the app comes to the front: pull what the Mac did, fetch new items if the list is old
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) {
                AppModel.syncSoon()
                AppModel.refreshFeedsIfOld()
            }
        })
    }
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        handleShare(intent)
        setContent { SmartTheme { App() } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleShare(intent)
    }

    private fun handleShare(intent: Intent?) {
        if (intent?.action == Intent.ACTION_SEND) {
            intent.getStringExtra(Intent.EXTRA_TEXT)?.let {
                AppModel.addShared(listOfNotNull(intent.getStringExtra(Intent.EXTRA_SUBJECT), it).joinToString(" "))
                android.widget.Toast.makeText(this, "Auf „Später“ gelegt", android.widget.Toast.LENGTH_SHORT).show()
            }
        }
    }
}
