import SwiftUI
import SmartAFCore

struct TopicView: View {
    @Environment(AppModel.self) private var model
    let topic: Topic
    @State private var tab = Tab.discover

    enum Tab: String, CaseIterable {
        case discover = "Entdecken", videos = "Videos", articles = "Artikel", podcasts = "Podcasts", cards = "Karten", sources = "Quellen"
    }

    /// News has no Wikipedia lists and no cards
    var tabs: [Tab] {
        Tab.allCases.filter { t in
            switch t {
            case .discover, .cards: return topic.hasDiscovery
            default: return true
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(topic.emoji) \(topic.name)").font(.largeTitle.bold())
                Text(topic.blurb).foregroundStyle(.secondary)
                Picker("", selection: $tab) {
                    ForEach(tabs, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.top, 10)
            }
            .padding([.horizontal, .top], 28)
            .padding(.bottom, 12)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch tab {
                    case .discover:
                        DiscoveryCard(topic: topic)
                        Text("Die Artikel kommen aus Wikipedias Liste der „Vital Articles“: Themen, die Wikipedia-Autor:innen für wichtig halten – keine Kuriositäten. Schon Gesehenes kommt nicht wieder.")
                            .font(.caption).foregroundStyle(.secondary)
                    case .videos: ItemList(topic: topic, kind: .videos, empty: "Noch keine Videos geladen.")
                    case .articles: ItemList(topic: topic, kind: .articles, empty: "Für dieses Thema gibt es noch keine Artikel-Quelle. Unter „Quellen“ kannst du eine hinzufügen.")
                    case .podcasts: ItemList(topic: topic, kind: .podcasts, empty: "Noch keine Podcasts. Unter „Quellen“ → „Podcast suchen“ kannst du welche hinzufügen.")
                    case .cards: TopicCards(topic: topic)
                    case .sources: SourcesEditor(topic: topic)
                    }
                }
                .padding(28)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(topic.name)
        .task {
            if !topic.hasDiscovery && tab == .discover { tab = .articles }
            if topic.hasDiscovery && model.discoveries[topic.id] == nil { await model.discover(topic) }
            await model.loadFeeds(for: topic)
            model.curateInBackground()
        }
    }
}

/// Videos / articles / podcasts of a topic with the Alle/Gratis/Abo filter, "Nur Lohnendes" and grouped duplicates
struct ItemList: View {
    @Environment(AppModel.self) private var model
    let topic: Topic
    let kind: ItemKind
    let empty: String
    @State private var paid = PaidFilter.all

    var body: some View {
        @Bindable var model = model
        let items = model.items(for: topic, kind: kind, paid: paid, budget: model.settings.timeBudget)
        let hasPaid = kind == .articles && model.sources(for: topic).contains(where: \.paid)
        HStack(spacing: 12) {
            if hasPaid {
                Picker("", selection: $paid) { ForEach(PaidFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 220)
            }
            if model.aiActive {
                Toggle("Nur Lohnendes", isOn: $model.settings.onlyWorthwhile).toggleStyle(.switch).controlSize(.small)
                    .help("Zeitloses und Erklärendes statt kurzlebiger Meldungen")
            }
            Spacer()
            if model.curating { ProgressView().controlSize(.small) }
            TimePicker()
        }
        FeedList(groups: model.groups(items), empty: model.settings.timeBudget == .any ? empty : "Nichts mit bekannter Länge, das in \(model.settings.timeBudget.label) passt.")
            .task(id: "\(topic.id)-\(kind)-\(model.settings.timeBudget.rawValue)") {
                if kind == .videos && model.settings.timeBudget != .any { model.loadDurations(for: model.items(for: topic, kind: .videos)) }
            }
        if model.aiActive && !items.isEmpty { CuratorNote() }
    }
}

/// "Ich habe … Zeit"
struct TimePicker: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        @Bindable var model = model
        Picker("Ich habe", selection: $model.settings.timeBudget) {
            ForEach(TimeBudget.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        .fixedSize()
        .help("Nur zeigen, was in die Zeit passt (Videos, Podcasts, Lesezeit)")
    }
}

struct CuratorNote: View {
    var body: some View {
        Label("sortiert mit Apple Intelligence (auf dem Mac)", systemImage: "apple.intelligence")
            .font(.caption2).foregroundStyle(.tertiary)
    }
}

struct FeedList: View {
    let groups: [ItemGroup]
    let empty: String

    init(groups: [ItemGroup], empty: String) { self.groups = groups; self.empty = empty }
    init(items: [FeedItem], empty: String) { self.groups = items.map { ItemGroup(main: $0, others: []) }; self.empty = empty }

