package at.bennimlr.smartaf.ui.pages

import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.getValue
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import at.bennimlr.smartaf.core.CountryNames
import at.bennimlr.smartaf.core.Outlet
import at.bennimlr.smartaf.core.SourceSelection
import at.bennimlr.smartaf.ui.BackBar
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState

/** Einstellungen: Quellenauswahl (welche Medien, gratis oder auch Premium) – wie am Mac. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun SettingsPage() {
    val app = LocalApp.current
    val state = LocalState.current
    val sources = app.sources
    val sel = sources.selection
    val byCountry = remember { app.catalog.outletsWithFeeds().groupBy { it.country } }

    Column(Modifier.fillMaxSize()) {
        BackBar("Einstellungen", onBack = { state.back() })
        LazyColumn(
            contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(bottom = 12.dp)) {
                    Text("Quellen", style = MaterialTheme.typography.titleLarge)
                    Text(
                        "Welche Medien in den News erscheinen. Feeds aus deinen Lernpaketen bleiben immer an.",
                        style = MaterialTheme.typography.bodySmall,
                    )
                    val options = SourceSelection.AccessFilter.entries
                    SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                        options.forEachIndexed { i, f ->
                            SegmentedButton(
                                selected = sel.access == f,
                                onClick = { sources.update { it.copy(access = f) } },
                                shape = SegmentedButtonDefaults.itemShape(i, options.size),
                            ) { Text(f.label, maxLines = 1) }
                        }
                    }
                }
            }
            for ((country, outlets) in byCountry) {
                item(key = "h-$country") {
                    Row(Modifier.fillMaxWidth().padding(top = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Kicker(CountryNames.name(country), modifier = Modifier.weight(1f))
                        val allOn = outlets.all { sel.isOn(it.id) }
                        TextButton(onClick = { sources.update { it.setAll(outlets.map(Outlet::id), on = !allOn) } }) {
                            Text(if (allOn) "Alle aus" else "Alle an")
                        }
                    }
                }
                items(outlets, key = { it.id }) { o -> OutletRow(o, sel) { on -> sources.update { it.set(o.id, on) } } }
            }
            item(key = "web") { WebDataSection() }
        }
    }
}

@Composable
private fun OutletRow(o: Outlet, sel: SourceSelection, onToggle: (Boolean) -> Unit) {
    val allowed = o.accessLevel <= sel.access.maxLevel
    Row(
        Modifier.fillMaxWidth().padding(vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(o.name, style = MaterialTheme.typography.bodyMedium, color = if (allowed) C.fg else C.faint)
            val parts = buildList {
                add(o.accessLevel.label)
                o.trust?.let { add("$it % vertrauen") }
                if (!allowed) add("durch Filter ausgeblendet")
            }
            Text(parts.joinToString(" · "), style = MaterialTheme.typography.bodySmall)
        }
        Switch(
            checked = sel.isOn(o.id), onCheckedChange = onToggle,
            colors = SwitchDefaults.colors(checkedTrackColor = C.accent),
        )
    }
}

/** Websites: Logins und Cookies bleiben gespeichert (wie im Browser); hier lassen sie sich löschen. */
@Composable
private fun WebDataSection() {
    var cleared by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().padding(top = 28.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("Websites", style = MaterialTheme.typography.titleLarge)
        Text(
            "Anmeldungen, Cookies und Cookie-Einwilligungen bleiben in der App gespeichert, damit du dich bei Zeitungen nur einmal anmelden musst.",
            style = MaterialTheme.typography.bodySmall,
        )
        TextButton(onClick = { at.bennimlr.smartaf.reader.WebSetup.clearAll(); cleared = true }, enabled = !cleared) {
            Text(if (cleared) "Website-Daten gelöscht" else "Website-Daten löschen")
        }
    }
}
