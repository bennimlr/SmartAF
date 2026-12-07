import SwiftUI

/// Eine Meldung: Zeitung umschalten, Einordnung (Ausrichtung, Vertrauen) und andere Perspektiven.
struct StoryPage: View {
    let story: Story
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news

    private var current: Article {
        story.articles.first { $0.id == model.selectedArticleID } ?? story.lead
    }

    var body: some View {
        HStack(spacing: 0) {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    BackButton(title: "Zurück")
                    OutletSwitcher(story: story)
                    article
                    BackgroundSection(story: story)
                    FactCheckSection(keywords: listenKeywords).id("faktenchecks")
                    ListenSection(keywords: listenKeywords, preferRecent: true).id("anhoeren")
                    DocsSection(term: Docs.term(title: story.lead.title, countries: news.info[story.id]?.countries ?? [])).id("dokus")
                    ChartsSection(charts: ExplainerCharts.charts(title: story.lead.title, text: story.lead.summary),
                                  countries: news.info[story.id]?.countries ?? []).id("zahlen")
                    MentionedPeople(titles: story.articles.prefix(8).map(\.title))
                    StoryHistorySection(story: story).id("verlauf")
                    if story.articles.count > 1 {
                        SectionHeader(title: "Alle Berichte", detail: "\(story.articles.count)")
                        ForEach(story.articles) { a in ReportRow(article: a, selected: a.id == current.id) }
                    }
                }
                .frame(maxWidth: Theme.readingWidth + 80, alignment: .leading)
                .padding(.horizontal, 40).padding(.vertical, 28)
                .frame(maxWidth: .infinity)
            }
            // Für Screenshots: -scrollTo verlauf
            .task {
                guard let target = UserDefaults.standard.string(forKey: "scrollTo") else { return }
                // mehrmals, weil Abschnitte darüber (Hintergrund, Anhören) nachladen und die Position verschieben
                for wait in [1.5, 4.0, 8.0] {
                    try? await Task.sleep(for: .seconds(wait))
                    proxy.scrollTo(target, anchor: .top)
                }
            }
            }
            Divider().overlay(Theme.line)
            ScrollView { SidePanel(story: story, current: current).padding(22) }
                .frame(width: 330)
                .background(Theme.bar)
        }
    }

    private var listenKeywords: [Listening.Keyword] {
        let others = story.articles.dropFirst().prefix(3).map(\.title).joined(separator: " ")
        return Listening.keywords(title: story.lead.title, summary: story.lead.summary + " " + others,
                                  countries: news.info[story.id]?.countries ?? [])
    }

    private var article: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(news.catalog.outlet(current.outletID)?.name ?? "").font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                Text(current.published.dayHM).font(Theme.mono(11.5)).foregroundStyle(Theme.faint)
                Text(story.topic.title).font(Theme.sans(11)).foregroundStyle(Theme.faint)
            }
            Text(current.title).font(Theme.serif(32, weight: .bold)).fixedSize(horizontal: false, vertical: true)
            if let img = current.imageURL { StoryImage(url: img, height: 300, page: current.link) }
            if !current.summary.isEmpty {
                Text(current.summary).font(Theme.serif(18)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button { model.read(ReaderTarget(url: current.link, title: current.title, source: news.catalog.outlet(current.outletID)?.name)) } label: { Label("Artikel lesen", systemImage: "book") }
                    .buttonStyle(.borderedProminent).tint(Theme.accent).controlSize(.large)
                SaveButton(target: ReaderTarget(url: current.link, title: current.title, source: news.catalog.outlet(current.outletID)?.name))
                if news.catalog.feeds.first(where: { $0.id == current.feedID })?.paid == true {
                    Text("Abo").font(Theme.sans(11, weight: .medium)).foregroundStyle(Theme.mute)
                        .padding(.horizontal, 6).padding(.vertical, 2).hairline(5)
                }
            }
        }
    }
}

/// Hintergrund zur Meldung: ausgewählte Lernquellen aus dem Katalog und Nachschlagewerke. Kein erzeugter Text.
struct BackgroundSection: View {
    let story: Story
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news

