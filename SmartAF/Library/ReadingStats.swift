import SwiftUI

/// Lesestatistik: was du gelesen, angeschaut und gehört hast, nach Medium, Land und politischer Ausrichtung.
/// Zeigt die eigene Blase und schlägt seriöse Medien aus wenig gelesenen Richtungen vor. Reine Zählung.
struct ReadingStats {
    struct OutletCount: Identifiable, Hashable {
        let name: String
        let outlet: Outlet?
        let count: Int
        var id: String { outlet?.id ?? name }
    }

    var total = 0
    var finished = 0
    var byKind: [ReaderTarget.Kind: Int] = [:]
    var outlets: [OutletCount] = []
    var buckets: [LeaningBucket: Int] = [:]
    /// Gelesenes von Nachrichtenmedien ohne Ausrichtungs-Bewertung
    var unrated = 0
    var countries: [(id: String, count: Int)] = []
    /// Durchschnittliche Ausrichtung (-1 links … 1 rechts), nur bewertete Medien
    var averageLeaning: Double?

    var rated: Int { buckets.values.reduce(0, +) }

    /// Medium zu einem Eintrag: über den angezeigten Namen, sonst über die Adresse
    static func outlet(source: String?, url: String, catalog: Catalog) -> Outlet? {
        let all = Array(catalog.outlets.values)
        if let s = source?.lowercased().trimmingCharacters(in: .whitespaces), !s.isEmpty {
            if let o = all.first(where: { $0.name.lowercased() == s }) { return o }
            if let o = all.first(where: { ($0.match ?? []).contains(s) }) { return o }
        }
        guard let host = URL(string: url)?.host()?.lowercased() else { return nil }
        let domain = host.split(separator: ".").suffix(2).first.map(String.init) ?? host
        return all.first { o in
            o.id == domain || (o.match ?? []).contains { $0.replacingOccurrences(of: " ", with: "") == domain }
        } ?? Self.hostAliases[domain].flatMap { catalog.outlet($0) }
    }

    /// Domains, die nicht wie das Medium heißen
    static let hostAliases: [String: String] = [
        "nytimes": "nyt", "washingtonpost": "wapo", "theguardian": "guardian", "bbci": "bbc", "bbc": "bbc",
        "sueddeutsche": "sz", "spiegel": "spiegel", "tagesschau": "tagesschau", "zeit": "zeit", "derstandard": "derstandard",
        "diepresse": "diepresse", "krone": "krone", "apnews": "ap", "wsj": "wsj", "ft": "ft", "economist": "economist",
        "salzburg": "sn", "kleinezeitung": "kleinezeitung", "faz": "faz", "welt": "welt", "dw": "dw", "npr": "npr",
        "bloomberg": "bloomberg", "politico": "politico", "aljazeera": "aljazeera", "lemonde": "lemonde",
        "nzz": "nzz", "srf": "srf", "theatlantic": "theatlantic", "reuters": "reuters", "yahoo": "yahoo",
    ]

    static func compute(entries: [String: History.Entry], catalog: Catalog, since: Date? = nil) -> ReadingStats {
        var s = ReadingStats()
        var perOutlet: [String: (Outlet?, String, Int)] = [:]
        var perCountry: [String: Int] = [:]
        var leaningSum = 0.0
        for (url, e) in entries {
            if let since, e.last < since { continue }
            let kind = ReaderTarget.Kind(rawValue: e.kind) ?? .article
            guard kind != .feed else { continue }
            s.total += 1
            if e.done { s.finished += 1 }
            s.byKind[kind, default: 0] += 1
            let o = outlet(source: e.source, url: url, catalog: catalog)
            let name = o?.name ?? e.source ?? URL(string: url)?.host()?.replacingOccurrences(of: "www.", with: "") ?? "?"
            let key = o?.id ?? name
            perOutlet[key] = (o, name, (perOutlet[key]?.2 ?? 0) + 1)
            if let o {
                perCountry[o.country, default: 0] += 1
                if let l = o.leaning {
                    s.buckets[LeaningBucket(l.value), default: 0] += 1
                    leaningSum += l.value
                } else if o.political == true {
                    s.unrated += 1
                }
            }
        }
        s.outlets = perOutlet.values.map { OutletCount(name: $0.1, outlet: $0.0, count: $0.2) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
        s.countries = perCountry.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }
        if s.rated > 0 { s.averageLeaning = leaningSum / Double(s.rated) }
        return s
    }

