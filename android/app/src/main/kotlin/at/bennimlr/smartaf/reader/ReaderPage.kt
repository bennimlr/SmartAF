package at.bennimlr.smartaf.reader

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.Forward30
import androidx.compose.material.icons.outlined.MoreVert
import androidx.compose.material.icons.outlined.Pause
import androidx.compose.material.icons.outlined.PlayArrow
import androidx.compose.material.icons.outlined.Replay10
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import at.bennimlr.smartaf.core.FeedParser
import at.bennimlr.smartaf.core.ReaderKind
import at.bennimlr.smartaf.core.Transcript
import at.bennimlr.smartaf.core.TranscriptLine
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.SearchField
import at.bennimlr.smartaf.ui.share

/** Lesen, Ansehen, Anhören in der App: Artikel (Lesemodus/Webseite), PDF, YouTube, Podcast-Folge, Podcast-Feed. */
@Composable
fun ReaderPage(page: Page.Reader) {
    val app = LocalApp.current
    LaunchedEffect(page.url) { app.library.opened(page.url, page.kind, page.source) }
    when (page.kind) {
        ReaderKind.ARTICLE -> ArticleReader(page)
        ReaderKind.PDF -> PdfReader(page)
        ReaderKind.VIDEO -> VideoReader(page)
        ReaderKind.AUDIO -> AudioReader(page)
        ReaderKind.FEED -> FeedReader(page)
    }
}

/** Leiste über jedem Lesestück: zurück, Quelle, eigene Knöpfe, Menü (Teilen, im Browser öffnen …). */
@Composable
fun ReaderBar(
    page: Page.Reader,
    title: String = "",
    actions: @Composable () -> Unit = {},
    menu: @Composable (close: () -> Unit) -> Unit = {},
) {
    val state = LocalState.current
    val context = LocalContext.current
    val uri = LocalUriHandler.current
    var open by remember { mutableStateOf(false) }
    Column {
        Row(Modifier.fillMaxWidth().background(C.bar).padding(horizontal = 4.dp, vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { state.back() }) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, contentDescription = "Zurück") }
            Kicker(page.source ?: ReaderKind.host(page.url), C.mute, Modifier.weight(1f))
            actions()
            LibraryActions(page, title)
            Box {
                IconButton(onClick = { open = true }) { Icon(Icons.Outlined.MoreVert, contentDescription = "Mehr") }
                DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                    menu { open = false }
                    val app = LocalApp.current
                    val fav = remember(page.url) {
                        at.bennimlr.smartaf.core.FavoriteSources.source(page.url, page.source, app.catalog.outlets.values.firstOrNull { o -> o.name == page.source }, System.currentTimeMillis())
                    }
                    if (fav != null && page.kind != ReaderKind.AUDIO) {
                        val on = app.library.isFavorite(fav.id)
                        DropdownMenuItem(text = { Text(if (on) "Aus Lieblingsquellen entfernen" else "Zu Lieblingsquellen: ${fav.name}") }, onClick = {
                            open = false; app.library.toggleFavorite(fav)
                        })
                    }
                    DropdownMenuItem(text = { Text("Teilen") }, onClick = {
                        open = false; share(context, title.ifEmpty { page.title }, page.url)
                    })
                    DropdownMenuItem(text = { Text("Im Browser öffnen") }, onClick = {
                        open = false; runCatching { uri.openUri(page.url) }
                    })
                }
            }
        }
        HorizontalDivider(color = C.line)
    }
}

// MARK: Artikel