    var body: some View {
        if groups.isEmpty {
            Text(empty).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 100)
        } else {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(groups.prefix(60)) { FeedRow(item: $0.main, alsoAt: $0.alsoAt) }
            }
        }
    }
}

struct FeedRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow
    let item: FeedItem
    var alsoAt: [String] = []
    @State private var saved = false

    var body: some View {
        let done = model.isDone(item.id)
        let learn = model.learnItem(item)
        let opener = LinkOpener(model: model, openWindow: openWindow, openURL: openURL)
        HStack(alignment: .top, spacing: 14) {
            if let img = item.imageURL, let url = URL(string: img) {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.1) }
                    .frame(width: item.isVideo ? 160 : (item.isPodcast ? 90 : 110), height: 90).clipShape(RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(item.title).font(.headline).lineLimit(2)
                    if item.isPaid { AboBadge() }
                }
                HStack(spacing: 6) {
                    Text(item.sourceName)
                    if let d = item.published { Text("· \(d.formatted(.relative(presentation: .named)))") }
                    if let m = model.minutes(item) { Text("· \(m.estimated ? "≈ " : "")\(Self.length(m.minutes * 60))") }
                }
                .font(.caption).foregroundStyle(.secondary)
                if !alsoAt.isEmpty {
                    Text("auch bei: \(alsoAt.joined(separator: ", "))").font(.caption).foregroundStyle(.secondary)
                }
                if !item.summary.isEmpty { Text(item.summary).font(.callout).foregroundStyle(.secondary).lineLimit(3) }
                HStack {
                    if item.isPodcast {
                        let playing = model.player.episode?.id == item.id && model.player.isPlaying
                        Button(playing ? "Pause" : "Abspielen", systemImage: playing ? "pause.fill" : "play.fill") {
                            if model.player.episode?.id == item.id { model.player.toggle() } else { model.player.play(item); model.started(learn) }
                        }
                        Button("Auf Spotify öffnen", systemImage: "music.note") {
                            if let u = Self.spotifySearch(podcast: item.sourceName, episode: item.title) { openURL(u) }
                        }
                    } else {
                        Button(item.isVideo ? "Ansehen" : "Lesen", systemImage: item.isVideo ? "play.rectangle" : "safari") {
                            model.started(learn)
                            if item.isVideo && model.shouldOpenInApp(paid: false) {
                                openWindow(id: "video", value: VideoTarget(link: item.link, title: item.title, chapters: item.chapters ?? []))
                            } else {
                                opener.open(item.link, title: item.title, paid: item.isPaid, doneID: item.id)
                            }
                        }
                        if item.isVideo {
                            Button("Mit Transkript", systemImage: "captions.bubble") {
                                model.started(learn)
                                openWindow(id: "video", value: VideoTarget(link: item.link, title: item.title, chapters: item.chapters ?? []))
                            }
                            .help("Im SmartAF-Player mit Kapiteln und Transkript (falls der Kanal Untertitel hat)")
                        }
                    }
                    ItemActions(item: learn)
                    if model.isConnected {
                        Button(saved ? "In der Inbox" : "Merken", systemImage: saved ? "tray.full.fill" : "tray.and.arrow.down") {
                            Task { saved = await model.saveToInbox(text: item.title, url: item.link, isVideo: item.isVideo) }
                        }
                        .disabled(saved)
                    }
                }
                .controlSize(.small)
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(model.selectedFeed?.id == item.id ? Theme.accent.opacity(0.5) : .clear))
        .contentShape(Rectangle())
        .onTapGesture { model.select(item) }
        .opacity(done ? 0.6 : 1)
    }

    static func length(_ seconds: Int) -> String {
        seconds >= 3600 ? "\(seconds / 3600) h \(seconds / 60 % 60) min" : "\(max(1, seconds / 60)) min"
    }

    /// Spotify has no public feeds, so this opens its search for the podcast and episode
    static func spotifySearch(podcast: String, episode: String) -> URL? {
        let q = "\(podcast) \(episode)".addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#&")))
        return q.flatMap { URL(string: "https://open.spotify.com/search/\($0)") }
    }
}

struct TopicCards: View {
    @Environment(AppModel.self) private var model
    let topic: Topic
    @State private var reviewing = false