    var body: some View {
        let countries = news.info[story.id]?.countries ?? []
        let matches = Background.matches(for: story, countries: countries)
        let term = Background.lookupTerm(title: story.lead.title, countries: countries)
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Hintergrund", detail: matches.isEmpty ? nil : "\(matches.count) Lernquellen")
            if matches.isEmpty {
                Text("Keine passende Lernquelle im Katalog. Nachschlagen hilft:").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
            } else {
                ForEach(matches) { m in
                    VStack(alignment: .leading, spacing: 0) {
                        Text("passt zu: \(m.reason)").font(Theme.sans(10.5, weight: .medium)).foregroundStyle(Theme.amber)
                        ResourceRow(resource: m.resource, showCategory: true)
                    }
                    Divider().overlay(Theme.line)
                }
            }
            HStack(spacing: 8) {
                Text("Nachschlagen:").font(Theme.sans(12.5, weight: .medium)).foregroundStyle(Theme.mute)
                ForEach(LearningCatalog.shared.lookup, id: \.self) { l in
                    if let u = l.url(for: term) {
                        Button("\(l.name): „\(term)“") { model.read(ReaderTarget(url: u, title: "\(l.name): \(term)", source: l.name)) }
                            .buttonStyle(.plain).font(Theme.sans(12.5, weight: .semibold)).foregroundStyle(Theme.accent)
                            .padding(.horizontal, 10).padding(.vertical, 5).background(Theme.accentSoft, in: Capsule())
                    }
                }
            }
            Text("Ausgewählt aus dem kuratierten Lernkatalog anhand von Stichwörtern, Ländern und Rubrik.")
                .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
        }
    }
}

/// Reiter für jede Zeitung, die über die Meldung berichtet.
struct OutletSwitcher: View {
    let story: Story
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news

    var body: some View {
        if story.articles.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(firstPerOutlet) { a in
                        let on = (model.selectedArticleID ?? story.lead.id) == a.id
                        Button { model.selectedArticleID = a.id } label: {
                            HStack(spacing: 5) {
                                if let l = news.catalog.outlet(a.outletID)?.leaning { LeaningDot(value: l.value) }
                                Text(news.catalog.outlet(a.outletID)?.name ?? a.outletID)
                                if History.shared.entry(a.link)?.done == true { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.good) }
                            }
                            .font(Theme.sans(12.5, weight: on ? .semibold : .regular))
                            .foregroundStyle(on ? Theme.accent : Theme.fg)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(on ? Theme.accentSoft : .clear, in: Capsule())
                            .overlay(Capsule().strokeBorder(on ? .clear : Theme.line))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .help("Zwischen den Berichten der Zeitungen umschalten")
        }
    }

    private var firstPerOutlet: [Article] {
        var seen = Set<String>()
        return story.articles.filter { seen.insert($0.outletID).inserted }
    }
}

struct ReportRow: View {
    let article: Article
    let selected: Bool
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news