@Composable
private fun ArticleReader(page: Page.Reader) {
    val app = LocalApp.current
    val state = LocalState.current
    val context = LocalContext.current
    val dark = isSystemInDarkTheme()
    val c = state.keep(page) { ArticleController(context, page.url, app.webPrefs, dark) }
    val lib = app.library
    var sheet by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<at.bennimlr.smartaf.core.Highlight?>(null) }
    var stickiesOn by rememberSaveable { mutableStateOf(app.prefs.bool("showStickies", true)) }
    val pageTitle = c.title.ifEmpty { page.title }
    c.onLink = { link -> state.open(Page.Reader(link)) }
    c.onPdf = { link -> state.replaceTop(Page.Reader(link, page.title, page.source, ReaderKind.PDF)) }
    c.onProgress = { f -> lib.progress(page.url, ReaderKind.ARTICLE, f) }
    c.quotes = { lib.highlights(page.url).map { it.quote } }
    c.stickies = { lib.notes(page.url).filter { it.isSticky }.map { PageScripts.Sticky(it.id, it.body, it.posY ?: 0.0, it.color.hex) } }
    c.stickiesVisible = stickiesOn
    c.onSticky = { id, text, y, deleted ->
        val n = lib.note(id)
        if (n != null) {
            if (deleted) lib.deleteNote(id)
            else lib.updateNote(n.copy(body = text ?: n.body, posY = y ?: n.posY))
        }
    }
    c.webView.selectionActions = listOf(
        "Markieren" to { done -> c.markSelection { t -> if (t != null) lib.highlight(page.url, pageTitle, page.source, ReaderKind.ARTICLE, t); done() } },
        "Markieren mit Notiz" to { done ->
            c.markSelection { t -> if (t != null) editing = lib.highlight(page.url, pageTitle, page.source, ReaderKind.ARTICLE, t); done() }
        },
        "Ins Glossar" to { done ->
            c.selection { t ->
                val term = t?.let { lib.addTerm(it, page.url, pageTitle) }
                android.widget.Toast.makeText(
                    context, if (term != null) "Im Glossar: ${term.term}" else "Für das Glossar höchstens sechs Wörter markieren",
                    android.widget.Toast.LENGTH_SHORT,
                ).show()
                done()
            }
        },
    )
    BackHandler(enabled = c.picking || c.canGoBackInPage()) {
        if (c.picking) c.stopPicking() else c.goBackInPage()
    }
    Column(Modifier.fillMaxSize().background(C.bg)) {
        ReaderBar(page, pageTitle, actions = {
            if (c.mode == ArticleController.Mode.WEB) {
                IconButton(onClick = { if (c.picking) c.stopPicking() else c.startPicking() }) {
                    Icon(Icons.Outlined.VisibilityOff, contentDescription = "Ablenkungen ausblenden", tint = if (c.picking) C.accent else C.mute)
                }
            }
        }, menu = { close ->
            if (c.hiddenCount > 0) DropdownMenuItem(text = { Text("Ausgeblendetes wieder zeigen (${c.hiddenCount})") }, onClick = { close(); c.showHiddenAgain() })
        })
        if (c.readerAvailable) {
            SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
                val modes = listOf(ArticleController.Mode.READER to "Lesemodus", ArticleController.Mode.WEB to "Webseite")
                modes.forEachIndexed { i, (m, label) ->
                    SegmentedButton(
                        selected = c.mode == m, onClick = { c.show(m) },
                        shape = SegmentedButtonDefaults.itemShape(i, modes.size),
                    ) { Text(label) }
                }
            }
        }
        if (c.picking) {
            Row(Modifier.fillMaxWidth().background(C.accentSoft).padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("Tippe auf alles, was verschwinden soll. Es bleibt auf dieser Website ausgeblendet.", style = MaterialTheme.typography.bodySmall, modifier = Modifier.weight(1f))
                TextButton(onClick = { c.stopPicking() }) { Text("Fertig") }
            }
        }
        Box(Modifier.weight(1f).fillMaxWidth()) {
            AndroidView(factory = { WebSetup.detach(c.webView) }, modifier = Modifier.fillMaxSize())
            if (!c.loading && !c.picking) {
                NoteFab(lib.highlights(page.url).size + lib.notes(page.url).size, { sheet = true }, Modifier.align(Alignment.BottomEnd).padding(18.dp))
            }
            if (c.loading && c.mode == ArticleController.Mode.READER) {
                Column(Modifier.fillMaxSize().background(C.bg), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                    CircularProgressIndicator(color = C.accent)
                    Spacer(Modifier.height(10.dp))
                    Text("Artikel wird geladen …", style = MaterialTheme.typography.bodySmall)
                }
            }
            c.failed?.let { msg ->
                Column(Modifier.fillMaxSize().background(C.bg).padding(30.dp), verticalArrangement = Arrangement.Center) {
                    Text("Seite konnte nicht geladen werden", style = MaterialTheme.typography.titleLarge)
                    Text(msg, style = MaterialTheme.typography.bodySmall)
                }
            }
        }
    }
    if (sheet) {
        PageNotesSheet(
            page, pageTitle, onDismiss = { sheet = false },
            onAddSticky = {
                c.stickyPosition { y ->
                    val n = lib.newNote(url = page.url, itemTitle = pageTitle, posY = y)
                    stickiesOn = true; c.stickiesVisible = true; app.prefs.putBool("showStickies", true)
                    c.renderStickies(focus = n.id)
                }
            },
            stickiesVisible = stickiesOn,
            onToggleStickies = { on -> stickiesOn = on; c.stickiesVisible = on; app.prefs.putBool("showStickies", on); c.renderStickies() },
        )
    }
    editing?.let { h -> HighlightEditor(h) { editing = null } }
}