    /// Richtungen, die du kaum liest (unter 15 % des Bewerteten), außer den Rändern
    var underrepresented: [LeaningBucket] {
        guard rated >= 3 else { return [] }
        return [LeaningBucket.mitteLinks, .mitte, .mitteRechts].filter { Double(buckets[$0] ?? 0) / Double(rated) < 0.15 }
    }

    /// Seriöse Medien aus wenig gelesenen Richtungen, die du noch nicht liest (keine Boulevard-, keine Rand-Medien)
    func suggestions(catalog: Catalog, limit: Int = 4) -> [Outlet] {
        let read = Set(outlets.compactMap { $0.outlet?.id })
        let wanted = Set(underrepresented)
        return catalog.outlets.values
            .filter { o in
                guard let l = o.leaning, wanted.contains(LeaningBucket(l.value)), !read.contains(o.id) else { return false }
                guard ["quality", "public", "magazine", "agency"].contains(o.type) else { return false }
                return catalog.feeds.contains { $0.outlet == o.id }
            }
            .sorted { ($0.trust ?? 50, $0.name) > ($1.trust ?? 50, $1.name) }
            .prefix(limit).map { $0 }
    }
}

struct ReadingStatsView: View {
    enum Period: String, CaseIterable, Identifiable {
        case week = "7 Tage", month = "30 Tage", all = "Alles"
        var id: String { rawValue }
        var since: Date? {
            switch self {
            case .week: .now.addingTimeInterval(-7 * 86400)
            case .month: .now.addingTimeInterval(-30 * 86400)
            case .all: nil
            }
        }
    }

    @AppStorage("statsPeriod") private var period: Period = .month
    @Environment(NewsStore.self) private var news
    @Environment(AppModel.self) private var model

    var body: some View {
        let stats = ReadingStats.compute(entries: History.shared.entries, catalog: news.catalog, since: period.since)
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Picker("", selection: $period) { ForEach(Period.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).fixedSize()
                if stats.total == 0 {
                    EmptyHint(text: "Noch nichts gelesen in diesem Zeitraum. Alles, was du in SmartAF öffnest, wird hier gezählt (nur auf diesem Mac).")
                } else {
                    totals(stats)
                    bubble(stats)
                    outletBars(stats)
                    if !stats.countries.isEmpty { countryLine(stats) }
                }
                Text("Ausrichtung nach eurotopics (bpb) und AllSides, wie bei den Meldungen. Gezählt wird jede geöffnete Seite, Video und Podcastfolge.")
                    .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
            }
            .frame(maxWidth: Theme.contentWidth, alignment: .leading)
            .padding(.horizontal, 40).padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
    }

