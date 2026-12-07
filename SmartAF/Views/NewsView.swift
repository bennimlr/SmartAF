import SwiftUI

struct NewsView: View {
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news

    var body: some View {
        // Die Liste bleibt im Hintergrund bestehen, damit sie nach „Zurück“ an derselben Stelle steht
        let story = model.openStoryID.flatMap { news.story($0) }
        ZStack {
            overview
                .opacity(story == nil ? 1 : 0)
                .allowsHitTesting(story == nil)
                .accessibilityHidden(story != nil)
            if let story { StoryPage(story: story) }
        }
        .onChange(of: news.stories.count) { openForScreenshot() }
        .onAppear { openForScreenshot() }
    }

    private var overview: some View {
        let filter = model.newsFilter
        let top = news.top(filter)
        let topIDs = Set(top.map(\.id))
        let rest = news.filtered(filter).filter { !topIDs.contains($0.id) }
        return PageScaffold(kicker: "Aus seriösen Quellen", title: "News") {
            VStack(alignment: .leading, spacing: 14) {
                StatusLine()
                FilterBar()
            }
            if news.stories.isEmpty {
                if news.phase == .loading {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    SectionPlaceholder(title: "Keine Meldungen", text: "Es konnten keine Feeds geladen werden. Mit ⌘R erneut versuchen.")
                }
            } else {
                let breaking = news.breaking()
                if filter.isEmpty, !breaking.isEmpty { BreakingBanner(stories: breaking) }
                if !top.isEmpty {
                    SectionHeader(title: "Top-Meldungen")
                    TopGrid(stories: top)
                }
                SectionHeader(title: "Weitere Meldungen", detail: "\(rest.count)")
                if rest.isEmpty {
                    Text("Keine weiteren Meldungen für diesen Filter.").font(Theme.sans(13)).foregroundStyle(Theme.mute)
                }
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rest.prefix(250)) { story in
                        Button { model.open(story: story) } label: { StoryRow(story: story) }.buttonStyle(.plain).hideStoryMenu(story)
                        Divider().overlay(Theme.line)
                    }
                }
            }
        }
    }

    /// Für Screenshots: SmartAF -tab news -openTop YES
    /// Nur einmal pro Start öffnen, sonst käme die Meldung nach „Zurück“ beim nächsten Nachladen wieder
    @MainActor private static var openedForScreenshot = false

    private func openForScreenshot() {
        // Für Screenshots: -hideFirst YES blendet die erste Top-Meldung aus
        if UserDefaults.standard.bool(forKey: "hideFirst"), HiddenStories.shared.entries.isEmpty, let s = news.top(NewsFilter()).first {
            HiddenStories.shared.hide(s)
        }
        // Nach dem Nachladen kann die geöffnete Meldung neu gebündelt sein und verschwinden: dann wieder öffnen
        let lost = model.openStoryID.map { news.story($0) == nil } ?? false
        guard UserDefaults.standard.bool(forKey: "openTop"), !Self.openedForScreenshot || lost, model.openStoryID == nil || lost else { return }
        // -openHistory YES: eine Meldung mit Vorgeschichte (für den Verlauf-Screenshot)
        let withHistory = UserDefaults.standard.bool(forKey: "openHistory")
            ? news.top(NewsFilter(), limit: 40).max { StoryArchive.shared.history(for: $0).count < StoryArchive.shared.history(for: $1).count }
            : nil
        if let s = withHistory ?? news.top(NewsFilter()).first(where: { $0.outletIDs.count > 1 }) ?? news.top(NewsFilter()).first {
            Self.openedForScreenshot = true
            model.open(story: s)
        }
    }
}

struct SectionHeader: View {
    let title: String
    var detail: String?
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(Theme.serif(24, weight: .semibold))
            if let detail { Text(detail).font(Theme.sans(13)).foregroundStyle(Theme.faint) }
            Spacer()
        }
        .padding(.top, 6)
        .usageSection(title)
    }
}

/// „412 Meldungen aus 61 Feeds · aktualisiert 14:05“
struct StatusLine: View {
    @Environment(NewsStore.self) private var news
    @State private var hidden = HiddenStories.shared
    @State private var showHidden = false

    var body: some View {
        HStack(spacing: 8) {
            if news.phase == .loading { ProgressView().controlSize(.small) }
            Text(text).font(Theme.sans(12)).foregroundStyle(Theme.mute)
            if !hidden.entries.isEmpty {
                Button("· \(hidden.entries.count) ausgeblendet") { showHidden = true }
                    .buttonStyle(.plain).font(Theme.sans(12)).foregroundStyle(Theme.accent)
                    .help("Ausgeblendete Meldungen anzeigen und wiederherstellen")
            }
            SettingsLink { Text("· Quellen wählen") }
                .buttonStyle(.plain).font(Theme.sans(12)).foregroundStyle(Theme.accent)
                .help("In den Einstellungen festlegen, welche Medien erscheinen (auch Gratis/Premium)")
        }
        .sheet(isPresented: $showHidden) { HiddenStoriesSheet() }
        .onAppear { if UserDefaults.standard.bool(forKey: "showHidden") { showHidden = true } }
    }