// MARK: PDF

@Composable
private fun PdfReader(page: Page.Reader) {
    val state = LocalState.current
    val context = LocalContext.current
    val c = state.keep(page) { PdfController(context, page.url) }
    Column(Modifier.fillMaxSize().background(C.bg)) {
        ReaderBar(page)
        when {
            c.loading -> Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                CircularProgressIndicator(color = C.accent); Spacer(Modifier.height(10.dp)); Text("PDF wird geladen …", style = MaterialTheme.typography.bodySmall)
            }
            c.failed != null -> EmptyNote(c.failed!!, Modifier.padding(20.dp))
            else -> BoxWithConstraints(Modifier.fillMaxSize()) {
                val px = with(LocalDensity.current) { maxWidth.toPx() }.toInt()
                val list = rememberLazyListState()
                val lib = LocalApp.current.library
                LaunchedEffect(list.firstVisibleItemIndex, c.pageCount) {
                    if (c.pageCount > 0 && list.firstVisibleItemIndex > 0) lib.progress(page.url, ReaderKind.PDF, (list.firstVisibleItemIndex + 1).toDouble() / c.pageCount)
                }
                LazyColumn(state = list, contentPadding = PaddingValues(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    item { Text(page.title.ifEmpty { "PDF" } + " · ${c.pageCount} Seiten", style = MaterialTheme.typography.labelMedium, color = C.mute) }
                    items(c.pageCount) { i ->
                        val bmp by produceState<android.graphics.Bitmap?>(null, i, px) { value = c.render(i, px) }
                        val ratio = c.ratios.getOrNull(i) ?: 1.414f
                        Box(Modifier.fillMaxWidth().aspectRatio(1f / ratio).background(Color.White)) {
                            bmp?.let { Image(it.asImageBitmap(), contentDescription = "Seite ${i + 1}", contentScale = ContentScale.FillWidth, modifier = Modifier.fillMaxSize()) }
                        }
                    }
                }
            }
        }
    }
}

// MARK: Video

@Composable
private fun VideoReader(page: Page.Reader) {
    val state = LocalState.current
    val context = LocalContext.current
    val id = Transcript.youtubeId(page.url) ?: ""
    val lib = LocalApp.current.library
    val resume = lib.entry(page.url)?.takeIf { !it.done }?.position?.toInt()?.takeIf { it > 10 }
    val start = Regex("[?&]t=(\\d+)").find(page.url)?.groupValues?.get(1)?.toIntOrNull() ?: resume
    val c = state.keep(page) { VideoController(context, id, start) }
    var sheet by remember { mutableStateOf(false) }
    LaunchedEffect(c.time.toInt() / 5) {
        if (c.duration > 0 && c.time > 1) lib.progress(page.url, ReaderKind.VIDEO, c.time / c.duration, c.time)
    }
    val full = c.fullscreen
    if (full != null) {
        BackHandler { c.exitFullscreen() }
        AndroidView(factory = { WebSetup.detach(full) }, modifier = Modifier.fillMaxSize().background(Color.Black))
        return
    }
    Column(Modifier.fillMaxSize().background(C.bg)) {
        ReaderBar(page, c.title, menu = { close ->
            val tracks = c.tracks.orEmpty()
            for (t in tracks) {
                DropdownMenuItem(
                    text = { Text("Transkript: ${t.name}" + if (t.auto) " (automatisch)" else "") },
                    onClick = { close(); c.selectTrack(t.code) },
                )
            }
        })
        AndroidView(factory = { WebSetup.detach(c.webView) }, modifier = Modifier.fillMaxWidth().aspectRatio(16f / 9f).background(Color.Black))
        Text(
            c.title.ifEmpty { page.title }, style = MaterialTheme.typography.titleMedium,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp), maxLines = 3, overflow = TextOverflow.Ellipsis,
        )
        TranscriptPanel(
            lines = c.transcript, time = c.time, onSeek = c::seek,
            onMark = { l -> lib.highlight(page.url, c.title.ifEmpty { page.title }, page.source, ReaderKind.VIDEO, l.text, l.start) },
            onNotes = { sheet = true }, noteCount = lib.highlights(page.url).size + lib.notes(page.url).size,
            note = when {
                c.transcript.isNotEmpty() -> "Untertitelspur des Videos" + (if (c.tracks.orEmpty().firstOrNull { it.code == c.trackLang }?.auto == true) " (automatisch erstellt)" else "")
                c.tracks?.isEmpty() == true -> "Dieses Video hat keine Untertitel, daher kein Transkript."
                else -> "Transkript erscheint, sobald das Video läuft."
            },
            modifier = Modifier.weight(1f),
        )
    }
    if (sheet) PageNotesSheet(page, c.title, onDismiss = { sheet = false }, onSeek = c::seek)
}

