package at.bennimlr.smartaf.ui.pages

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Groups
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import at.bennimlr.smartaf.core.CountryNames
import at.bennimlr.smartaf.core.Geo
import at.bennimlr.smartaf.core.People
import at.bennimlr.smartaf.core.Person
import at.bennimlr.smartaf.ui.BackBar
import at.bennimlr.smartaf.ui.C
import at.bennimlr.smartaf.ui.EmptyNote
import at.bennimlr.smartaf.ui.Kicker
import at.bennimlr.smartaf.ui.LocalApp
import at.bennimlr.smartaf.ui.LocalState
import at.bennimlr.smartaf.ui.Page
import at.bennimlr.smartaf.ui.SearchField
import at.bennimlr.smartaf.ui.SectionTitle
import coil.compose.AsyncImage

private fun countryName(iso: String) = Geo.byId[iso]?.name ?: CountryNames.name(iso)

/** Kurzprofil: Bild, Name, Amt oder Lebensdaten, Wikidata-Beschreibung, Links zu Britannica, bpb, Wikidata. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun PersonRow(p: Person, compact: Boolean = false) {
    val app = LocalApp.current
    val state = LocalState.current
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.size(if (compact) 44.dp else 56.dp).clip(CircleShape).background(C.field), contentAlignment = Alignment.Center) {
            if (p.thumbnail != null) {
                AsyncImage(model = p.thumbnail, contentDescription = p.name, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            } else Icon(Icons.Outlined.Person, contentDescription = null, tint = C.faint)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(p.name, style = if (compact) MaterialTheme.typography.titleSmall else MaterialTheme.typography.titleMedium)
            (p.officeText ?: p.lifeText)?.let { Text(it, style = MaterialTheme.typography.labelMedium, color = C.mute) }
            if (!compact) p.description?.let { Text(it, style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis) }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(top = 2.dp)) {
                p.britannicaUrl?.let { u -> LinkText("Britannica") { state.open(Page.Reader(u, p.name, "Britannica")) } }
                app.lookup.firstOrNull { it.name == "bpb" }?.let { l -> LinkText("bpb") { state.open(Page.Reader(l.url(p.name), "bpb: ${p.name}", "bpb")) } }
                LinkText("Wikidata") { state.open(Page.Reader(p.wikidataUrl, p.name, "Wikidata")) }
            }
        }
    }
}

@Composable
private fun LinkText(label: String, onClick: () -> Unit) {
    Text(label, style = MaterialTheme.typography.labelLarge, color = C.accent, modifier = Modifier.clickable(onClick = onClick).padding(vertical = 4.dp))
}

/** Persönlichkeiten: „Aktuell im Amt“ nach Land oder „Geschichte“ nach Gruppen. */
@Composable
fun PeoplePage() {
    val app = LocalApp.current
    val state = LocalState.current
    val store = app.people
    var tab by rememberSaveable { mutableStateOf("geschichte") }
    var query by rememberSaveable { mutableStateOf("") }
    LaunchedEffect(Unit) { store.loadIfNeeded() }
    fun hit(p: Person) = matches(query, p.name, p.nameEn, p.description, p.country?.let(::countryName))

    Column(Modifier.fillMaxSize()) {
        BackBar("Lernen", { state.back() })
        LazyColumn(contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 40.dp)) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(bottom = 8.dp)) {
                    Kicker("Lernen", C.accent)
                    Text("Persönlichkeiten", style = MaterialTheme.typography.displaySmall)
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Chip("Geschichte", tab == "geschichte") { tab = "geschichte" }
                        Chip("Aktuell im Amt", tab == "aktuell") { tab = "aktuell" }
                    }
                    SearchField(query, { query = it }, if (tab == "aktuell") "Land oder Name" else "Name")
                    Text("Fakten von Wikidata (frei nutzbar) · zum Weiterlesen Britannica, bpb und Wikidata", style = MaterialTheme.typography.labelSmall, color = C.faint)
                }
            }
            if (store.leaders.isEmpty() && store.history.isEmpty()) item {
                EmptyNote(if (store.failed) "Wikidata ist gerade nicht erreichbar." else "Wird von Wikidata geladen …")
            }
            if (tab == "aktuell") {
                val byCountry = store.leaders.filter(::hit).groupBy { it.country ?: "" }.entries.sortedBy { countryName(it.key) }
                for ((iso, list) in byCountry) {
                    item(key = "c-$iso") { Kicker(countryName(iso), C.mute, Modifier.padding(top = 14.dp)) }
                    items(list, key = { "l-$iso-" + it.id }) { p -> PersonRow(p, compact = true) }
                }
            } else {
                for (g in store.groups) {
                    val list = store.history[g.id].orEmpty().filter(::hit)
                    if (list.isEmpty()) continue
                    item(key = "g-" + g.id) { SectionTitle(g.title, Modifier.padding(top = 18.dp)) }
                    items(list, key = { "h-${g.id}-" + it.id }) { p -> PersonRow(p); HorizontalDivider(color = C.line) }
                }
            }
        }
    }
}

/** Kachel in der Kategorienliste */
@Composable
fun PeopleCard(modifier: Modifier, onClick: () -> Unit) {
    val color = Color(0xFF7A5C2E)
    Column(
        modifier.clip(RoundedCornerShape(14.dp)).background(color.copy(alpha = 0.10f)).clickable(onClick = onClick).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(Modifier.size(42.dp).clip(RoundedCornerShape(10.dp)).background(color), contentAlignment = Alignment.Center) {
            Icon(Icons.Outlined.Groups, contentDescription = null, tint = Color.White)
        }
        Text("Persönlichkeiten", style = MaterialTheme.typography.titleSmall)
        Text("Wer regiert, wer Geschichte machte", style = MaterialTheme.typography.labelSmall, color = C.mute, maxLines = 2)
    }
}

/** Personen in den Schlagzeilen einer Meldung (aktuelle Amtsträger und historische Persönlichkeiten) */
@Composable
fun MentionedPeople(titles: List<String>, modifier: Modifier = Modifier) {
    val store = LocalApp.current.people
    LaunchedEffect(Unit) { store.loadIfNeeded() }
    val found = remember(titles, store.leaders, store.history) {
        People.mentioned(titles, store.leaders + store.allHistory).distinctBy { it.id }.take(4)
    }
    if (found.isEmpty()) return
    Column(modifier) {
        SectionTitle("Personen in dieser Meldung")
        for (p in found) {
            p.country?.let { Kicker(countryName(it), C.faint, Modifier.padding(top = 6.dp)) }
            PersonRow(p, compact = true)
        }
    }
}

/** Geburts- und Todestage historischer Persönlichkeiten heute */
@Composable
fun PeopleOnThisDay(modifier: Modifier = Modifier) {
    val store = LocalApp.current.people
    LaunchedEffect(Unit) { store.loadIfNeeded() }
    val today = java.time.LocalDate.now()
    val hits = remember(store.history, today) { People.onThisDay(store.allHistory, today) }
    if (hits.isEmpty()) return
    Column(modifier) {
        for ((p, born) in hits.take(3)) {
            Kicker(if (born) "Geburtstag" else "Todestag", C.amberText, Modifier.padding(top = 6.dp))
            PersonRow(p, compact = true)
        }
    }
}
