package at.bennimlr.smartaf

import android.app.Application
import at.bennimlr.smartaf.data.AppContainer

class SmartAFApp : Application() {
    lateinit var container: AppContainer
        private set

    override fun onCreate() {
        super.onCreate()
        container = AppContainer(this)
        at.bennimlr.smartaf.data.RefreshWorker.schedule(this)
    }
}
