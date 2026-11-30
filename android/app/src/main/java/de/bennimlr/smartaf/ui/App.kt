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
import androidx.compose.ui.unit.sp
import de.bennimlr.smartaf.*

/** Where you are: a tab, or something opened on top of it (same places as the Mac's left column) */
sealed class Screen {
    data object Today : Screen()
    data object News : Screen()
    data object Library : Screen()
    data object Markets : Screen()
    data object Settings : Screen()
    data object Session : Screen()
    data object VideoSearch : Screen()
    data object AllNews : Screen()
    data object Topics : Screen()
    data class Topic(val id: String) : Screen()
    data class Open(val item: LearnItem, val start: Double? = null, val clip: Boolean = false) : Screen()
    data object Sources : Screen()
    data class Kontrast(val item: FeedItem) : Screen()
    data class Compare(val a: FeedItem, val b: FeedItem) : Screen()
}

class Nav {
    var tab by mutableStateOf<Screen>(Screen.News)
    val stack = mutableStateListOf<Screen>()
    /** The "inspector" of the Mac as a bottom sheet */
    var sheet by mutableStateOf<LearnItem?>(null)
    val current: Screen get() = stack.lastOrNull() ?: tab
    fun push(s: Screen) { stack.add(s) }
    fun pop() { if (stack.isNotEmpty()) stack.removeAt(stack.size - 1) }
    fun open(item: LearnItem, start: Double? = null, clip: Boolean = false) = push(Screen.Open(item, start, clip))
}

val LocalNav = staticCompositionLocalOf { Nav() }

@Composable
fun App() {
    val nav = remember { Nav() }
    LaunchedEffect(Unit) { if (AppModel.feeds.isEmpty()) AppModel.refreshFeeds() }
    CompositionLocalProvider(LocalNav provides nav) {
        BackHandler(enabled = nav.stack.isNotEmpty() || nav.tab != Screen.News) {
            if (nav.stack.isNotEmpty()) nav.pop() else nav.tab = Screen.News
        }
        val screen = nav.current
        Scaffold(
            containerColor = T.c.bg,
            bottomBar = {
                Column {
                    val playing = Audio.nowItem
                    val onPodcast = (screen as? Screen.Open)?.item?.id == playing?.id
                    if (playing != null && !onPodcast) MiniPlayer(playing) { nav.open(playing) }
                    if (nav.stack.isEmpty()) BottomBar(nav)
                }
            },
        ) { pad ->
            Box(Modifier.fillMaxSize().padding(pad)) {
                when (screen) {
                    Screen.Today -> TodayScreen()
                    Screen.News -> NewsTodayScreen()
                    Screen.Library -> LibraryScreen()
                    Screen.Markets -> MarketsScreen()
                    Screen.Settings -> SettingsScreen()
                    Screen.Session -> SessionScreen()
                    Screen.VideoSearch -> VideoSearchScreen()
                    Screen.AllNews -> Column(Modifier.fillMaxSize()) { TopBar("Alle Meldungen", onBack = { nav.pop() }); NewsScreen() }
                    Screen.Topics -> TopicsScreen()
                    Screen.Sources -> SourcesScreen()
                    is Screen.Topic -> TopicScreen(screen.id)
                    is Screen.Kontrast -> key(screen.item.id) { KontrastScreen(screen.item) }
                    is Screen.Compare -> CompareScreen(screen.a, screen.b)
                    is Screen.Open -> key(screen.item.id) {
                        // play in the app: anything with a YouTube id is a video, anything with an audio file a podcast
                        val kind = remember(screen.item.id) {
                            when {
                                screen.item.format == "video" || YouTube.isVideoLink(screen.item.url) -> "video"
                                screen.item.format == "podcast" || AppModel.feedItem(screen.item.id)?.audioURL != null || FeedParser.isAudio(screen.item.url, null) -> "podcast"
                                else -> "article"
                            }
                        }
                        when (kind) {
                            "video" -> VideoScreen(screen.item, screen.start, screen.clip)
                            "podcast" -> PodcastScreen(screen.item, screen.start)
                            else -> if (PdfFiles.isPDF(screen.item.url)) PdfScreen(screen.item) else ReaderScreen(screen.item)
                        }
                    }
                }
            }
        }
        nav.sheet?.let { InspectorSheet(it) { nav.sheet = null } }
    }
}

