import SwiftUI

/// Kurzprofil einer Person: Bild, Name, Amt oder Lebensdaten, Wikidata-Beschreibung und Links zum Weiterlesen
struct PersonRow: View {
    let person: Person
    var compact = false
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(Theme.line.opacity(0.6))
                if let t = person.thumbnail { CachedImage(url: t).clipShape(Circle()) }
                else { Image(systemName: "person.fill").foregroundStyle(Theme.faint) }
            }
            .frame(width: compact ? 38 : 52, height: compact ? 38 : 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(person.name).font(Theme.serif(compact ? 15 : 17, weight: .semibold))
                if let line = person.officeText ?? person.lifeText {
                    Text(line).font(Theme.sans(11.5, weight: .medium)).foregroundStyle(Theme.mute)
                }
                if let d = person.description, !compact { Text(d).font(Theme.sans(12.5)).foregroundStyle(Theme.mute).lineLimit(2) }
                HStack(spacing: 6) {
                    if let u = person.britannicaURL { link("Britannica", u) }
                    if let u = LearningCatalog.shared.lookup.first(where: { $0.name == "bpb" })?.url(for: person.name) { link("bpb", u) }
                    link("Wikidata", person.wikidataURL)
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
    }

    private func link(_ title: String, _ url: URL) -> some View {
        Button(title) { model.read(ReaderTarget(url: url, title: "\(title): \(person.name)", source: title)) }
            .buttonStyle(.plain).font(Theme.sans(11.5, weight: .semibold)).foregroundStyle(Theme.accent)
            .padding(.horizontal, 8).padding(.vertical, 3).background(Theme.accentSoft, in: Capsule())
    }
}

/// Lernen → Persönlichkeiten
struct PeoplePage: View {
    @Environment(AppModel.self) private var model
    @State private var store = PeopleStore.shared
    @AppStorage("peopleMode") private var mode = "aktuell"
    @State private var query = ""

    var body: some View {
        PageScaffold(kicker: "Lernen", title: "Persönlichkeiten") {
            BackButton(title: "Lernen")
            HStack(spacing: 12) {
                Picker("", selection: $mode) {
                    Text("Aktuell im Amt").tag("aktuell")
                    Text("Geschichte").tag("geschichte")
                }
                .pickerStyle(.segmented).fixedSize()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.mute)
                    TextField("Name oder Land suchen", text: $query).textFieldStyle(.plain)
                }
                .padding(8).hairline(8)
            }
            Text("Fakten von Wikidata (frei nutzbar) · zum Weiterlesen Britannica, bpb und Wikidata")
                .font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
            if store.leaders.isEmpty && store.history.isEmpty {
                Text(store.failed ? "Wikidata ist gerade nicht erreichbar." : "Wird von Wikidata geladen …").font(Theme.sans(13)).foregroundStyle(Theme.mute)
            }
            if mode == "aktuell" { current } else { past }
        }
        .task { await store.loadIfNeeded() }
    }

    private func countryName(_ iso: String) -> String {
        Geo.byID[iso]?.name ?? Locale(identifier: "de_AT").localizedString(forRegionCode: iso) ?? iso
    }

    private func matches(_ p: Person) -> Bool {
        let q = query.lowercased()
        return q.isEmpty || p.name.lowercased().contains(q) || p.nameEn.lowercased().contains(q)
            || (p.country.map { countryName($0).lowercased().contains(q) } ?? false)
    }

    @ViewBuilder private var current: some View {
        let byCountry = Dictionary(grouping: store.leaders.filter(matches), by: { $0.country ?? "" })
        let regions: [(String, [String])] = Region.allCases.map { r in (r.title, byCountry.keys.filter { Geo.byID[$0]?.region == r }) }
            + [("Weitere Länder", byCountry.keys.filter { Geo.byID[$0] == nil })]
        ForEach(regions, id: \.0) { title, isos in
            if !isos.isEmpty {
                SectionHeader(title: title, detail: "\(isos.count) Länder")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], alignment: .leading, spacing: 18) {
                    ForEach(isos.sorted { countryName($0) < countryName($1) }, id: \.self) { iso in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(countryName(iso)).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                            ForEach(store.leaders(of: iso).filter(matches)) { PersonRow(person: $0, compact: true) }
                        }
                        .padding(12).hairline(10)
                    }
                }
            }
        }
    }

    @ViewBuilder private var past: some View {
        ForEach(People.file.groups) { g in
            let list = (store.history[g.id] ?? []).filter(matches)
            if !list.isEmpty {
                SectionHeader(title: g.title, detail: "\(list.count)")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], alignment: .leading, spacing: 18) {
                    ForEach(list) { PersonRow(person: $0) }
                }
            }
        }
    }
}

/// Karte auf der Lernseite
struct PeopleCard: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "person.2.fill").font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                .frame(width: 52, height: 52).background(Color(red: 0.55, green: 0.35, blue: 0.7), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text("Persönlichkeiten").font(Theme.serif(17, weight: .semibold))
                Text("Wer heute regiert und wer Geschichte gemacht hat").font(Theme.sans(12)).foregroundStyle(Theme.mute).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(14).hairline(12)
        .contentShape(Rectangle())
    }
}

/// „Personen in dieser Meldung“ (Meldungsseite)
struct MentionedPeople: View {
    let titles: [String]
    @State private var store = PeopleStore.shared

    var body: some View {
        let people = Array(People.mentioned(in: titles, leaders: store.leaders).prefix(4))
        Group {
            if !people.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Personen in dieser Meldung")
                    ForEach(people) { p in
                        VStack(alignment: .leading, spacing: 2) {
                            if let c = p.country { Text(Geo.byID[c]?.name ?? Locale(identifier: "de_AT").localizedString(forRegionCode: c) ?? c).font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.faint).textCase(.uppercase) }
                            PersonRow(person: p, compact: true)
                        }
                    }
                }
            }
        }
        .task { await store.loadIfNeeded() }
    }
}

/// Auf „Heute“ unter „An diesem Tag“: Geburts- und Todestage aus der Liste
struct PeopleOnThisDay: View {
    let date: Date
    @State private var store = PeopleStore.shared

    var body: some View {
        let hits = People.onThisDay(store.allHistory, date: date)
        Group {
            ForEach(hits, id: \.person.id) { h in
                VStack(alignment: .leading, spacing: 4) {
                    Text(h.born ? "Geburtstag" : "Todestag").font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.amber).textCase(.uppercase)
                    PersonRow(person: h.person)
                }
            }
        }
        .task { await store.loadIfNeeded() }
    }
}