    private var text: String {
        var parts = ["\(news.visible.count) Meldungen aus \(news.articleCount) Berichten"]
        if let u = news.updated { parts.append("aktualisiert \(u.hm)") }
        if !news.failedFeeds.isEmpty { parts.append("\(news.failedFeeds.count) Feeds nicht erreichbar") }
        return parts.joined(separator: " · ")
    }
}

// MARK: Filter

struct FilterBar: View {
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 8) {
          ChipGroup(label: "Thema", options: Topic.allCases.filter { $0 != .allgemein }.map { ($0.title, $0) }, selection: $model.newsFilter.topic)
          ChipGroup(label: "Lesezeit", options: ReadingTime.Length.allCases.map { ($0.title, $0) }, selection: $model.newsFilter.length)
          OutletFilter()
          HStack(spacing: 18) {
            ChipGroup(label: "Region", options: Region.allCases.map { ($0.title, $0) }, selection: $model.newsFilter.region)
            Menu {
                Button("Alle Länder") { model.newsFilter.country = nil }
                Divider()
                ForEach(news.availableCountries()) { c in
                    Button(c.name) { model.newsFilter.country = c.id }
                }
            } label: {
                Text(model.newsFilter.country.flatMap { Geo.byID[$0]?.name } ?? "Land")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .font(Theme.sans(12.5, weight: .medium))
            if let p = model.newsFilter.packTitle {
                Text(p).font(Theme.sans(12.5, weight: .semibold)).foregroundStyle(Theme.accent)
                    .padding(.horizontal, 9).padding(.vertical, 4).background(Theme.accentSoft, in: Capsule())
            }
            if !model.newsFilter.isEmpty {
                Button("Zurücksetzen") { model.newsFilter = NewsFilter() }
                    .buttonStyle(.plain).font(Theme.sans(12.5)).foregroundStyle(Theme.accent)
            }
            Spacer()
          }
        }
        // Lesezeiten im Hintergrund messen; beim Lesezeit-Filter auch die weiteren Berichte
        .task(id: "\(model.newsFilter.length?.rawValue ?? "-")-\(news.stories.count)") {
            await ReadingTimeStore.shared.measure(news.readingTimeLinks(model.newsFilter))
        }
    }
}

/// Zeitung: Lieblingsquellen als Chips, alle übrigen Medien im Menü (nach Land, mit Zahl der Meldungen)
struct OutletFilter: View {
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news
    @State private var favorites = FavoriteSources.shared

    var body: some View {
        @Bindable var model = model
        let available = news.availableOutlets()
        HStack(spacing: 18) {
            ChipGroup(label: "Zeitung", options: chips(available).map { ($0.name, $0.id) }, selection: $model.newsFilter.outlet)
            Menu {
                Button("Alle Zeitungen") { model.newsFilter.outlet = nil }
                ForEach(byCountry(available), id: \.0) { country, list in
                    Section(country) {
                        ForEach(list, id: \.outlet.id) { o, n in
                            Button("\(o.name) (\(n))") { model.newsFilter.outlet = o.id }
                        }
                    }
                }
            } label: {
                Text("Weitere")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .font(Theme.sans(12.5, weight: .medium))
            .accessibilityIdentifier("zeitung-menue")
        }
    }

    /// Lieblingsquellen, die gerade Meldungen haben; sonst die fünf häufigsten Medien. Die gewählte Zeitung immer dabei.
    private func chips(_ available: [(outlet: Outlet, count: Int)]) -> [Outlet] {
        let ids = Set(available.map(\.outlet.id))
        var list = favorites.sources.compactMap(\.outletID).filter(ids.contains).compactMap { news.catalog.outlet($0) }
        if list.isEmpty { list = available.prefix(5).map(\.outlet) }
        list = Array(list.prefix(6))
        if let sel = model.newsFilter.outlet, !list.contains(where: { $0.id == sel }), let o = news.catalog.outlet(sel) { list.append(o) }
        return list
    }

    private func byCountry(_ available: [(outlet: Outlet, count: Int)]) -> [(String, [(outlet: Outlet, count: Int)])] {
        let order = ["AT", "DE", "CH", "EU", "INT", "GB", "US", "FR"]
        return Dictionary(grouping: available, by: \.outlet.country)
            .sorted { (order.firstIndex(of: $0.key) ?? 50, $0.key) < (order.firstIndex(of: $1.key) ?? 50, $1.key) }
            .map { key, list in
                let name = key == "INT" ? "International" : key == "EU" ? "Europäische Union" : (Locale(identifier: "de_AT").localizedString(forRegionCode: key) ?? key)
                return (name, list.sorted { $0.outlet.name < $1.outlet.name })
            }
    }
}

struct ChipGroup<V: Hashable>: View {
    let label: String
    let options: [(String, V)]
    @Binding var selection: V?

