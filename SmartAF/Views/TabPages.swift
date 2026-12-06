import SwiftUI

struct TodayView: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            let hour = Calendar.current.component(.hour, from: context.date)
            PageScaffold(kicker: Greeting.dateLine(context.date), title: Greeting.text(hour: hour)) {
                SectionPlaceholder(title: "Top-Meldungen", text: "Die wichtigsten Meldungen des Tages erscheinen hier.")
                SectionPlaceholder(title: "Thema des Tages", text: "Hintergrund zu einem aktuellen Thema, aus seriösen Quellen.")
                SectionPlaceholder(title: "An diesem Tag", text: "Bedeutende Ereignisse, die an einem 6. Dezember passiert sind.")
            }
        }
    }
}

struct NewsView: View {
    var body: some View {
        PageScaffold(kicker: "Aus seriösen Quellen", title: "News") {
            SectionPlaceholder(title: "Top-Meldungen und Eilmeldungen", text: "Kommt mit den Quellen in den nächsten Schritten.")
            SectionPlaceholder(title: "Weitere Meldungen", text: "Alles Weitere, filterbar nach Land, Region und Thema.")
        }
    }
}

struct LearnView: View {
    var body: some View {
        PageScaffold(kicker: "Jeden Tag etwas Sinnvolles", title: "Lernen") {
            SectionPlaceholder(title: "Themen", text: "Zu jedem Thema gute Videos, Artikel, Podcasts und Dokus.")
            SectionPlaceholder(title: "Lernpakete", text: "Hier fügst du später eigene Pakete ein, zum Beispiel Börse.")
        }
    }
}

struct LibraryView: View {
    var body: some View {
        PageScaffold(kicker: "Deine Sammlung", title: "Bibliothek") {
            SectionPlaceholder(title: "Gespeicherte Artikel", text: "Artikel, die du speicherst, landen hier.")
            SectionPlaceholder(title: "Markierungen und Notizen", text: "Deine Markierungen, Ausschnitte und eigenen Notizen.")
        }
    }
}
