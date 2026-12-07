import SwiftUI
import MapKit

/// Monitor: Weltkarte mit den Meldungen aus den eigenen seriösen Quellen, nach Land.
/// Kreise wachsen mit der Zahl der Meldungen, Ebenen filtern nach Thema, rechts die Lage des gewählten Landes.
/// Alles aus Zählung und festen Listen, keine KI-Zusammenfassungen.
enum Monitor {
    enum Layer: String, CaseIterable, Identifiable {
        case alle, politik, wirtschaft, konflikte, klima, wissenschaft
        var id: String { rawValue }
        var title: String {
            switch self {
            case .alle: "Alle"
            case .politik: "Politik"
            case .wirtschaft: "Wirtschaft"
            case .konflikte: "Konflikte"
            case .klima: "Klima"
            case .wissenschaft: "Wissenschaft"
            }
        }
        var symbol: String {
            switch self {
            case .alle: "circle.grid.3x3"
            case .politik: "building.columns"
            case .wirtschaft: "chart.line.uptrend.xyaxis"
            case .konflikte: "exclamationmark.triangle"
            case .klima: "leaf"
            case .wissenschaft: "atom"
            }
        }
        var color: Color {
            switch self {
            case .alle: Color(red: 0.36, green: 0.62, blue: 1.0)
            case .politik: Color(red: 0.55, green: 0.55, blue: 0.95)
            case .wirtschaft: Color(red: 0.25, green: 0.78, blue: 0.55)
            case .konflikte: Color(red: 0.95, green: 0.35, blue: 0.3)
            case .klima: Color(red: 0.55, green: 0.85, blue: 0.3)
            case .wissenschaft: Color(red: 0.75, green: 0.5, blue: 0.95)
            }
        }
        /// Begriffe aus dem Hintergrund-Wörterbuch, die zu der Ebene gehören
        var concepts: Set<String> {
            switch self {
            case .konflikte: ["Krieg & Sicherheit", "Nahost", "Ukraine & Russland"]
            case .klima: ["Klima", "Energie", "Artenvielfalt"]
            case .wirtschaft: ["Zinsen & Notenbanken", "Inflation", "Börse", "Konjunktur", "Arbeit"]
            case .wissenschaft: ["Forschung", "Raumfahrt", "Künstliche Intelligenz", "Gesundheit"]
            default: []
            }
        }

        func matches(_ s: Story) -> Bool {
            switch self {
            case .alle: return true
            case .politik: return s.topic == .politik
            case .wirtschaft: return s.topic == .wirtschaft || hasConcept(s)
            case .wissenschaft: return s.topic == .wissenschaft || s.topic == .technik || hasConcept(s)
            case .konflikte, .klima: return hasConcept(s)
            }
        }

        private func hasConcept(_ s: Story) -> Bool {
            let text = s.articles.prefix(3).map(\.title).joined(separator: " ")
            return Background.concepts(in: text).contains { concepts.contains($0.label) }
        }
    }

    enum Period: String, CaseIterable, Identifiable {
        case day = "24 Std.", twoDays = "48 Std.", week = "7 Tage"
        var id: String { rawValue }
        var seconds: TimeInterval {
            switch self { case .day: 86400; case .twoDays: 2 * 86400; case .week: 7 * 86400 }
        }
    }

    struct CountryState: Identifiable, Hashable {
        let id: String
        let name: String
        let stories: [Story]
        /// Zahl der Berichte (alle Medien zusammen)
        let reports: Int
        let outlets: Set<String>
    }

    /// Lage je Land: Meldungen der Ebene im Zeitraum, meistberichtete zuerst
    static func states(stories: [Story], info: [String: StoryInfo], layer: Layer, period: Period, now: Date = .now) -> [CountryState] {
        var byCountry: [String: [Story]] = [:]
        for s in stories where now.timeIntervalSince(s.latest) <= period.seconds && layer.matches(s) {
            for c in info[s.id]?.countries ?? [] { byCountry[c, default: []].append(s) }
        }
        return byCountry.compactMap { id, list in
            guard let country = Geo.byID[id] else { return nil }
            let sorted = list.sorted { ($0.outletIDs.count, $0.latest) > ($1.outletIDs.count, $1.latest) }
            return CountryState(id: id, name: country.name, stories: sorted,
                                reports: list.reduce(0) { $0 + $1.articles.count },
                                outlets: Set(list.flatMap(\.outletIDs)))
        }
        .sorted { $0.reports != $1.reports ? $0.reports > $1.reports : $0.name < $1.name }
    }