// MARK: Audio

@Composable
private fun AudioReader(page: Page.Reader) {
    val state = LocalState.current
    val lib = LocalApp.current.library
    val c = state.keep(page) {
        AudioController(page.url, page.transcript, lib.entry(page.url)?.takeIf { !it.done }?.position ?: 0.0)
    }
    var sheet by remember { mutableStateOf(false) }
    LaunchedEffect(c.time.toInt() / 5) {
        if (c.duration > 0 && c.time > 1) lib.progress(page.url, ReaderKind.AUDIO, c.time / c.duration, c.time)
    }
    Column(Modifier.fillMaxSize().background(C.bg)) {
        ReaderBar(page)
        Column(Modifier.padding(horizontal = 20.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(page.title.ifEmpty { "Folge" }, style = MaterialTheme.typography.headlineSmall, maxLines = 4, overflow = TextOverflow.Ellipsis)
            c.failed?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = Color(0xFFC0392B)) }
            Slider(
                value = if (c.duration > 0) (c.time / c.duration).toFloat().coerceIn(0f, 1f) else 0f,
                onValueChange = { c.seek(it * c.duration) }, enabled = c.ready,
                colors = SliderDefaults.colors(thumbColor = C.accent, activeTrackColor = C.accent, inactiveTrackColor = C.line),
            )
            Row(Modifier.fillMaxWidth()) {
                Text(Transcript.clock(c.time), style = MaterialTheme.typography.labelSmall, color = C.mute)
                Spacer(Modifier.weight(1f))
                Text(if (c.duration > 0) Transcript.clock(c.duration) else "–:–", style = MaterialTheme.typography.labelSmall, color = C.mute)
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { c.skip(-10.0) }) { Icon(Icons.Outlined.Replay10, contentDescription = "10 Sekunden zurück") }
                Spacer(Modifier.width(18.dp))
                Box(
                    Modifier.size(64.dp).clip(CircleShape).background(if (c.ready) C.accent else C.line).clickable(enabled = c.ready) { c.toggle() },
                    contentAlignment = Alignment.Center,
                ) {
                    if (!c.ready && c.failed == null) CircularProgressIndicator(color = Color.White, modifier = Modifier.size(26.dp), strokeWidth = 2.dp)
                    else Icon(if (c.playing) Icons.Outlined.Pause else Icons.Outlined.PlayArrow, contentDescription = if (c.playing) "Pause" else "Abspielen", tint = Color.White, modifier = Modifier.size(34.dp))
                }
                Spacer(Modifier.width(18.dp))
                IconButton(onClick = { c.skip(30.0) }) { Icon(Icons.Outlined.Forward30, contentDescription = "30 Sekunden vor") }
                Spacer(Modifier.width(10.dp))
                TextButton(onClick = { c.nextSpeed() }) {
                    Text((if (c.speed % 1f == 0f) c.speed.toInt().toString() else c.speed.toString().replace('.', ',')) + "×", fontWeight = FontWeight.SemiBold)
                }
            }
        }
        HorizontalDivider(color = C.line)
        TranscriptPanel(
            lines = c.transcript, time = c.time, onSeek = c::seek,
            onMark = { l -> lib.highlight(page.url, page.title, page.source, ReaderKind.AUDIO, l.text, l.start) },
            onNotes = { sheet = true }, noteCount = lib.highlights(page.url).size + lib.notes(page.url).size,
            note = when (c.transcriptState) {
                true -> "Transkript vom Podcast mitgeliefert"
                false -> "Zu dieser Folge liefert der Podcast kein Transkript."
                null -> "Transkript wird geladen …"
            },
            modifier = Modifier.weight(1f),
        )
    }
    if (sheet) PageNotesSheet(page, page.title, onDismiss = { sheet = false }, onSeek = c::seek)
}