    private func totals(_ s: ReadingStats) -> some View {
        HStack(spacing: 14) {
            tile("\(s.total)", "geöffnet")
            tile("\(s.finished)", "fertig")
            tile("\(s.byKind[.article, default: 0] + s.byKind[.pdf, default: 0])", "Artikel & PDFs")
            tile("\(s.byKind[.video, default: 0])", "Videos")
            tile("\(s.byKind[.audio, default: 0])", "Podcastfolgen")
        }
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(Theme.serif(28, weight: .bold))
            Text(label).font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.bar, in: RoundedRectangle(cornerRadius: 10))
    }

    private func bubble(_ s: ReadingStats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Deine Blase", detail: s.rated > 0 ? "\(s.rated) Texte von bewerteten Medien" : nil)
            if s.rated == 0 {
                Text("Noch keine Texte von Medien mit Ausrichtungs-Bewertung gelesen.").font(Theme.sans(13)).foregroundStyle(Theme.mute)
            } else {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(LeaningBucket.allCases) { b in
                        let n = s.buckets[b] ?? 0
                        let share = Double(n) / Double(max(s.rated, 1))
                        VStack(spacing: 6) {
                            Text("\(Int((share * 100).rounded())) %").font(Theme.mono(11)).foregroundStyle(Theme.mute)
                            RoundedRectangle(cornerRadius: 4).fill(leaningColor(bucketValue(b)))
                                .frame(height: max(4, 120 * share))
                            Text(b.title).font(Theme.sans(11.5, weight: .medium))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 170, alignment: .bottom)
                if let avg = s.averageLeaning {
                    Text("Im Schnitt liest du: \(LeaningBucket(avg).title)" + (s.unrated > 0 ? " · \(s.unrated) Texte von Medien ohne Bewertung (z. B. ORF, tagesschau) nicht mitgezählt" : ""))
                        .font(Theme.sans(13)).foregroundStyle(Theme.fg)
                }
                let sugg = s.suggestions(catalog: news.catalog)
                if !sugg.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Wenig gelesen: \(s.underrepresented.map(\.title).joined(separator: ", ")). Seriöse Medien aus dieser Richtung:")
                            .font(Theme.sans(13, weight: .medium))
                        HStack(spacing: 8) {
                            ForEach(sugg) { o in
                                HStack(spacing: 5) {
                                    LeaningDot(value: o.leaning?.value ?? 0)
                                    Text(o.name).font(Theme.sans(12.5, weight: .semibold))
                                    if let t = o.trust { Text("\(t) %").font(Theme.mono(10.5)).foregroundStyle(Theme.mute) }
                                }
                                .padding(.horizontal, 10).padding(.vertical, 5).hairline(14)
                                .help("Ausrichtung: \(o.leaning?.label ?? "")" + (o.trust.map { " · \($0) % vertrauen" } ?? ""))
                            }
                        }
                        Text("In den News kannst du über die Medien-Reiter einer Meldung direkt zu ihrem Bericht wechseln.")
                            .font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
                    }
                    .padding(14).background(Theme.accentSoft.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private func bucketValue(_ b: LeaningBucket) -> Double {
        switch b { case .links: -0.8; case .mitteLinks: -0.33; case .mitte: 0; case .mitteRechts: 0.33; case .rechts: 0.8 }
    }

    private func outletBars(_ s: ReadingStats) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Nach Medium", detail: "\(s.outlets.count)")
            let top = Array(s.outlets.prefix(12))
            let maxCount = top.first?.count ?? 1
            ForEach(top) { o in
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        if let l = o.outlet?.leaning { LeaningDot(value: l.value) } else { Circle().strokeBorder(Theme.line).frame(width: 8, height: 8) }
                        Text(o.name).font(Theme.sans(13)).lineLimit(1)
                    }
                    .frame(width: 210, alignment: .leading)
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: 3).fill(o.outlet?.leaning.map { leaningColor($0.value) } ?? Theme.line)
                            .frame(width: max(4, g.size.width * Double(o.count) / Double(maxCount)))
                    }
                    .frame(height: 12)
                    Text("\(o.count)").font(Theme.mono(12)).foregroundStyle(Theme.mute).frame(width: 34, alignment: .trailing)
                }
            }
        }
    }

    private func countryLine(_ s: ReadingStats) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Herkunft der Medien")
            HStack(spacing: 8) {
                ForEach(s.countries.prefix(8), id: \.id) { c in
                    Text("\(Geo.byID[c.id]?.name ?? c.id) \(c.count)").font(Theme.sans(12.5))
                        .padding(.horizontal, 10).padding(.vertical, 5).hairline(14)
                }
            }
        }
    }
}