/** Mini player above the tabs while a podcast is loaded */
@Composable
private fun MiniPlayer(item: LearnItem, open: () -> Unit) {
    var playing by remember { mutableStateOf(false) }
    LaunchedEffect(item.id) { while (true) { playing = Audio.controller?.isPlaying == true; kotlinx.coroutines.delay(700) } }
    Hairline()
    Row(Modifier.fillMaxWidth().background(T.c.raise).clickable(onClick = open).padding(start = 16.dp, end = 4.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically) {
        SourceChip(item.source, false, true)
        Column(Modifier.weight(1f).padding(start = 10.dp)) {
            Text(item.title, style = T.sans(13, FontWeight.SemiBold), color = T.c.fg, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(item.source, style = T.sans(11.5f), color = T.c.mute, maxLines = 1)
        }
        TextButton(onClick = { Audio.controller?.let { if (it.isPlaying) it.pause() else it.play() } }) {
            Text(if (playing) "❚❚" else "▶", style = T.sans(16, FontWeight.Bold), color = T.c.fg)
        }
        IconButton(onClick = { Audio.stop() }) { Icon(Icons.Filled.Close, "Beenden", tint = T.c.faint) }
    }
}

/** Heute · News · Börse · Bibliothek – the same places as on the Mac. News gets a small amber dot (no count) while something is unread. */
@Composable
private fun BottomBar(nav: Nav) {
    val v = AppModel.version
    val feeds = AppModel.feeds
    val pending = remember(v, feeds) { Daily.newsPending() }
    Column {
        Hairline()
        NavigationBar(containerColor = T.c.side, tonalElevation = 0.dp) {
            val tabs: List<Triple<Screen, String, ImageVector>> = listOf(
                Triple(Screen.Today, "Heute", Icons.Filled.Home),
                Triple(Screen.News, "News", Icons.Filled.Info),
                Triple(Screen.Markets, "Börse", Icons.Filled.Star),
                Triple(Screen.Library, "Bibliothek", Icons.Filled.List),
            )
            for ((s, label, icon) in tabs) {
                NavigationBarItem(
                    selected = nav.tab == s, onClick = { nav.tab = s },
                    icon = {
                        if (s == Screen.News && pending) BadgedBox(badge = { Badge(containerColor = T.c.amber, modifier = Modifier.size(7.dp)) }) { Icon(icon, label) }
                        else Icon(icon, contentDescription = label)
                    },
                    label = { Text(label, style = T.sans(11.5f)) },
                    colors = NavigationBarItemDefaults.colors(selectedIconColor = T.c.fg, selectedTextColor = T.c.fg,
                        indicatorColor = T.c.accentSoft, unselectedIconColor = T.c.faint, unselectedTextColor = T.c.mute),
                )
            }
        }
    }
}

// MARK: building blocks (same look as the Mac: hairlines, serif titles, small caps groups, one accent)

@Composable
fun PageTitle(title: String, subtitle: String? = null, trailing: (@Composable () -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 12.dp, top = 18.dp, bottom = 10.dp), verticalAlignment = Alignment.Bottom) {
        Column(Modifier.weight(1f)) {
            Text(title, style = T.serif(28, FontWeight.SemiBold), color = T.c.fg)
            subtitle?.let { Text(it, style = T.sans(13), color = T.c.mute, modifier = Modifier.padding(top = 2.dp)) }
        }
        trailing?.invoke()
    }
}

/** Group title like the Mac's NavGroup / SectionTitle */
@Composable
fun Section(title: String, subtitle: String? = null, trailing: (@Composable () -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 12.dp, top = 22.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title.uppercase(), style = T.sans(11, FontWeight.SemiBold).copy(letterSpacing = 0.6.sp), color = T.c.faint)
            subtitle?.let { Text(it, style = T.sans(12), color = T.c.mute, modifier = Modifier.padding(top = 1.dp)) }
        }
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
    Box(Modifier.padding(end = 6.dp).clip(RoundedCornerShape(16.dp)).background(if (selected) c.fg else c.bg)
        .border(BorderStroke(1.dp, if (selected) c.fg else c.line), RoundedCornerShape(16.dp))
        .clickable(onClick = onClick).padding(horizontal = 12.dp, vertical = 6.dp)) {
        Text(text, style = T.sans(13, if (selected) FontWeight.Medium else FontWeight.Normal), color = if (selected) c.bg else c.fg)
    }
}

