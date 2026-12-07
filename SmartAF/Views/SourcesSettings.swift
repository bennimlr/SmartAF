import SwiftUI

/// Quellenauswahl: welche Medien in den News erscheinen, und ob Premium-Medien (Bezahlschranke) dabei sind.
struct SourcesSettingsSection: View {
    @Environment(NewsStore.self) private var news
    @State private var settings = SourceSettings.shared

    private var outlets: [Outlet] { SourceSettings.outletsWithFeeds(news.catalog) }
    private var byCountry: [(String, [Outlet])] {
        Dictionary(grouping: outlets, by: \.country).sorted { order($0.key) < order($1.key) }.map { ($0.key, $0.value) }
    }

    var body: some View {
        Section {
            Picker("Zugang", selection: Binding(get: { settings.accessFilter }, set: { settings.accessFilter = $0; changed() })) {
                ForEach(SourceSettings.AccessFilter.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Text("Gratis: frei lesbar. Teils Abo: einzelne Artikel nur mit Abo (Plus, Z+, Premium). Premium: die meisten Artikel hinter Bezahlschranke. Stand Dezember 2026.")
                .font(.caption).foregroundStyle(.secondary)
            LabeledContent("Angezeigt", value: "\(outlets.filter { settings.shows($0.id, catalog: news.catalog) }.count) von \(outlets.count) Medien")
            HStack {
                Button("Alle einschalten") { settings.setAll(outlets.map(\.id), on: true); changed() }
                Button("Alle ausschalten") { settings.setAll(outlets.map(\.id), on: false); changed() }
            }
        } header: {
            Text("Quellen")
        }
        ForEach(byCountry, id: \.0) { country, list in
            Section(countryName(country)) {
                ForEach(list) { o in row(o) }
            }
        }
    }

    private func row(_ o: Outlet) -> some View {
        let blocked = o.accessLevel > settings.accessFilter.maxLevel
        return Toggle(isOn: Binding(get: { settings.isOn(o.id) }, set: { settings.set(o.id, on: $0); changed() })) {
            HStack(spacing: 8) {
                Text(o.name).foregroundStyle(blocked ? .secondary : .primary)
                Text(o.accessLevel.label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(o.accessLevel == .frei ? Color.green : o.accessLevel == .abo ? Color.orange : Color.secondary)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .overlay(Capsule().strokeBorder(.quaternary))
                if blocked { Text("durch Zugangsfilter ausgeblendet").font(.caption2).foregroundStyle(.tertiary) }
            }
        }
        .accessibilityIdentifier("quelle-\(o.id)")
    }

    private func changed() { Task { await news.sourcesChanged() } }

    private func order(_ c: String) -> Int { ["AT", "DE", "CH", "EU", "INT", "GB", "US", "FR"].firstIndex(of: c) ?? 50 }

    private func countryName(_ c: String) -> String {
        switch c {
        case "INT": "International"
        case "EU": "Europäische Union"
        default: Locale(identifier: "de_AT").localizedString(forRegionCode: c) ?? c
        }
    }
}

/// Eigenes Fenster-Formular, auch für Screenshots (-sourcesSheet YES)
struct SourcesSettingsForm: View {
    var body: some View {
        Form { SourcesSettingsSection() }
            .formStyle(.grouped)
    }
}
