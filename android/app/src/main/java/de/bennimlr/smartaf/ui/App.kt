package de.bennimlr.smartaf.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import de.bennimlr.smartaf.*

/** Where you are: a tab, or something opened on top of it */
sealed class Screen {
    data object Today : Screen()
    data object Topics : Screen()
    data object MyList : Screen()
    data object Highlights : Screen()
    data object More : Screen()
    data class Topic(val id: String) : Screen()
    data class Open(val item: LearnItem, val start: Double? = null) : Screen()
    data object Sources : Screen()
}

class Nav {
    var tab by mutableStateOf<Screen>(Screen.Today)
    val stack = mutableStateListOf<Screen>()
    val current: Screen get() = stack.lastOrNull() ?: tab
    fun push(s: Screen) { stack.add(s) }
    fun pop() { if (stack.isNotEmpty()) stack.removeAt(stack.size - 1) }
    fun open(item: LearnItem, start: Double? = null) = push(Screen.Open(item, start))
}

val LocalNav = staticCompositionLocalOf { Nav() }

@Composable
fun App() {
    val nav = remember { Nav() }
    LaunchedEffect(Unit) { if (AppModel.feeds.isEmpty()) AppModel.refreshFeeds() }
    CompositionLocalProvider(LocalNav provides nav) {
        BackHandler(enabled = nav.stack.isNotEmpty() || nav.tab != Screen.Today) {
            if (nav.stack.isNotEmpty()) nav.pop() else nav.tab = Screen.Today
        }
        val screen = nav.current
        Scaffold(
            containerColor = T.c.bg,
            bottomBar = { if (nav.stack.isEmpty()) BottomBar(nav) },
        ) { pad ->
            Box(Modifier.fillMaxSize().padding(pad)) {
                when (screen) {
                    Screen.Today -> TodayScreen()
                    Screen.Topics -> TopicsScreen()
                    Screen.MyList -> MyListScreen()
                    Screen.Highlights -> HighlightsScreen()
                    Screen.More -> MoreScreen()
                    Screen.Sources -> SourcesScreen()
                    is Screen.Topic -> TopicScreen(screen.id)
                    is Screen.Open -> key(screen.item.id) {
                        when (screen.item.format) {
                            "video" -> VideoScreen(screen.item, screen.start)
                            "podcast" -> PodcastScreen(screen.item, screen.start)
                            else -> ReaderScreen(screen.item)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun BottomBar(nav: Nav) {
    NavigationBar(containerColor = T.c.side, tonalElevation = 0.dp) {
        val tabs: List<Triple<Screen, String, ImageVector>> = listOf(
            Triple(Screen.Today, "Heute", Icons.Filled.Home),
            Triple(Screen.Topics, "Themen", Icons.Filled.Search),
            Triple(Screen.MyList, "Liste", Icons.Filled.List),
            Triple(Screen.Highlights, "Highlights", Icons.Filled.Edit),
            Triple(Screen.More, "Mehr", Icons.Filled.Settings),
        )
        for ((s, label, icon) in tabs) {
            NavigationBarItem(
                selected = nav.tab == s, onClick = { nav.tab = s },
                icon = { Icon(icon, contentDescription = label) }, label = { Text(label, style = T.sans(11)) },
                colors = NavigationBarItemDefaults.colors(selectedIconColor = T.c.accent, selectedTextColor = T.c.accent,
                    indicatorColor = T.c.accentSoft, unselectedIconColor = T.c.mute, unselectedTextColor = T.c.mute),
            )
        }
    }
}

// MARK: building blocks

@Composable
fun PageTitle(title: String, subtitle: String? = null) {
    Column(Modifier.padding(start = 20.dp, end = 20.dp, top = 18.dp, bottom = 8.dp)) {
        Text(title, style = T.serif(28, FontWeight.SemiBold), color = T.c.fg)
        subtitle?.let { Text(it, style = T.sans(13), color = T.c.mute, modifier = Modifier.padding(top = 2.dp)) }
    }
}

@Composable
fun Section(title: String, trailing: (@Composable () -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 12.dp, top = 22.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title.uppercase(), style = T.sans(11, FontWeight.SemiBold), color = T.c.mute, modifier = Modifier.weight(1f))
        trailing?.invoke()
    }
}

@Composable
fun Hairline() = HorizontalDivider(color = T.c.line, thickness = 1.dp)

@Composable
fun TopBar(title: String, onBack: () -> Unit, actions: @Composable RowScope.() -> Unit = {}) {
    Row(Modifier.fillMaxWidth().background(T.c.bg).height(52.dp).padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onBack) { Icon(Icons.Filled.ArrowBack, "Zurück", tint = T.c.fg) }
        Text(title, style = T.sans(14, FontWeight.Medium), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        actions()
    }
    Hairline()
}

@Composable
fun Pill(text: String, selected: Boolean, onClick: () -> Unit) {
    val c = T.c
    Box(Modifier.padding(end = 6.dp).clip(RoundedCornerShape(16.dp)).background(if (selected) c.accentSoft else c.bg)
        .border(BorderStroke(1.dp, if (selected) c.accent.copy(alpha = 0.5f) else c.line), RoundedCornerShape(16.dp))
        .clickable(onClick = onClick).padding(horizontal = 12.dp, vertical = 6.dp)) {
        Text(text, style = T.sans(13, if (selected) FontWeight.Medium else FontWeight.Normal), color = if (selected) c.accent else c.fg)
    }
}


fun formatIcon(format: String) = when (format) { "video" -> "▶"; "podcast" -> "🎧"; "wiki" -> "W"; else -> "¶" }

fun ago(millis: Long?): String {
    if (millis == null) return ""
    val h = (System.currentTimeMillis() - millis) / 3_600_000
    return when { h < 1 -> "gerade"; h < 24 -> "vor $h Std."; h < 48 -> "gestern"; else -> "vor ${h / 24} T." }
}

/** One row for anything you can learn from */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ItemRow(item: LearnItem, meta: String? = null, summary: String? = null) {
    val nav = LocalNav.current
    var menu by remember { mutableStateOf(false) }
    val v = AppModel.version
    val status = remember(v, item.id) { AppModel.progress.status(item.id) }
    Row(Modifier.fillMaxWidth().combinedClickable(onClick = { nav.open(item) }, onLongClick = { menu = true })
        .padding(start = 20.dp, end = 8.dp, top = 12.dp, bottom = 12.dp)) {
        Text(formatIcon(item.format), style = T.sans(13), color = if (item.paid) T.c.amber else T.c.faint, modifier = Modifier.width(22.dp).padding(top = 3.dp))
        Column(Modifier.weight(1f)) {
            Text(item.title, style = T.serif(17, FontWeight.Medium), color = if (status == ItemStatus.DONE) T.c.mute else T.c.fg, maxLines = 3, overflow = TextOverflow.Ellipsis)
            if (!summary.isNullOrBlank()) Text(summary, style = T.sans(13), color = T.c.mute, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 3.dp))
            val bits = listOfNotNull(item.source.ifEmpty { null }, item.durationMinutes?.let { "$it min" }, if (item.paid) "Abo" else null, meta,
                when (status) { ItemStatus.QUEUED -> "Später"; ItemStatus.IN_PROGRESS -> "begonnen"; ItemStatus.DONE -> "✓ erledigt"; else -> null })
            Text(bits.joinToString(" · "), style = T.sans(12), color = T.c.mute, modifier = Modifier.padding(top = 4.dp))
        }
        Box {
            IconButton(onClick = { menu = true }) { Icon(Icons.Filled.MoreVert, "Mehr", tint = T.c.faint) }
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                val day = AppModel.today
                fun set(s: ItemStatus) { menu = false; AppModel.change { it.setStatus(item, s, day) } }
                if (status != ItemStatus.QUEUED) DropdownMenuItem(text = { Text("Später") }, onClick = { set(ItemStatus.QUEUED) })
                if (status != ItemStatus.DONE) DropdownMenuItem(text = { Text("Erledigt") }, onClick = { set(ItemStatus.DONE) })
                DropdownMenuItem(text = { Text("Archivieren") }, onClick = { set(ItemStatus.ARCHIVED) })
                DropdownMenuItem(text = { Text("Nicht interessiert") }, onClick = { set(ItemStatus.DROPPED) })
            }
        }
    }
    Hairline()
}

@Composable
fun Empty(text: String) {
    Text(text, style = T.serif(16), color = T.c.mute, modifier = Modifier.padding(horizontal = 20.dp, vertical = 24.dp))
}
