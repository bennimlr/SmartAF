package at.bennimlr.smartaf

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import at.bennimlr.smartaf.ui.Root
import at.bennimlr.smartaf.ui.SmartAFTheme

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val container = (application as SmartAFApp).container
        setContent {
            SmartAFTheme { Root(container) }
        }
    }
}