    var body: some View {
        let cards = model.cards(for: topic)
        let q = model.queue(categories: topic.cardCategories)
        if reviewing {
            ReviewView(categories: topic.cardCategories, title: "\(topic.emoji) \(topic.name)", onClose: { reviewing = false })
        } else if topic.cardCategories.isEmpty {
            Text("Schicht Habits hat für dieses Thema keine eigene Kategorie. Karten mit eigener Kategorie findest du unter „Alle Karten“.")
                .foregroundStyle(.secondary)
        } else {
            HStack {
                Text("\(cards.count) Karten aus Schicht Habits").font(.headline)
                Spacer()
                Button("\(q.ids.count) wiederholen") { reviewing = true }.buttonStyle(.borderedProminent).disabled(q.ids.isEmpty)
            }
            CardGrid(cards: cards)
        }
    }
}

struct CardGrid: View {
    let cards: [Card]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
            ForEach(cards) { c in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(CardCategories.of(c.category).emoji) \(c.type.icon)")
                        Spacer()
                        Text(c.isNew ? "neu" : "fällig \(c.due)").font(.caption2).foregroundStyle(.secondary)
                    }
                    Text(c.title.isEmpty ? String(c.text.prefix(60)) : c.title).font(.callout.bold()).lineLimit(3)
                    ProgressView(value: c.strength).tint(.green)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }
}

struct AllCardsView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var category: String? = nil

    var body: some View {
        let used = Dictionary(grouping: model.cards, by: \.categoryKey).sorted { $0.value.count > $1.value.count }
        let shown = model.cards.filter { (category == nil || $0.categoryKey == category) &&
            (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || $0.text.localizedCaseInsensitiveContains(search)) }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Alle Karten").font(.largeTitle.bold())
                if !model.isConnected && model.cards.isEmpty {
                    ConnectHint()
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        Button("Alle (\(model.cards.count))") { category = nil }.buttonStyle(.bordered).tint(category == nil ? .accentColor : .secondary)
                        ForEach(used, id: \.key) { key, list in
                            let cat = CardCategories.of(key)
                            Button("\(cat.emoji) \(cat.label) (\(list.count))") { category = key }
                                .buttonStyle(.bordered).tint(category == key ? .accentColor : .secondary)
                        }
                    }
                }
                CardGrid(cards: shown)
            }
            .padding(28)
        }
        .searchable(text: $search, prompt: "Karten durchsuchen")
        .navigationTitle("Alle Karten")
    }
}

struct ConnectHint: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Deine Karten aus Schicht Habits").font(.headline)
            Text("Öffne Schicht Habits → Profil → „SmartAF verbinden“. Der Code wird kopiert – füge ihn hier in den Einstellungen ein.")
                .foregroundStyle(.secondary)
            SettingsLink { Text("Einstellungen öffnen") }
        }
        .padding(16)
        .background(.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Short overview on a topic page; editing happens in one place (Einstellungen → Quellen)
struct SourcesEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    let topic: Topic

    var body: some View {
        let all = model.allSources(for: topic)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(all.filter { model.isEnabled($0) }.count) von \(all.count) Quellen an").font(.headline)
                Spacer()
                Button("In den Einstellungen bearbeiten") { SourcesLink.open(topic: topic.id, openSettings) }
                    .buttonStyle(.borderedProminent)
            }
            Text("Nur von Menschen gemachte, seriöse Quellen. Hinzufügen, Thema ändern, an/aus, Abos und OPML: alles unter Einstellungen → Quellen.")
                .font(.callout).foregroundStyle(.secondary)
            ForEach(all) { s in
                HStack {
                    Image(systemName: Self.icon(s.kind)).foregroundStyle(Self.color(s.kind)).frame(width: 20)
                    Text(s.name).foregroundStyle(model.isEnabled(s) ? .primary : .secondary)
                    if s.paid { AboBadge() }
                    Spacer()
                    if !model.isEnabled(s) { Text("aus").font(.caption).foregroundStyle(.tertiary) }
                    else if let st = model.fetchStatus[s.id], st.error != nil { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).help(st.error ?? "") }
                    else if let n = model.feedItems[s.id]?.count { Text("\(n) Einträge").font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
    }

    static func icon(_ k: ContentSource.Kind) -> String {
        switch k { case .youtube: "play.rectangle.fill"; case .feed: "dot.radiowaves.up.forward"; case .podcast: "mic.fill" }
    }
    static func color(_ k: ContentSource.Kind) -> Color {
        switch k { case .youtube: .red; case .feed: .orange; case .podcast: .purple }
    }
}

/// Opens Einstellungen → Quellen, optionally filtered by a topic
enum SourcesLink {
    @MainActor static func open(topic: String?, _ openSettings: OpenSettingsAction) {
        UserDefaults.standard.set("sources", forKey: "settingsTab")
        UserDefaults.standard.set(topic ?? "", forKey: "sourcesTopicFilter")
        openSettings()
    }
}