    /// Länder-Spalten unter der Karte: je Weltgegend die meistberichteten Meldungen der Ebene
    struct Column: Identifiable {
        let id: String
        let title: String
        let stories: [Story]
    }

    static let columnSpecs: [(id: String, title: String, includes: (Country) -> Bool)] = [
        ("usa", "USA & Kanada", { ["US", "CA"].contains($0.id) }),
        ("europa", "Europa", { $0.region == .europa }),
        ("nahost", "Nahost", { $0.region == .nahost }),
        ("asien", "Asien", { $0.region == .asien }),
        ("afrika", "Afrika", { $0.region == .afrika }),
        ("latein", "Lateinamerika", { $0.region == .amerika && !["US", "CA"].contains($0.id) }),
        ("ozeanien", "Ozeanien", { $0.region == .ozeanien }),
    ]

    static func columns(_ states: [CountryState], perColumn: Int = 6) -> [Column] {
        columnSpecs.map { spec in
            var seen = Set<String>()
            let stories = states.filter { Geo.byID[$0.id].map(spec.includes) ?? false }
                .flatMap(\.stories)
                .filter { seen.insert($0.id).inserted }
                .sorted { ($0.outletIDs.count, $0.latest) > ($1.outletIDs.count, $1.latest) }
            return Column(id: spec.id, title: spec.title, stories: Array(stories.prefix(perColumn)))
        }
    }

    /// Quellen-Zähler: wie viele Medien berichten, und wie sehr den erhobenen Medien vertraut wird
    /// (Mittel der Umfragewerte aus outlets.json, z. B. Reuters Institute Digital News Report).
    struct Sources: Equatable {
        let outlets: Int
        /// Durchschnittliches Vertrauen 0–100 über die Medien mit Umfragewert
        let trust: Int?
        /// Wie viele der Medien einen Umfragewert haben
        let rated: Int
    }

    static func sources(_ outletIDs: some Collection<String>, catalog: (String) -> Outlet?) -> Sources {
        let ids = Set(outletIDs)
        let values = ids.compactMap { catalog($0)?.trust }
        let avg = values.isEmpty ? nil : Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
        return Sources(outlets: ids.count, trust: avg, rated: values.count)
    }

    /// Kartenpunkt je Land (Breite, Länge): Landesmitte, bei großen Ländern die Hauptstadt, um die es meist geht
    static let centers: [String: (Double, Double)] = [
        "AT": (47.6, 14.1), "DE": (51.2, 10.4), "CH": (46.8, 8.2), "GB": (53.0, -1.8), "FR": (46.6, 2.4), "IT": (42.8, 12.6),
        "ES": (40.2, -3.6), "PL": (52.1, 19.4), "UA": (49.0, 31.4), "RU": (55.75, 37.6), "HU": (47.2, 19.4), "NL": (52.2, 5.5),
        "BE": (50.6, 4.6), "EU": (50.85, 4.35), "TR": (39.0, 35.2), "IL": (31.4, 35.0), "PS": (31.9, 35.25), "IR": (32.4, 53.7),
        "SY": (35.0, 38.5), "LB": (33.9, 35.9), "SA": (24.0, 45.0), "CN": (39.9, 116.4), "JP": (36.2, 138.3), "IN": (28.6, 77.2),
        "KR": (36.5, 127.8), "PK": (30.4, 69.3), "AF": (33.9, 67.7), "US": (38.9, -77.0), "CA": (45.4, -75.7), "MX": (19.4, -99.1),
        "BR": (-15.8, -47.9), "AR": (-34.6, -58.4), "VE": (7.1, -66.2), "ZA": (-30.6, 22.9), "EG": (26.8, 30.8), "SD": (15.6, 30.2),
        "NG": (9.1, 8.7), "AU": (-33.9, 151.2),
    ]
}