/** Two or three options in one row ("Nach Thema / Nach Zeit") */
@Composable
fun Segmented(options: List<String>, selected: Int, onSelect: (Int) -> Unit) {
    val c = T.c
    Row(Modifier.padding(horizontal = 20.dp, vertical = 6.dp).clip(RoundedCornerShape(8.dp)).background(c.side)
        .border(1.dp, c.line, RoundedCornerShape(8.dp)).padding(2.dp)) {
        options.forEachIndexed { i, o ->
            Box(Modifier.weight(1f).clip(RoundedCornerShape(6.dp)).background(if (i == selected) c.raise else c.side)
                .clickable { onSelect(i) }.padding(vertical = 7.dp), contentAlignment = Alignment.Center) {
                Text(o, style = T.sans(13, if (i == selected) FontWeight.SemiBold else FontWeight.Normal), color = if (i == selected) c.fg else c.mute)
            }
        }
    }
}

/** Source chip (30 dp): "YT", "BBC", "TS" … – the same abbreviations as on the Mac */
@Composable
fun SourceChip(source: String, isVideo: Boolean, isPodcast: Boolean) {
    val t = abbreviation(source, isVideo, isPodcast)
    Box(Modifier.size(30.dp).clip(RoundedCornerShape(7.dp)).background(T.c.side).border(1.dp, T.c.line, RoundedCornerShape(7.dp)),
        contentAlignment = Alignment.Center) {
        Text(t, style = T.sans(if (t.length > 2) 9 else 11, FontWeight.Bold), color = T.c.mute, maxLines = 1)
    }
}

fun abbreviation(source: String, isVideo: Boolean, isPodcast: Boolean): String {
    if (isVideo) return "YT"
    val known = listOf("Wikipedia" to "W", "BBC" to "BBC", "The Guardian" to "GU", "tagesschau" to "TS", "ZDF" to "ZDF", "ORF" to "ORF",
        "Deutsche Welle" to "DW", "DW" to "DW", "Financial Times" to "FT", "The Economist" to "TE", "New York Times" to "NYT",
        "Washington Post" to "WP", "Süddeutsche" to "SZ", "SPIEGEL" to "SP", "DER SPIEGEL" to "SP", "ZEIT" to "Z", "DIE ZEIT" to "Z",
        "Der Standard" to "DS", "Quanta" to "Q", "Aeon" to "Ae", "Spektrum" to "Sp", "Quarks" to "Qu", "NASA" to "NASA",
        "Smithsonian" to "Sm", "Our World in Data" to "OWD", "The Conversation" to "TC", "Ars Technica" to "Ars", "science.ORF" to "ORF")
    known.firstOrNull { source.startsWith(it.first) }?.let { return it.second }
    if (isPodcast) return "🎙"
    val letters = source.split(" ").mapNotNull { it.firstOrNull()?.takeIf { c -> c.isLetter() } }.take(2)
    return if (letters.isEmpty()) "•" else letters.joinToString("").uppercase()
}

@Composable
fun AboBadge() {
    Text("Abo", style = T.sans(10, FontWeight.SemiBold), color = T.c.amber,
        modifier = Modifier.clip(RoundedCornerShape(8.dp)).background(T.c.amberSoft).padding(horizontal = 5.dp, vertical = 1.dp))
}