/** Mitlaufendes Transkript: aktuelle Zeile hervorgehoben, antippen springt hin, Suche filtert. */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
fun TranscriptPanel(
    lines: List<TranscriptLine>,
    time: Double,
    onSeek: (Double) -> Unit,
    note: String,
    modifier: Modifier = Modifier,
    onMark: ((TranscriptLine) -> Unit)? = null,
    onNotes: (() -> Unit)? = null,
    noteCount: Int = 0,
) {
    val marked = remember { androidx.compose.runtime.mutableStateListOf<Double>() }
    var query by rememberSaveable { mutableStateOf("") }
    var follow by rememberSaveable { mutableStateOf(true) }
    val shown = remember(lines, query) { Transcript.search(lines, query) }
    val current = if (query.isBlank()) Transcript.current(lines, time) else null
    val list = rememberLazyListState()
    LaunchedEffect(current, follow) {
        if (follow && current != null && current > 1) list.animateScrollToItem((current - 1).coerceAtLeast(0))
    }
    Column(modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Kicker("Transkript", C.mute, Modifier.weight(1f))
            if (onNotes != null) {
                Text(
                    if (noteCount > 0) "Notizen ($noteCount)" else "Notizen", style = MaterialTheme.typography.labelMedium, color = C.accent,
                    modifier = Modifier.clickable(onClick = onNotes).padding(4.dp),
                )
                Spacer(Modifier.width(8.dp))
            }
            if (lines.isNotEmpty()) {
                Text(
                    if (follow) "Mitlaufen an" else "Mitlaufen aus", style = MaterialTheme.typography.labelMedium,
                    color = if (follow) C.accent else C.mute, modifier = Modifier.clickable { follow = !follow }.padding(4.dp),
                )
            }
        }
        if (lines.size > 20) SearchField(query, { query = it }, "Im Transkript suchen", Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
        Text(note, style = MaterialTheme.typography.labelSmall, color = C.faint, modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
        LazyColumn(state = list, contentPadding = PaddingValues(start = 8.dp, end = 8.dp, bottom = 40.dp)) {
            itemsIndexed(shown) { i, l ->
                val on = query.isBlank() && i == current
                val isMarked = l.start in marked
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp))
                        .background(if (isMarked) C.amberSoft else if (on) C.accentSoft else Color.Transparent)
                        .combinedClickable(
                            onClick = { onSeek(l.start) },
                            onLongClick = onMark?.let { m -> { m(l); marked.add(l.start) } },
                        ).padding(horizontal = 8.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Text(Transcript.clock(l.start), style = MaterialTheme.typography.labelSmall, color = C.accent, modifier = Modifier.width(52.dp))
                    Text(l.text, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
                }
            }
        }
    }
}

// MARK: Podcast-Feed

@Composable
private fun FeedReader(page: Page.Reader) {
    val state = LocalState.current
    val loader = remember { at.bennimlr.smartaf.data.FeedLoader() }
    val entries by produceState<List<FeedParser.Entry>?>(null, page.url) { value = loader.entries(page.url) }
    Column(Modifier.fillMaxSize().background(C.bg)) {
        ReaderBar(page)
        val list = entries
        when {
            list == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = C.accent) }
            list.isEmpty() -> EmptyNote("Der Feed liefert gerade keine Folgen.", Modifier.padding(20.dp))
            else -> LazyColumn(contentPadding = PaddingValues(20.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                item { Text(page.title.ifEmpty { "Folgen" }, style = MaterialTheme.typography.headlineSmall, modifier = Modifier.padding(bottom = 10.dp)) }
                items(list.take(60)) { e ->
                    Column(
                        Modifier.fillMaxWidth().clickable {
                            val audio = e.audio
                            if (audio != null) state.open(Page.Reader(audio, e.title, page.title.ifEmpty { page.source }, ReaderKind.AUDIO, e.transcript))
                            else if (e.link.isNotEmpty()) state.open(Page.Reader(e.link, e.title, page.title))
                        }.padding(vertical = 10.dp),
                        verticalArrangement = Arrangement.spacedBy(3.dp),
                    ) {
                        val meta = listOfNotNull(
                            e.date?.let { at.bennimlr.smartaf.ui.timeAgo(it) }, e.duration?.let { d -> durationLabel(d) },
                            if (e.transcript != null) "mit Transkript" else null,
                        ).joinToString(" · ")
                        if (meta.isNotEmpty()) Text(meta, style = MaterialTheme.typography.labelSmall, color = C.mute)
                        Text(e.title, style = MaterialTheme.typography.titleMedium, maxLines = 3, overflow = TextOverflow.Ellipsis)
                        if (e.summary.isNotEmpty()) Text(e.summary, style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                    HorizontalDivider(color = C.line)
                }
            }
        }
    }
}

/** itunes:duration („3725“ oder „1:02:05“) → „62 Min.“ */
private fun durationLabel(raw: String): String? {
    val s = Transcript.seconds(raw.trim()) ?: return null
    if (s <= 0) return null
    return "${(s / 60).toInt().coerceAtLeast(1)} Min."
}
