package at.bennimlr.smartaf.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import at.bennimlr.smartaf.data.AppContainer
import at.bennimlr.smartaf.ui.pages.BibliothekTab
import at.bennimlr.smartaf.ui.pages.HeuteTab
import at.bennimlr.smartaf.ui.pages.LernenTab
import at.bennimlr.smartaf.ui.pages.MonitorTab
import at.bennimlr.smartaf.ui.pages.NewsTab
import at.bennimlr.smartaf.ui.pages.PageHost

val LocalApp = staticCompositionLocalOf<AppContainer> { error("AppContainer fehlt") }
val LocalState = staticCompositionLocalOf<AppState> { error("AppState fehlt") }

/** Grundgerüst: Inhalt des Tabs, darüber geöffnete Seiten, unten die Leiste mit den fünf Bereichen (nur Symbole). */
@Composable
fun Root(container: AppContainer) {
    val state = remember { AppState(container) }
    CompositionLocalProvider(LocalApp provides container, LocalState provides state) {
        BackHandler(enabled = state.pages.isNotEmpty()) { state.back() }
        LaunchedEffect(Unit) { container.news.start() }
        val top = state.pages.lastOrNull()
        Scaffold(
            containerColor = C.bg,
            bottomBar = { if (top == null || top.showsTabs) BottomTabs(state) },
        ) { padding ->
            Box(Modifier.fillMaxSize().background(C.bg).padding(padding)) {
                AnimatedContent(top ?: state.tab, transitionSpec = { fadeIn() togetherWith fadeOut() }, label = "seite") { shown ->
                    when (shown) {
                        is Page -> PageHost(shown)
                        Tab.HEUTE -> HeuteTab()
                        Tab.NEWS -> NewsTab()
                        Tab.LERNEN -> LernenTab()
                        Tab.MONITOR -> MonitorTab()
                        Tab.BIBLIOTHEK -> BibliothekTab()
                        else -> Unit
                    }
                }
            }
        }
    }
}

@Composable
private fun BottomTabs(state: AppState) {
    NavigationBar(containerColor = C.bar, tonalElevation = androidx.compose.ui.unit.Dp(0f)) {
        for (t in Tab.entries) {
            NavigationBarItem(
                selected = state.tab == t,
                onClick = { state.select(t) },
                icon = { Icon(t.icon, contentDescription = t.title) },
                alwaysShowLabel = false,
                label = null,
                colors = NavigationBarItemDefaults.colors(
                    selectedIconColor = C.fg, unselectedIconColor = C.mute, indicatorColor = C.accentSoft,
                ),
            )
        }
    }
}
