package at.bennimlr.smartaf.ui.pages

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.toArgb
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import at.bennimlr.smartaf.core.Background
import at.bennimlr.smartaf.core.Conflict
import at.bennimlr.smartaf.core.Geo
import at.bennimlr.smartaf.core.MarketQuote
import at.bennimlr.smartaf.core.Markets
import at.bennimlr.smartaf.core.Monitor
import at.bennimlr.smartaf.core.Story
import at.bennimlr.smartaf.core.Topic
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.PageHeader
import at.bennimlr.smartaf.ui.SectionTitle
import at.bennimlr.smartaf.ui.SmartAFTheme
import at.bennimlr.smartaf.ui.StoryRow
import at.bennimlr.smartaf.ui.card
import at.bennimlr.smartaf.ui.rememberOpenLink
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.expressions.Expression
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.layers.Property
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.layers.SymbolLayer
import org.maplibre.android.style.sources.GeoJsonSource

/** Dunkle Karte von OpenFreeMap (Daten © OpenStreetMap), ohne Schlüssel. */
private const val MAP_STYLE = "https://tiles.openfreemap.org/styles/dark"

private sealed interface Pick {
    data class CountryPick(val id: String) : Pick
    data class ConflictPick(val id: String) : Pick
}

/**
 * Monitor: Weltlage auf einen Blick. Karte mit Meldungen je Land (Ebene + Zeitraum),
 * Konfliktlage (CFR), Spalten nach Weltregion, Marktkacheln, „Meistberichtet“.
 * Immer dunkel, wie auf dem Mac.
 */