    var body: some View {
        Button { model.selectedArticleID = article.id } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(news.catalog.outlet(article.outletID)?.name ?? "").font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                Text(article.title).font(Theme.serif(16, weight: selected ? .bold : .regular)).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8).padding(.horizontal, 10)
            .background(selected ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Seitenleiste

struct SidePanel: View {
    let story: Story
    let current: Article
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if let outlet = news.catalog.outlet(current.outletID) {
                VStack(alignment: .leading, spacing: 10) {
                    Kicker(text: "Einordnung").usageSection("Einordnung")
                    HStack(alignment: .firstTextBaseline) {
                        Text(outlet.name).font(Theme.serif(20, weight: .semibold))
                        Spacer()
                        if let s = FavoriteSources.source(for: current.link, name: outlet.name, outlet: outlet) { FavoriteSourceButton(source: s) }
                    }
                    LeaningScale(outlets: story.outletIDs.compactMap { news.catalog.outlet($0) }, highlight: outlet.id)
                    TrustLine(outlet: outlet)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                Kicker(text: "Andere Perspektiven", color: Theme.amber).usageSection("Andere Perspektiven")
                let groups = Desk.perspectives(for: story, in: news.stories, catalog: news.catalog)
                ForEach(LeaningBucket.allCases) { b in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) { LeaningDot(value: b == .links ? -0.8 : b == .mitteLinks ? -0.33 : b == .mitte ? 0 : b == .mitteRechts ? 0.33 : 0.8); Text(b.title).font(Theme.sans(12, weight: .semibold)) }
                        if let list = groups[b], !list.isEmpty {
                            ForEach(list.prefix(3)) { a in
                                Button { openPerspective(a) } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(news.catalog.outlet(a.outletID)?.name ?? "").font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                                        Text(a.title).font(Theme.serif(14)).multilineTextAlignment(.leading).lineLimit(3)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        } else {
                            Text("Kein Bericht gefunden").font(Theme.sans(12)).foregroundStyle(Theme.faint)
                        }
                    }
                }
            }
            Text("Ausrichtung: eurotopics (bpb) und AllSides. Vertrauen: Reuters Digital News Report 2026. Belege in den Quelleninfos.")
                .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func openPerspective(_ a: Article) {
        if story.articles.contains(where: { $0.id == a.id }) {
            model.selectedArticleID = a.id
        } else if let s = news.stories.first(where: { $0.articles.contains { $0.id == a.id } }) {
            model.open(storyID: s.id, articleID: a.id)
        }
    }
}

/// Farbe je Ausrichtung: blau-violett (links) über grau (Mitte) zu ocker (rechts). Bewusst ohne Parteifarben.
func leaningColor(_ v: Double) -> Color {
    switch LeaningBucket(v) {
    case .links: Color(red: 0.36, green: 0.33, blue: 0.75)
    case .mitteLinks: Color(red: 0.55, green: 0.55, blue: 0.82)
    case .mitte: Color(white: 0.6)
    case .mitteRechts: Color(red: 0.85, green: 0.66, blue: 0.38)
    case .rechts: Color(red: 0.72, green: 0.47, blue: 0.15)
    }
}

struct LeaningDot: View {
    let value: Double
    var body: some View { Circle().fill(leaningColor(value)).frame(width: 8, height: 8) }
}

/// Skala von links bis rechts mit einem Punkt je berichtendem Medium.
struct LeaningScale: View {
    let outlets: [Outlet]
    let highlight: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [leaningColor(-0.8), leaningColor(0), leaningColor(0.8)], startPoint: .leading, endPoint: .trailing).opacity(0.35))
                        .frame(height: 6).offset(y: 0)
                    ForEach(outlets.filter { $0.leaning != nil }) { o in
                        let x = (o.leaning!.value + 1) / 2 * w
                        Circle().fill(leaningColor(o.leaning!.value))
                            .overlay(Circle().strokeBorder(Theme.fg, lineWidth: o.id == highlight ? 2 : 0))
                            .frame(width: o.id == highlight ? 14 : 10, height: o.id == highlight ? 14 : 10)
                            .position(x: min(max(x, 7), w - 7), y: 3)
                            .help("\(o.name): \(LeaningBucket(o.leaning!.value).title)")
                    }
                }
            }
            .frame(height: 14)
            HStack { Text("links"); Spacer(); Text("Mitte"); Spacer(); Text("rechts") }
                .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
            if let o = outlets.first(where: { $0.id == highlight }) {
                Text(o.leaning.map { "Ausrichtung: \(LeaningBucket($0.value).title) (\($0.label))" } ?? "Ausrichtung: keine Bewertung vorhanden")
                    .font(Theme.sans(12)).foregroundStyle(Theme.mute)
            }
        }
    }
}

struct TrustLine: View {
    let outlet: Outlet
    @Environment(NewsStore.self) private var news

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let t = outlet.trust {
                HStack(spacing: 8) {
                    ProgressView(value: Double(t), total: 100).tint(t >= 55 ? Theme.good : t >= 40 ? Theme.amber : .red).frame(width: 120)
                    Text("\(t) % vertrauen").font(Theme.sans(12, weight: .medium))
                }
                if let b = outlet.survey.flatMap({ news.catalog.basis[$0.basis] }), let url = URL(string: b.url) {
                    Link(b.label, destination: url).font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
                }
            } else {
                Text("Vertrauen: nicht erhoben").font(Theme.sans(12)).foregroundStyle(Theme.mute)
            }
            if let r = outlet.reprimands {
                Text("Presserat-Rügen \(String(r.year)): \(r.count)").font(Theme.sans(12)).foregroundStyle(Theme.mute)
            }
        }
    }
}
