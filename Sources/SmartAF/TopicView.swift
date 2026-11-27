import SwiftUI
import SmartAFCore

struct TopicView: View {
    @Environment(AppModel.self) private var model
    let topic: Topic
    @State private var tab = Tab.discover

    enum Tab: String, CaseIterable { case discover = "Entdecken", videos = "Videos", articles = "Artikel", cards = "Karten", sources = "Quellen" }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(topic.emoji) \(topic.name)").font(.largeTitle.bold())
                Text(topic.blurb).foregroundStyle(.secondary)
                Picker("", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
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
                    case .videos: FeedList(items: model.items(for: topic, videos: true), empty: "Noch keine Videos geladen.")
                    case .articles: FeedList(items: model.items(for: topic, videos: false), empty: "Für dieses Thema gibt es noch keine Artikel-Quelle. Unter „Quellen“ kannst du eine hinzufügen.")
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
            if model.discoveries[topic.id] == nil { await model.discover(topic) }
            await model.loadFeeds(for: topic)
        }
    }
}

struct FeedList: View {
    let items: [FeedItem]
    let empty: String
    var body: some View {
        if items.isEmpty {
            Text(empty).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 100)
        } else {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(items.prefix(40)) { FeedRow(item: $0) }
            }
        }
    }
}

struct FeedRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let item: FeedItem
    @State private var saved = false

    var body: some View {
        let done = model.isDone(item.id)
        HStack(alignment: .top, spacing: 14) {
            if let img = item.imageURL, let url = URL(string: img) {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.1) }
                    .frame(width: item.isVideo ? 160 : 110, height: 90).clipShape(RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.headline).lineLimit(2)
                HStack(spacing: 6) {
                    Text(item.sourceName)
                    if let d = item.published { Text("· \(d.formatted(.relative(presentation: .named)))") }
                }
                .font(.caption).foregroundStyle(.secondary)
                if !item.summary.isEmpty { Text(item.summary).font(.callout).foregroundStyle(.secondary).lineLimit(3) }
                HStack {
                    Button(item.isVideo ? "Ansehen" : "Lesen", systemImage: item.isVideo ? "play.rectangle" : "safari") {
                        if let u = URL(string: item.link) { openURL(u) }
                    }
                    Button(done ? "Gelernt" : "Gelernt ✓", systemImage: done ? "checkmark.circle.fill" : "checkmark.circle") { model.markDone(item.id) }
                        .disabled(done)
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
        .opacity(done ? 0.6 : 1)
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

struct SourcesEditor: View {
    @Environment(AppModel.self) private var model
    let topic: Topic
    @State private var newValue = ""
    @State private var newName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nur von Menschen gemachte, seriöse Quellen. Du kannst eigene hinzufügen: einen YouTube-Kanal (@name) oder einen RSS-Feed (Link).")
                .font(.callout).foregroundStyle(.secondary)
            ForEach(model.sources(for: topic)) { s in
                HStack {
                    Image(systemName: s.kind == .youtube ? "play.rectangle.fill" : "dot.radiowaves.up.forward")
                        .foregroundStyle(s.kind == .youtube ? .red : .orange)
                    VStack(alignment: .leading) {
                        Text(s.name)
                        Text(s.kind == .youtube ? "@\(s.value)" : s.value).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(model.feedItems[s.id].map { "\($0.count) Einträge" } ?? "nicht geladen").font(.caption).foregroundStyle(.secondary)
                    Button(role: .destructive) { model.hideSource(s, in: topic) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                }
                .padding(.vertical, 4)
            }
            Divider()
            HStack {
                TextField("@kanal oder https://…/feed", text: $newValue)
                TextField("Name", text: $newName).frame(width: 160)
                Button("Hinzufügen") {
                    let v = newValue.trimmingCharacters(in: .whitespaces)
                    let isFeed = v.hasPrefix("http")
                    let value = isFeed ? v : v.replacingOccurrences(of: "@", with: "").replacingOccurrences(of: "https://www.youtube.com/", with: "")
                    let name = newName.isEmpty ? (isFeed ? (URL(string: v)?.host ?? v) : value) : newName
                    model.addSource(ContentSource(kind: isFeed ? .feed : .youtube, value: value, name: name), to: topic)
                    newValue = ""; newName = ""
                }
                .disabled(newValue.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}