@Composable
fun MonitorTab() = SmartAFTheme(forceDark = true) {
    val app = LocalApp.current
    val state = LocalState.current
    var layerName by rememberSaveable { mutableStateOf(Monitor.Layer.ALLE.name) }
    var periodName by rememberSaveable { mutableStateOf(Monitor.Period.TWO_DAYS.name) }
    var showConflicts by rememberSaveable { mutableStateOf(true) }
    var showColumns by rememberSaveable { mutableStateOf(true) }
    var region by remember { mutableStateOf<Triple<String, Pair<Double, Double>, Double>?>(null) }
    var pick by remember { mutableStateOf<Pick?>(null) }
    val layer = Monitor.Layer.valueOf(layerName)
    val period = Monitor.Period.valueOf(periodName)

    LaunchedEffect(Unit) {
        app.news.start()
        app.markets.refreshIfNeeded()
        app.people.loadIfNeeded()
    }

    val stories = app.news.visible
    val info = app.news.info
    val states = remember(stories, info, layer, period) { Monitor.states(stories, info, layer, period) }
    val countryJson = remember(states) { Monitor.countryGeoJson(states) }
    val conflictJson = remember { Monitor.conflictGeoJson(app.conflicts.conflicts) }

    Column(Modifier.fillMaxSize().background(C.bg)) {
        Column(Modifier.padding(start = 20.dp, end = 12.dp, top = 20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            PageHeader("Nachrichtenlage", "Monitor") {
                androidx.compose.runtime.CompositionLocalProvider(androidx.compose.material3.LocalContentColor provides C.fg) { SettingsButton() }
            }
        }
        LazyRow(contentPadding = PaddingValues(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 4.dp)) {
            items(Monitor.Layer.entries) { l -> Chip(l.title, l == layer) { layerName = l.name } }
        }
        LazyRow(
            contentPadding = PaddingValues(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.padding(top = 8.dp, bottom = 10.dp),
        ) {
            items(Monitor.Period.entries) { p -> Chip(p.title, p == period) { periodName = p.name } }
            item { Spacer(Modifier.width(6.dp)) }
            item { Chip("Konflikte", showConflicts) { showConflicts = !showConflicts } }
            item { Chip("Spalten", showColumns) { showColumns = !showColumns } }
        }

        Box(Modifier.fillMaxWidth().height(300.dp)) {
            MonitorMap(
                countryJson = countryJson,
                conflictJson = conflictJson,
                color = Color(layer.argb),
                showConflicts = showConflicts,
                region = region,
                onCountry = { pick = Pick.CountryPick(it) },
                onConflict = { pick = Pick.ConflictPick(it) },
                modifier = Modifier.fillMaxSize(),
            )
            LazyRow(
                Modifier.align(Alignment.BottomStart).padding(bottom = 8.dp),
                contentPadding = PaddingValues(horizontal = 10.dp), horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                items(Monitor.regions) { r ->
                    Text(
                        r.first, style = MaterialTheme.typography.labelMedium,
                        color = if (region?.first == r.first) Color.Black else C.fg,
                        modifier = Modifier.clip(CircleShape).background(if (region?.first == r.first) C.fg else C.bg.copy(alpha = 0.8f))
                            .clickable { region = r }.padding(horizontal = 11.dp, vertical = 5.dp),
                    )
                }
            }
            Text(
                "© OpenFreeMap · © OpenStreetMap", style = MaterialTheme.typography.labelSmall, color = C.faint,
                modifier = Modifier.align(Alignment.TopEnd).padding(6.dp),
            )
        }

        LazyColumn(
            contentPadding = PaddingValues(top = 16.dp, bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
            modifier = Modifier.weight(1f),
        ) {
            item {
                Text(
                    "${states.sumOf { it.stories.size }} Meldungen aus ${states.size} Ländern · ${layer.title} · ${period.title}",
                    style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(horizontal = 20.dp),
                )
            }
            if (showColumns) {
                val columns = Monitor.columns(states, perColumn = 4).filter { it.stories.isNotEmpty() }
                if (columns.isNotEmpty()) item {
                    LazyRow(contentPadding = PaddingValues(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        items(columns, key = { it.id }) { col -> RegionColumn(col) { state.open(Page.Story(it.id)) } }
                    }
                }
            }
            item { MarketSection() }
            item { TopCountries(states) { pick = Pick.CountryPick(it) } }
            item { ConflictNote() }
        }
    }

    when (val p = pick) {
        is Pick.CountryPick -> CountrySheet(p.id, states.firstOrNull { it.id == p.id }, onClose = { pick = null }, onConflict = { pick = Pick.ConflictPick(it) })
        is Pick.ConflictPick -> app.conflicts.conflicts.firstOrNull { it.id == p.id }?.let { c ->
            ConflictSheet(c, states, onClose = { pick = null }, onCountry = { pick = Pick.CountryPick(it) })
        }
        null -> {}
    }
}

/** MapLibre-Karte mit zwei Datenquellen: Länder-Punkte (Größe = Berichte) und Konflikte (Farbe = Lage). */
@Composable
private fun MonitorMap(
    countryJson: String,
    conflictJson: String,
    color: Color,
    showConflicts: Boolean,
    region: Triple<String, Pair<Double, Double>, Double>?,
    onCountry: (String) -> Unit,
    onConflict: (String) -> Unit,
    modifier: Modifier,
) {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var map by remember { mutableStateOf<MapLibreMap?>(null) }
    var style by remember { mutableStateOf<Style?>(null) }
    val countryTap by rememberUpdatedState(onCountry)
    val conflictTap by rememberUpdatedState(onConflict)
    val initial = remember { Triple(countryJson, conflictJson, color) }

    val mapView = remember { mutableStateOf<MapView?>(null) }
    AndroidView(
        modifier = modifier,
        factory = { ctx: Context ->
            MapLibre.getInstance(ctx)
            MapView(ctx).also { view ->
                mapView.value = view
                view.onCreate(null)
                view.getMapAsync { m ->
                    m.uiSettings.isRotateGesturesEnabled = false
                    m.uiSettings.isTiltGesturesEnabled = false
                    m.uiSettings.isCompassEnabled = false
                    m.uiSettings.isLogoEnabled = false
                    m.cameraPosition = org.maplibre.android.camera.CameraPosition.Builder().target(LatLng(25.0, 10.0)).zoom(0.6).build()
                    m.setStyle(Style.Builder().fromUri(MAP_STYLE)) { s ->
                        addLayers(s, initial.first, initial.second, initial.third)
                        style = s
                    }
                    m.addOnMapClickListener { point ->
                        val screen = m.projection.toScreenLocation(point)
                        val hits = m.queryRenderedFeatures(screen, "conflict-dots", "country-dots")
                        val conflict = hits.firstNotNullOfOrNull { f -> if (f.hasProperty("cid")) f.getStringProperty("cid") else null }
                        val country = hits.firstNotNullOfOrNull { f -> if (f.hasProperty("id")) f.getStringProperty("id") else null }
                        when {
                            conflict != null -> { conflictTap(conflict); true }
                            country != null -> { countryTap(country); true }
                            else -> false
                        }
                    }
                    map = m
                }
            }
        },
    )

    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            val v = mapView.value ?: return@LifecycleEventObserver
            when (event) {
                Lifecycle.Event.ON_START -> v.onStart()
                Lifecycle.Event.ON_RESUME -> v.onResume()
                Lifecycle.Event.ON_PAUSE -> v.onPause()
                Lifecycle.Event.ON_STOP -> v.onStop()
                else -> {}
            }
        }
        lifecycle.addObserver(observer)
        // Der Tab kann geöffnet werden, wenn die Activity schon läuft
        if (lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) mapView.value?.onStart()
        if (lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) mapView.value?.onResume()
        onDispose {
            lifecycle.removeObserver(observer)
            mapView.value?.let { v -> v.onPause(); v.onStop(); v.onDestroy() }
            mapView.value = null
        }
    }

    LaunchedEffect(style, countryJson) { style?.getSourceAs<GeoJsonSource>("countries")?.setGeoJson(countryJson) }
    LaunchedEffect(style, color) {
        style?.getLayerAs<CircleLayer>("country-dots")?.setProperties(
            PropertyFactory.circleColor(color.toArgb()), PropertyFactory.circleStrokeColor(color.toArgb()),
        )
    }
    LaunchedEffect(style, showConflicts) {
        style?.getLayerAs<CircleLayer>("conflict-dots")?.setProperties(
            PropertyFactory.visibility(if (showConflicts) Property.VISIBLE else Property.NONE),
        )
    }
    LaunchedEffect(map, region) {
        val m = map ?: return@LaunchedEffect
        val r = region ?: return@LaunchedEffect
        m.animateCamera(CameraUpdateFactory.newLatLngZoom(LatLng(r.second.first, r.second.second), r.third), 700)
    }
}

private fun addLayers(s: Style, countryJson: String, conflictJson: String, color: Color) {
    s.addSource(GeoJsonSource("countries", countryJson))
    s.addSource(GeoJsonSource("conflicts", conflictJson))
    s.addLayer(
        CircleLayer("country-dots", "countries").withProperties(
            PropertyFactory.circleRadius(
                Expression.interpolate(Expression.linear(), Expression.get("size"), Expression.stop(0, 7), Expression.stop(1, 24)),
            ),
            PropertyFactory.circleColor(color.toArgb()),
            PropertyFactory.circleOpacity(0.45f),
            PropertyFactory.circleStrokeColor(color.toArgb()),
            PropertyFactory.circleStrokeWidth(1.5f),
        ),
    )
    s.addLayer(
        SymbolLayer("country-count", "countries").withProperties(
            PropertyFactory.textField(Expression.toString(Expression.get("count"))),
            PropertyFactory.textSize(11f),
            PropertyFactory.textColor(android.graphics.Color.WHITE),
            PropertyFactory.textFont(arrayOf("Noto Sans Regular")),
            PropertyFactory.textAllowOverlap(true),
            PropertyFactory.textIgnorePlacement(true),
        ),
    )
    val statusColor = Expression.match(
        Expression.get("status"),
        Expression.color(android.graphics.Color.GRAY),
        *Conflict.Status.entries.map { Expression.stop(it.name.lowercase(), Expression.color(it.argb.toInt())) }.toTypedArray(),
    )
    s.addLayer(
        CircleLayer("conflict-dots", "conflicts").withProperties(
            PropertyFactory.circleRadius(5f),
            PropertyFactory.circleColor(statusColor),
            PropertyFactory.circleStrokeColor(android.graphics.Color.BLACK),
            PropertyFactory.circleStrokeWidth(1f),
        ),
    )
}

/** Spalte einer Weltregion mit den wichtigsten Meldungen. */
@Composable
private fun RegionColumn(col: Monitor.Column, onStory: (Story) -> Unit) {
    val app = LocalApp.current
    Column(Modifier.width(260.dp).card(C).padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Kicker(col.title.uppercase())
        for (s in col.stories) {
            Column(Modifier.fillMaxWidth().clickable { onStory(s) }, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(s.lead.title, style = MaterialTheme.typography.titleSmall, maxLines = 3, overflow = TextOverflow.Ellipsis)
                Text(
                    app.news.outletName(s.lead.outletId) + if (s.outletIds.size > 1) " · ${s.outletIds.size} Quellen" else "",
                    style = MaterialTheme.typography.labelSmall, color = C.mute,
                )
            }
        }
    }
}

/** Marktkacheln: Kurs, Veränderung zum Vortag, 5-Tage-Verlauf. */
@Composable
private fun MarketSection() {
    val app = LocalApp.current
    val store = app.markets
    val open = rememberOpenLink()
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle("Märkte", Modifier.padding(horizontal = 20.dp), action = if (store.loading) null else "Aktualisieren") {
            store.refreshIfNeeded(force = true)
        }
        when {
            store.quotes.isNotEmpty() -> LazyRow(contentPadding = PaddingValues(horizontal = 20.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                items(store.quotes, key = { it.id }) { q -> MarketTile(q) { open(Markets.pageUrl(q.id), q.name) } }
            }
            store.loading -> EmptyNote("Kurse werden geladen …", Modifier.padding(horizontal = 20.dp))
            store.failed -> EmptyNote("Kurse gerade nicht erreichbar.", Modifier.padding(horizontal = 20.dp))
        }
        Text(
            "Quelle: ${store.config.source}", style = MaterialTheme.typography.labelSmall, color = C.faint,
            modifier = Modifier.padding(horizontal = 20.dp).clickable { open(store.config.sourceURL, store.config.source) },
        )
    }
}

@Composable
private fun MarketTile(q: MarketQuote, onClick: () -> Unit) {
    val up = q.change >= 0
    val tint = if (up) Color(0xFF4DBF73) else Color(0xFFED4D42)
    Column(Modifier.width(150.dp).card(C).clickable(onClick = onClick).padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(q.name, style = MaterialTheme.typography.labelMedium, color = C.mute, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(Markets.format(q.price), style = MaterialTheme.typography.titleMedium)
        Text(
            (if (up) "+" else "") + String.format(java.util.Locale.GERMAN, "%.2f", q.change) + " %",
            style = MaterialTheme.typography.labelLarge, color = tint,
        )
        Sparkline(q.closes, tint, Modifier.fillMaxWidth().height(30.dp))
    }
}

@Composable
private fun Sparkline(values: List<Double>, color: Color, modifier: Modifier) {
    if (values.size < 2) { Spacer(modifier); return }
    Canvas(modifier) {
        val min = values.min()
        val span = (values.max() - min).takeIf { it > 0 } ?: 1.0
        val path = Path()
        values.forEachIndexed { i, v ->
            val x = size.width * i / (values.size - 1)
            val y = size.height - (size.height * ((v - min) / span)).toFloat()
            if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
        }
        drawPath(path, color, style = Stroke(width = 1.5.dp.toPx()))
    }
}

/** Meistberichtete Länder mit Balken. */
@Composable
private fun TopCountries(states: List<Monitor.CountryState>, onCountry: (String) -> Unit) {
    val top = states.sortedByDescending { it.reports }.take(12)
    Column(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionTitle("Meistberichtet")
        if (top.isEmpty()) { EmptyNote("Noch keine Meldungen mit Länderbezug."); return }
        val max = top.first().reports.coerceAtLeast(1)
        for (s in top) {
            Row(Modifier.fillMaxWidth().clickable { onCountry(s.id) }.padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(s.name, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.width(120.dp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Box(Modifier.weight(1f).height(8.dp)) {
                    Box(Modifier.fillMaxWidth(s.reports.toFloat() / max).fillMaxSize().clip(RoundedCornerShape(4.dp)).background(C.accent))
                }
                Text("${s.reports}", style = MaterialTheme.typography.labelMedium, color = C.mute, modifier = Modifier.padding(start = 10.dp).width(32.dp))
            }
        }
        Text("Berichte = Artikel aller Quellen zu Meldungen über das Land.", style = MaterialTheme.typography.labelSmall, color = C.faint)
    }
}

/** Herkunft der Konfliktlage. */
@Composable
private fun ConflictNote() {
    val app = LocalApp.current
    val open = rememberOpenLink()
    val c = app.conflicts
    if (c.conflicts.isEmpty()) return
    Column(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        SectionTitle("Konfliktlage")
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            for (s in Conflict.Status.entries) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Box(Modifier.size(8.dp).clip(CircleShape).background(Color(s.argb)))
                    Text(s.title, style = MaterialTheme.typography.labelSmall, color = C.mute)
                }
            }
        }
        Text(
            "${c.conflicts.size} Konflikte · Quelle: ${c.source}, Stand ${c.asOf}",
            style = MaterialTheme.typography.labelSmall, color = C.faint,
            modifier = Modifier.clickable { open(c.sourceURL, c.source) },
        )
    }
}

@Composable
private fun ConflictCard(c: Conflict, onClick: (() -> Unit)?) {
    Row(
        Modifier.fillMaxWidth().card(C).then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier).padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(Modifier.padding(top = 5.dp).size(10.dp).clip(CircleShape).background(Color(c.status.argb)))
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(c.name, style = MaterialTheme.typography.titleSmall)
            Text("Lage: ${c.status.title} · Bedeutung: ${c.impact.title}", style = MaterialTheme.typography.labelMedium, color = C.mute)
            if (c.types.isNotEmpty()) Text(c.types.joinToString(" · "), style = MaterialTheme.typography.labelSmall, color = C.faint)
        }
    }
}