    var body: some View {
        HStack(spacing: 4) {
            Text(label).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.faint).textCase(.uppercase).frame(width: 58, alignment: .leading)
            ForEach(options, id: \.1) { title, value in
                let on = selection == value
                Button { selection = on ? nil : value } label: {
                    Text(title).font(Theme.sans(12.5, weight: on ? .semibold : .regular)).lineLimit(1).fixedSize()
                        .foregroundStyle(on ? Theme.accent : Theme.fg)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(on ? Theme.accentSoft : .clear, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? .clear : Theme.line))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: Top

struct BreakingBanner: View {
    let stories: [Story]
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Kicker(text: "Eilmeldung", color: Theme.amber).usageSection("Eilmeldung")
            ForEach(stories.prefix(3)) { s in
                Button { model.open(story: s) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(s.first.hm).font(Theme.mono(12)).foregroundStyle(Theme.amber)
                        Text(s.lead.title).font(Theme.serif(17, weight: .semibold)).multilineTextAlignment(.leading)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(Theme.amberSoft.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct TopGrid: View {
    let stories: [Story]
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let hero = stories.first {
                Button { model.open(story: hero) } label: { HeroCard(story: hero) }.buttonStyle(.plain).hideStoryMenu(hero)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], alignment: .leading, spacing: 24) {
                ForEach(stories.dropFirst()) { s in
                    Button { model.open(story: s) } label: { TopCard(story: s) }.buttonStyle(.plain).hideStoryMenu(s)
                }
            }
        }
    }
}

struct StoryImage: View {
    let url: URL?
    var height: CGFloat
    /// Artikelseite, von der bei zu kleinem Feed-Bild ein größeres geholt wird (nur für große Bilder)
    var page: URL? = nil

    var body: some View {
        Rectangle().fill(Theme.line.opacity(0.5))
            .frame(height: height)
            .overlay {
                if let url {
                    // Große Bilder: schärfer dekodieren und bei Bedarf das Bild der Artikelseite nehmen
                    if height >= 250 {
                        CachedImage(url: url, maxPixel: 2400, page: page, minWidth: 1000)
                    } else {
                        CachedImage(url: url)
                    }
                } else {
                    Image(systemName: "newspaper").font(.system(size: 28)).foregroundStyle(Theme.faint)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct Byline: View {
    let story: Story
    @Environment(NewsStore.self) private var news

    var body: some View {
        HStack(spacing: 6) {
            Text(names).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase).lineLimit(1)
            Text("· \(story.latest.hm)").font(Theme.mono(11)).foregroundStyle(Theme.faint)
            if let read = story.articles.lazy.compactMap({ History.shared.entry($0.link) }).first {
                Label(read.done ? "Gelesen" : "Angefangen", systemImage: read.done ? "checkmark.circle.fill" : "circle.lefthalf.filled")
                    .font(Theme.sans(10.5, weight: .medium)).foregroundStyle(read.done ? Theme.good : Theme.mute)
            }
            if story.outletIDs.count > 1 {
                Text("\(story.outletIDs.count) Medien").font(Theme.sans(10.5, weight: .medium)).foregroundStyle(Theme.accent)
                    .padding(.horizontal, 6).padding(.vertical, 1).background(Theme.accentSoft, in: Capsule())
            }
        }
    }

    private var names: String {
        let n = story.outletIDs.map { news.outletName($0) }
        return n.count > 3 ? n.prefix(3).joined(separator: ", ") + " +\(n.count - 3)" : n.joined(separator: ", ")
    }
}

struct HeroCard: View {
    let story: Story
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            StoryImage(url: story.articles.lazy.compactMap(\.imageURL).first, height: 320,
                       page: story.articles.first { $0.imageURL != nil }?.link)
            Byline(story: story)
            Text(story.lead.title).font(Theme.serif(30, weight: .bold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            if !story.lead.summary.isEmpty {
                Text(story.lead.summary).font(Theme.serif(16)).foregroundStyle(Theme.mute).lineLimit(3)
            }
        }
        .contentShape(Rectangle())
    }
}

struct TopCard: View {
    let story: Story
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StoryImage(url: story.articles.lazy.compactMap(\.imageURL).first, height: 170)
            Byline(story: story)
            Text(story.lead.title).font(Theme.serif(19, weight: .semibold)).multilineTextAlignment(.leading).lineLimit(3)
            if !story.lead.summary.isEmpty {
                Text(story.lead.summary).font(Theme.serif(14)).foregroundStyle(Theme.mute).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
    }
}

struct StoryRow: View {
    let story: Story

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) { Byline(story: story); ReadingTimeBadge(url: story.lead.link) }
                Text(story.lead.title).font(Theme.serif(18, weight: .semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if !story.lead.summary.isEmpty {
                    Text(story.lead.summary).font(Theme.serif(14)).foregroundStyle(Theme.mute).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if let img = story.articles.lazy.compactMap(\.imageURL).first {
                StoryImage(url: img, height: 84).frame(width: 128)
            }
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}