struct MonitorView: View {
    @Environment(NewsStore.self) private var news
    @Environment(AppModel.self) private var model
    @AppStorage("monitorLayer") private var layer: Monitor.Layer = .alle
    @AppStorage("monitorPeriod") private var period: Monitor.Period = .twoDays
    @State private var selected: String?
    @AppStorage("monitorColumns") private var showColumns = true
    @AppStorage("monitorConflicts") private var showConflicts = true
    @State private var selectedConflict: String?
    /// Start: ganze Welt als Globus, Europa in der Mitte. Mit „realistic“ lässt sich die Karte bis zum Globus herauszoomen,
    /// die flache Karte stoppt vorher.
    @State private var camera: MapCameraPosition = Self.worldCamera
    static let worldCamera: MapCameraPosition = .camera(MapCamera(centerCoordinate: .init(latitude: 30, longitude: 20), distance: 26_000_000))

    var body: some View {
        let states = Monitor.states(stories: news.stories, info: news.info, layer: layer, period: period)
        let maxReports = max(states.first?.reports ?? 1, 1)
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                controls(states)
                ZStack(alignment: .bottomLeading) {
                    Map(position: $camera) {
                        ForEach(states) { s in
                            if let c = Monitor.centers[s.id] {
                                Annotation(s.name, coordinate: .init(latitude: c.0, longitude: c.1), anchor: .center) {
                                    bubble(s, max: maxReports)
                                }
                                .annotationTitles(.hidden)
                            }
                        }
                        if showConflicts {
                            ForEach(Conflicts.all) { c in
                                Annotation(c.name, coordinate: .init(latitude: c.lat, longitude: c.lon), anchor: .center) {
                                    Button { selectedConflict = selectedConflict == c.id ? nil : c.id; selected = nil } label: {
                                        ConflictMarker(conflict: c, selected: selectedConflict == c.id)
                                    }
                                    .buttonStyle(.plain)
                                    .help("\(c.name): \(c.status.title) (CFR)")
                                }
                                .annotationTitles(.hidden)
                            }
                        }
                    }
                    .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
                    .environment(\.colorScheme, .dark)
                    legend
                }
                .overlay(alignment: .topTrailing) { regionButtons }
                .overlay(alignment: .topLeading) { mapToggles }
                .clipped()
                if showColumns {
                    Divider().overlay(Theme.line)
                    columns(Monitor.columns(states, perColumn: 4))
                }
            }
            Divider().overlay(Theme.line)
            ScrollViewReader { proxy in
                ScrollView { side(states).padding(22) }
                    .task {
                        // Für Screenshots: zu einem Abschnitt der Seitenleiste springen
                        guard let target = UserDefaults.standard.string(forKey: "scrollTo") else { return }
                        try? await Task.sleep(for: .seconds(4))
                        proxy.scrollTo(target, anchor: .top)
                    }
            }
                .frame(width: 360)
                .background(Theme.bar)
        }
        .task { await PeopleStore.shared.loadIfNeeded() }
        .onAppear {
            if let c = UserDefaults.standard.string(forKey: "monitorCountry") { selected = c }
            if let c = UserDefaults.standard.string(forKey: "monitorConflict") { selectedConflict = c }
        }
    }

    // MARK: Leiste oben

    private func controls(_ states: [Monitor.CountryState]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Kicker(text: "Monitor", color: Theme.accent)
                    Text("Weltlage aus \(news.catalog.outlets.count) Medien").font(Theme.serif(24, weight: .bold))
                }
                Spacer()
                Picker("", selection: $period) { ForEach(Monitor.Period.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).fixedSize()
            }
            HStack(spacing: 6) {
                ForEach(Monitor.Layer.allCases) { l in
                    Button { layer = l } label: {
                        Label(l.title, systemImage: l.symbol).lineLimit(1).fixedSize()
                            .font(Theme.sans(12, weight: layer == l ? .semibold : .regular))
                            .foregroundStyle(layer == l ? .white : Theme.fg)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(layer == l ? l.color : .clear, in: Capsule())
                            .overlay(Capsule().strokeBorder(layer == l ? .clear : Theme.line))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            Text("\(states.count) Länder · \(Set(states.flatMap { $0.stories.map(\.id) }).count) Meldungen · Wirtschaft, Konflikte, Klima und Wissenschaft nach Stichwörtern")
                .font(Theme.mono(11)).foregroundStyle(Theme.mute)
        }
        .padding(.horizontal, 24).padding(.vertical, 14)
    }

    private func bubble(_ s: Monitor.CountryState, max: Int) -> some View {
        let size = 14 + 46 * sqrt(Double(s.reports) / Double(max))
        let on = selected == s.id
        return Button { selected = on ? nil : s.id; selectedConflict = nil } label: {
            ZStack {
                Circle().fill(layer.color.opacity(0.28)).frame(width: size * 1.5, height: size * 1.5).blur(radius: 6)
                Circle().fill(layer.color.opacity(on ? 0.95 : 0.7)).frame(width: size, height: size)
                    .overlay(Circle().strokeBorder(.white.opacity(on ? 0.95 : 0.35), lineWidth: on ? 2.5 : 1))
                Text("\(s.stories.count)").font(.system(size: size > 30 ? 12 : 9.5, weight: .bold, design: .rounded)).foregroundStyle(.white)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(bubbleHelp(s))
    }

    // MARK: Schalter auf der Karte

    private var mapToggles: some View {
        HStack(spacing: 2) {
            mapToggle("Konfliktlage", symbol: "diamond.fill", on: $showConflicts, help: "Konflikte aus dem CFR Global Conflict Tracker auf der Karte zeigen")
            mapToggle("Spalten", symbol: "rectangle.split.3x1", on: $showColumns, help: "Meldungen nach Weltgegend unter der Karte zeigen")
        }
        .padding(3)
        .background(.black.opacity(0.55), in: Capsule())
        .padding(12)
    }

    private func mapToggle(_ title: String, symbol: String, on: Binding<Bool>, help: String) -> some View {
        Button { on.wrappedValue.toggle() } label: {
            Label(title, systemImage: symbol).lineLimit(1).fixedSize()
                .font(Theme.sans(11.5, weight: .medium))
                .foregroundStyle(.white.opacity(on.wrappedValue ? 1 : 0.55))
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(on.wrappedValue ? .white.opacity(0.2) : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func conflictPanel(_ c: Conflict, states: [Monitor.CountryState]) -> some View {
        var seen = Set<String>()
        let stories = states.filter { c.countries.contains($0.id) }.flatMap(\.stories)
            .filter { seen.insert($0.id).inserted }
            .sorted { ($0.outletIDs.count, $0.latest) > ($1.outletIDs.count, $1.latest) }
        let background = Background.matches(title: c.name, countries: c.countries, limit: 3)
        return VStack(alignment: .leading, spacing: 16) {
            BackLink { selectedConflict = nil }
            ConflictCard(conflict: c)
            HStack(spacing: 6) {
                ForEach(c.countries, id: \.self) { id in
                    Button(Geo.byID[id]?.name ?? id) { selected = id; selectedConflict = nil }
                        .buttonStyle(.plain).font(Theme.sans(12, weight: .medium))
                        .padding(.horizontal, 9).padding(.vertical, 4).hairline(12)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Kicker(text: "Aktuelle Meldungen", color: layer.color)
                if stories.isEmpty { Text("Keine Meldungen in dieser Ebene und diesem Zeitraum.").font(Theme.sans(12.5)).foregroundStyle(Theme.mute) }
                ForEach(stories.prefix(6)) { st in
                    Button { model.open(story: st) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(st.lead.title).font(Theme.serif(14.5)).multilineTextAlignment(.leading).lineLimit(3)
                            SourceBadge(sources: Monitor.sources(st.outletIDs, catalog: news.catalog.outlet))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if !background.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker(text: "Hintergrund", color: Theme.amber)
                    ForEach(background) { m in
                        Button { model.read(m.resource.target) } label: {
                            Label("\(m.resource.title) · \(m.resource.source)", systemImage: m.resource.kind.symbol)
                                .font(Theme.sans(12.5)).multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Länder-Spalten

    private func columns(_ cols: [Monitor.Column]) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(cols) { c in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(c.title).font(Theme.sans(12, weight: .semibold)).textCase(.uppercase).foregroundStyle(layer.color)
                            Spacer()
                            Text("\(c.stories.count)").font(Theme.mono(10.5)).foregroundStyle(Theme.faint)
                        }
                        if c.stories.isEmpty {
                            Text("Keine Meldungen").font(Theme.sans(12)).foregroundStyle(Theme.faint)
                        }
                        ForEach(c.stories) { st in
                            Button { model.open(story: st) } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(st.lead.title).font(Theme.serif(13.5)).lineLimit(3).multilineTextAlignment(.leading)
                                    SourceBadge(sources: Monitor.sources(st.outletIDs, catalog: news.catalog.outlet))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .frame(width: 270, alignment: .topLeading)
                    .overlay(alignment: .trailing) { Rectangle().fill(Theme.line).frame(width: 1) }
                }
            }
        }
        .frame(height: 230)
        .clipped()
        .background(Theme.bg)
    }

    private func bubbleHelp(_ s: Monitor.CountryState) -> String {
        let src = Monitor.sources(s.outlets, catalog: news.catalog.outlet)
        return "\(s.name): \(s.stories.count) Meldungen, \(s.reports) Berichte aus \(src.outlets) Medien"
            + (src.trust.map { " · Ø \($0) % Vertrauen" } ?? "")
    }

    /// Schnell zu einer Weltregion springen (die Karte lässt sich auch ziehen und zoomen)
    private static let regions: [(String, Double, Double, Double, Double)] = [
        ("Überblick", 28, 22, 115, 215), ("Europa", 51, 14, 30, 50), ("Nahost", 30, 42, 26, 40),
        ("Amerika", 15, -80, 110, 120), ("Asien", 30, 100, 60, 90), ("Afrika", 3, 20, 75, 70), ("Ozeanien", -28, 145, 45, 70),
    ]

    private var regionButtons: some View {
        HStack(spacing: 2) {
            ForEach(Self.regions, id: \.0) { r in
                Button(r.0) {
                    withAnimation(.easeInOut(duration: 0.6)) {
                        camera = r.0 == "Überblick" ? Self.worldCamera : .region(MKCoordinateRegion(center: .init(latitude: r.1, longitude: r.2), span: .init(latitudeDelta: r.3, longitudeDelta: r.4)))
                    }
                }
                .buttonStyle(.plain).font(Theme.sans(11.5, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 8).padding(.vertical, 5).contentShape(Rectangle())
            }
        }
        .padding(3)
        .background(.black.opacity(0.55), in: Capsule())
        .padding(12)
    }

    private var legend: some View {
        HStack(spacing: 8) {
            Circle().fill(layer.color).frame(width: 9, height: 9)
            Text("Kreisgröße = Zahl der Berichte · Zahl = Meldungen · Klick zeigt die Lage").font(Theme.sans(11)).foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.black.opacity(0.55), in: Capsule())
        .padding(14)
    }

    // MARK: Seitenleiste

    @ViewBuilder private func side(_ states: [Monitor.CountryState]) -> some View {
        if let id = selectedConflict, let c = Conflicts.all.first(where: { $0.id == id }) {
            conflictPanel(c, states: states)
        } else if let id = selected, let s = states.first(where: { $0.id == id }) {
            countryPanel(s)
        } else if let id = selected, let c = Geo.byID[id] {
            VStack(alignment: .leading, spacing: 10) {
                BackLink { selected = nil }
                Text(c.name).font(Theme.serif(24, weight: .bold))
                Text("Keine Meldungen in dieser Ebene und diesem Zeitraum.").font(Theme.sans(13)).foregroundStyle(Theme.mute)
                ForEach(Conflicts.touching(id)) { ConflictCard(conflict: $0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            overview(states)
        }
    }

    private func overview(_ states: [Monitor.CountryState]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            MarketSection().padding(.bottom, 10)
            EconCalendarSection().padding(.bottom, 10).id("wirtschaft")
            ElectionsSection { selected = $0 }.padding(.bottom, 10)
            Kicker(text: "Meistberichtet", color: layer.color)
            if states.isEmpty {
                Text(news.phase == .loading ? "Meldungen werden geladen …" : "Keine Meldungen in dieser Ebene.").font(Theme.sans(13)).foregroundStyle(Theme.mute)
            }
            let maxR = max(states.first?.reports ?? 1, 1)
            ForEach(states.prefix(15)) { s in
                Button { selected = s.id } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(s.name).font(Theme.sans(13.5, weight: .semibold))
                            Spacer()
                            Text("\(s.stories.count) Meldungen").font(Theme.mono(11)).foregroundStyle(Theme.mute)
                        }
                        GeometryReader { g in
                            Capsule().fill(layer.color.opacity(0.75)).frame(width: max(4, g.size.width * Double(s.reports) / Double(maxR)), height: 5)
                        }
                        .frame(height: 5)
                        if let top = s.stories.first {
                            Text(top.lead.title).font(Theme.serif(13.5)).foregroundStyle(Theme.mute).lineLimit(2).multilineTextAlignment(.leading)
                            SourceBadge(sources: Monitor.sources(top.outletIDs, catalog: news.catalog.outlet))
                        }
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func countryPanel(_ s: Monitor.CountryState) -> some View {
        let outlets = s.outlets.compactMap { news.catalog.outlet($0) }
        let background = Background.matches(title: s.name, countries: [s.id], limit: 3)
        return VStack(alignment: .leading, spacing: 18) {
            BackLink { selected = nil }
            VStack(alignment: .leading, spacing: 4) {
                Text(s.name).font(Theme.serif(26, weight: .bold))
                Text("\(s.stories.count) Meldungen · \(s.reports) Berichte").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                SourceBadge(sources: Monitor.sources(s.outlets, catalog: news.catalog.outlet))
            }
            CountryFactsCard(iso2: s.id, name: s.name)
            if let e = Elections.next(for: s.id) {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker(text: "Nächste Wahl")
                    ElectionRow(election: e, showCountry: false)
                }
            }
            let leaders = PeopleStore.shared.leaders(of: s.id)
            if !leaders.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker(text: "Staatsspitze")
                    ForEach(leaders) { PersonRow(person: $0, compact: true) }
                }
            }
            let conflicts = Conflicts.touching(s.id)
            if !conflicts.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker(text: "Konfliktlage", color: Conflict.Status.worsening.color)
                    ForEach(conflicts) { ConflictCard(conflict: $0) }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Kicker(text: "Wer berichtet")
                LeaningScale(outlets: outlets, highlight: "")
            }
            VStack(alignment: .leading, spacing: 10) {
                Kicker(text: "Meldungen", color: layer.color)
                ForEach(s.stories.prefix(8)) { st in
                    Button { model.open(story: st) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(news.outletName(st.lead.outletID)).font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                                Text(st.latest.dayHM).font(Theme.mono(10.5)).foregroundStyle(Theme.faint)
                            }
                            Text(st.lead.title).font(Theme.serif(15)).multilineTextAlignment(.leading).lineLimit(3)
                            SourceBadge(sources: Monitor.sources(st.outletIDs, catalog: news.catalog.outlet))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Kicker(text: "Hintergrund", color: Theme.amber)
                ForEach(background) { m in
                    Button { model.read(m.resource.target) } label: {
                        Label("\(m.resource.title) · \(m.resource.source)", systemImage: m.resource.kind.symbol)
                            .font(Theme.sans(12.5)).multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: 6) {
                    ForEach(LearningCatalog.shared.lookup, id: \.self) { l in
                        if let u = l.url(for: s.name) {
                            Button("\(l.name): \(s.name)") { model.read(ReaderTarget(url: u, title: "\(l.name): \(s.name)", source: l.name)) }
                                .buttonStyle(.plain).font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.accent)
                                .padding(.horizontal, 9).padding(.vertical, 4).background(Theme.accentSoft, in: Capsule())
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BackLink: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) { Label("Alle Länder", systemImage: "chevron.left").font(Theme.sans(12.5)).foregroundStyle(Theme.mute) }
            .buttonStyle(.plain)
    }
}

/// „5 Medien · Ø 68 % Vertrauen“ mit kleinem Balken. Vertrauen = Mittel der Umfragewerte der Medien, die erhoben wurden.
struct SourceBadge: View {
    let sources: Monitor.Sources

    var body: some View {
        HStack(spacing: 8) {
            Label("\(sources.outlets) \(sources.outlets == 1 ? "Medium" : "Medien")", systemImage: "newspaper")
                .font(Theme.sans(11, weight: .medium)).foregroundStyle(Theme.mute)
            if let t = sources.trust {
                HStack(spacing: 5) {
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.line).frame(width: 40, height: 4)
                        Capsule().fill(Self.color(t)).frame(width: 40 * Double(t) / 100, height: 4)
                    }
                    Text("Ø \(t) % Vertrauen").font(Theme.mono(10.5)).foregroundStyle(Theme.mute)
                }
                .help("Durchschnitt der Umfragewerte (\(sources.rated) von \(sources.outlets) Medien erhoben, z. B. Reuters Institute Digital News Report)")
            }
        }
    }

    static func color(_ t: Int) -> Color {
        t >= 60 ? Color(red: 0.2, green: 0.62, blue: 0.4) : t >= 45 ? Color(red: 0.85, green: 0.62, blue: 0.2) : Color(red: 0.85, green: 0.33, blue: 0.28)
    }
}