/** Land: Zahlen, Staatsspitze, Konflikte, Meldungen, Hintergrund. Alles auf Abruf, nicht auf der Karte. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun CountrySheet(id: String, cs: Monitor.CountryState?, onClose: () -> Unit, onConflict: (String) -> Unit) {
    val app = LocalApp.current
    val state = LocalState.current
    val name = cs?.name ?: Geo.byId[id]?.name ?: id
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = false)
    ModalBottomSheet(onDismissRequest = onClose, sheetState = sheet, containerColor = C.bar) {
        LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Kicker("Land")
                    Text(name, style = MaterialTheme.typography.headlineSmall)
                    if (cs != null) {
                        val src = Monitor.sources(cs.outlets, app.catalog)
                        Text(
                            "${cs.stories.size} Meldungen · ${cs.reports} Berichte · ${src.outlets} Quellen" +
                                (src.trust?.let { " · Vertrauen Ø $it" } ?: ""),
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
            }
            val leaders = app.people.leaders(id)
            if (leaders.isNotEmpty()) item {
                Column {
                    Kicker("Staatsspitze")
                    for (p in leaders) PersonRow(p, compact = true)
                }
            }
            val conflicts = app.conflicts.touching(id)
            if (conflicts.isNotEmpty()) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Kicker("Konfliktlage (${app.conflicts.source})")
                    for (c in conflicts) ConflictCard(c) { onConflict(c.id) }
                }
            }
            item { SectionTitle(if (cs == null) "Keine Meldungen im Zeitraum" else "Meldungen") }
            if (cs != null) items(cs.stories.take(15), key = { it.id }) { s ->
                StoryRow(s, app.catalog) { onClose(); state.open(Page.Story(s.id)) }
            }
            item { CountryBackground(name, id) }
            item { LookupRow(name) }
        }
    }
}

@Composable
private fun CountryBackground(name: String, id: String) {
    val app = LocalApp.current
    val matches = remember(id) { Background.matches(name, "", listOf(id), Topic.POLITIK, app.learning) }
    if (matches.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Kicker("Hintergrund")
        for (m in matches) ResourceRow(m.resource, showCategory = true)
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun ConflictSheet(c: Conflict, states: List<Monitor.CountryState>, onClose: () -> Unit, onCountry: (String) -> Unit) {
    val app = LocalApp.current
    val state = LocalState.current
    val open = rememberOpenLink()
    val stories = remember(c.id, states) {
        states.filter { it.id in c.countries }.flatMap { it.stories }.distinctBy { it.id }.sortedByDescending { it.latest }.take(12)
    }
    ModalBottomSheet(onDismissRequest = onClose, containerColor = C.bar) {
        LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Kicker("Konflikt")
                    ConflictCard(c, null)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        for (iso in c.countries) {
                            Text(
                                Geo.byId[iso]?.name ?: iso, style = MaterialTheme.typography.labelLarge, color = C.accent,
                                modifier = Modifier.clip(CircleShape).background(C.accentSoft).clickable { onCountry(iso) }
                                    .padding(horizontal = 12.dp, vertical = 6.dp),
                            )
                        }
                    }
                    Text(
                        "Einschätzung: ${app.conflicts.source}, Stand ${app.conflicts.asOf}",
                        style = MaterialTheme.typography.labelSmall, color = C.faint,
                        modifier = Modifier.clickable { open(app.conflicts.methodURL.ifEmpty { app.conflicts.sourceURL }, app.conflicts.source) },
                    )
                }
            }
            item { SectionTitle(if (stories.isEmpty()) "Keine Meldungen im Zeitraum" else "Meldungen") }
            items(stories, key = { it.id }) { s -> StoryRow(s, app.catalog) { onClose(); state.open(Page.Story(s.id)) } }
            item {
                val matches = remember(c.id) { Background.matches(c.name, c.types.joinToString(" "), c.countries, Topic.POLITIK, app.learning) }
                if (matches.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Kicker("Hintergrund")
                    for (m in matches) ResourceRow(m.resource, showCategory = true)
                }
            }
            item { LookupRow(c.name) }
        }
    }
}