/** German relative time, like the Mac: "vor 16 Stunden" */
fun ago(millis: Long?): String {
    if (millis == null) return ""
    val m = (System.currentTimeMillis() - millis) / 60_000
    return when {
        m < 1 -> "gerade eben"
        m < 60 -> if (m == 1L) "vor 1 Minute" else "vor $m Minuten"
        m < 24 * 60 -> (m / 60).let { if (it == 1L) "vor 1 Stunde" else "vor $it Stunden" }
        m < 48 * 60 -> "gestern"
        else -> "vor ${m / 1440} Tagen"
    }
}

fun firstSentence(s: String): String {
    val t = s.trim()
    val i = Regex("[.!?](\\s|$)").find(t)?.range?.first ?: return t
    return if (i in 30..220) t.substring(0, i + 1) else t
}

/**
 * One row like the Mac's QueueRow: source chip, title, a one-line teaser, and on the right time, length, Abo.
 * Tap opens, long-press opens the details sheet.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ItemRow(item: LearnItem, published: Long? = null, teaser: String? = null, alsoAt: List<String> = emptyList(), extra: String? = null) {
    val nav = LocalNav.current
    val v = AppModel.version
    val status = remember(v, item.id) { AppModel.progress.status(item.id) }
    // swipe right = Später, swipe left = Archivieren (same as the Mac's mobile mapping)
    val swipe = rememberSwipeToDismissBoxState(confirmValueChange = { value ->
        val day = AppModel.today
        when (value) {
            SwipeToDismissBoxValue.StartToEnd -> AppModel.change { it.setStatus(item, ItemStatus.QUEUED, day) }
            SwipeToDismissBoxValue.EndToStart -> AppModel.change { it.setStatus(item, ItemStatus.ARCHIVED, day) }
            else -> {}
        }
        false
    }, positionalThreshold = { it * 0.35f })
    SwipeToDismissBox(swipe, backgroundContent = {
        val toRight = swipe.dismissDirection == SwipeToDismissBoxValue.StartToEnd
        Box(Modifier.fillMaxSize().background(if (toRight) T.c.accentSoft else T.c.side).padding(horizontal = 20.dp),
            contentAlignment = if (toRight) Alignment.CenterStart else Alignment.CenterEnd) {
            Text(if (toRight) "Später" else "Archivieren", style = T.sans(13, FontWeight.SemiBold), color = if (toRight) T.c.accent else T.c.mute)
        }
    }) {
    Row(Modifier.fillMaxWidth().background(T.c.bg).combinedClickable(onClick = { nav.open(item) }, onLongClick = { nav.sheet = item })
        .padding(start = 16.dp, end = 4.dp, top = 12.dp, bottom = 12.dp)) {
        SourceChip(item.source, item.format == "video", item.format == "podcast")
        Column(Modifier.weight(1f).padding(start = 12.dp)) {
            Text(item.title, style = T.sans(15, FontWeight.SemiBold), color = if (status == ItemStatus.DONE) T.c.mute else T.c.fg,
                maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (!teaser.isNullOrBlank()) Text(firstSentence(teaser), style = T.serif(14), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 2.dp))
            if (alsoAt.isNotEmpty()) Text("auch bei: " + alsoAt.joinToString(", "), style = T.sans(11), color = T.c.faint, maxLines = 1,
                overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 2.dp))
            Row(Modifier.padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                val bits = listOfNotNull(item.source.takeIf { it.isNotEmpty() }, published?.let { ago(it) }, item.durationMinutes?.let { "$it Min" }, extra,
                    when (status) { ItemStatus.QUEUED -> "Später"; ItemStatus.IN_PROGRESS -> "begonnen"; ItemStatus.DONE -> "✓"; else -> null })
                Text(bits.joinToString(" · "), style = T.sans(11.5f), color = T.c.mute, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, false))
                if (item.paid) { Spacer(Modifier.width(6.dp)); AboBadge() }
            }
        }
        IconButton(onClick = {
            val day = AppModel.today
            AppModel.change { it.setStatus(item, if (status == ItemStatus.QUEUED) ItemStatus.NEW else ItemStatus.QUEUED, day) }
        }) {
            Icon(if (status == ItemStatus.QUEUED || status == ItemStatus.IN_PROGRESS) Icons.Filled.Check else Icons.Filled.Add,
                if (status == ItemStatus.QUEUED) "Von der Liste" else "Später", tint = if (status == ItemStatus.QUEUED) T.c.accent else T.c.faint,
                modifier = Modifier.size(20.dp))
        }
    }
    }
    Hairline()
}

@Composable
fun Empty(text: String) {
    Text(text, style = T.serif(16), color = T.c.mute, modifier = Modifier.padding(horizontal = 20.dp, vertical = 24.dp))
}

/** The Mac's inspector as a bottom sheet: what it is, and everything you can do with it */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InspectorSheet(item: LearnItem, onDismiss: () -> Unit) {
    val nav = LocalNav.current
    val v = AppModel.version
    val feed = remember { AppModel.feedItem(item.id) }
    val status = remember(v) { AppModel.progress.status(item.id) }
    val pinned = remember(v) { AppModel.progress.item(item.id)?.pinned == true }
    val others = remember { feed?.let { Contrast.others(it, AppModel.feeds.values.flatten().distinctBy { f -> f.id }).size } ?: 0 }
    val day = AppModel.today
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = T.c.bg, dragHandle = { BottomSheetDefaults.DragHandle(color = T.c.line) }) {
        Column(Modifier.padding(horizontal = 20.dp).padding(bottom = 24.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                SourceChip(item.source, item.format == "video", item.format == "podcast")
                Text(listOfNotNull(item.source, feed?.published?.let { ago(it) }, item.durationMinutes?.let { "$it Min" }).joinToString(" · "),
                    style = T.sans(13), color = T.c.mute, modifier = Modifier.padding(start = 10.dp).weight(1f))
                if (item.paid) AboBadge()
            }
            Text(item.title, style = T.serif(21, FontWeight.SemiBold), color = T.c.fg, modifier = Modifier.padding(top = 12.dp))
            feed?.summary?.takeIf { it.isNotBlank() }?.let { Text(it, style = T.serif(15), color = T.c.mute, maxLines = 5, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 8.dp)) }
            Row(Modifier.padding(top = 16.dp)) {
                Button(onClick = { onDismiss(); nav.open(item) }, colors = ButtonDefaults.buttonColors(containerColor = T.c.fg, contentColor = T.c.bg)) {
                    Text(when (item.format) { "video" -> "Ansehen"; "podcast" -> "Anhören"; else -> "Lesen" })
                }
                Spacer(Modifier.width(8.dp))
                OutlinedButton(onClick = { AppModel.change { it.setStatus(item, if (status == ItemStatus.QUEUED) ItemStatus.NEW else ItemStatus.QUEUED, day) } }) {
                    Text(if (status == ItemStatus.QUEUED) "✓ Auf der Liste" else "Später")
                }
            }
            if (feed != null && others > 0) {
                Row(Modifier.fillMaxWidth().padding(top = 14.dp).clip(RoundedCornerShape(8.dp)).background(T.c.amberSoft)
                    .clickable { onDismiss(); nav.push(Screen.Kontrast(feed)) }.padding(12.dp)) {
                    Text("◐  $others andere Perspektive${if (others == 1) "" else "n"} →", style = T.sans(14, FontWeight.Medium), color = T.c.fg)
                }
            }
            Row(Modifier.padding(top = 10.dp)) {
                TextButton(onClick = { AppModel.change { it.setStatus(item, ItemStatus.DONE, day) }; onDismiss() }) { Text("Erledigt") }
                TextButton(onClick = { AppModel.change { it.setStatus(item, ItemStatus.ARCHIVED, day) }; onDismiss() }) { Text("Archivieren", color = T.c.mute) }
                TextButton(onClick = { AppModel.change { it.setStatus(item, ItemStatus.DROPPED, day) }; onDismiss() }) { Text("Nicht interessiert", color = T.c.mute) }
            }
            if (item.topicId == "news") {
                TextButton(onClick = { AppModel.change { it.setPinned(item, !pinned, day) } }) {
                    Text(if (pinned) "📌 Angepinnt – bleibt als zeitloses Wissen" else "Anpinnen (sonst nach 7 Tagen archiviert)", color = if (pinned) T.c.fg else T.c.mute)
                }
            }
        }
    }
}
