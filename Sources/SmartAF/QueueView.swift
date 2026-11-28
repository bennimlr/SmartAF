import SwiftUI
import SmartAFCore

/// Inbox / News: a calm queue sorted by signal, rows as in the mockup
struct QueuePage: View {
    enum Kind { case inbox, news }
    @Environment(AppModel.self) private var model
    let kind: Kind

    var body: some View {
        let all = kind == .inbox ? model.inboxItems() : model.newsItems()
        let shown = model.bySignal(all.filter { model.passesQuickFilters($0) && model.fits($0, model.settings.timeBudget) })
        let groups = model.groups(shown)
        let minutes = groups.compactMap { model.minutes($0.main)?.minutes }.reduce(0, +)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(kind == .inbox ? "Inbox" : "News").font(Theme.serif(26, weight: .semibold))
                        Text("\(groups.count) von \(all.count) passen zum Filter · zusammen \(Self.duration(minutes))")
                            .font(Theme.sans(12.5)).foregroundStyle(Theme.mute).lineLimit(1)
                    }
                    Spacer()
                    Text("Sortiert nach Signal").font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
                }
                .padding(.bottom, 14)

                if groups.isEmpty {
                    Text(all.isEmpty ? (kind == .inbox ? "Alles gesichtet. Neues kommt von deinen Quellen." : "Keine aktuellen News.") : "Nichts passt zum Filter.")
                        .font(Theme.serif(15)).foregroundStyle(Theme.mute).frame(maxWidth: .infinity, minHeight: 160)
                }
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(groups.prefix(80)) { g in
                        QueueRow(item: g.main, alsoAt: g.alsoAt, showExpiry: kind == .news)
                    }
                }
                if model.aiActive && !groups.isEmpty { CuratorNote().padding(.top, 10) }
            }
            .padding(.horizontal, 32).padding(.vertical, 18)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}

extension QueuePage {
    static func duration(_ minutes: Int) -> String {
        minutes >= 120 ? "\(minutes / 60) Std" : "\(minutes) Min"
    }
}

/// Source chip (30 px): "YT", "W", "BBC" …
struct SourceChip: View {
    let text: String
    var body: some View {
        Text(text).font(Theme.sans(text.count > 2 ? 8.5 : 10.5, weight: .bold)).foregroundStyle(Theme.mute)
            .frame(width: 30, height: 30)
            .background(Theme.side, in: RoundedRectangle(cornerRadius: 7))
            .hairline(7)
    }

    static func abbreviation(source: String, isVideo: Bool, isPodcast: Bool) -> String {
        if isVideo { return "YT" }
        let known: [(String, String)] = [("Wikipedia", "W"), ("BBC", "BBC"), ("The Guardian", "GU"), ("tagesschau", "TS"), ("ZDF", "ZDF"),
                                         ("ORF", "ORF"), ("Deutsche Welle", "DW"), ("DW", "DW"), ("Financial Times", "FT"), ("The Economist", "TE"),
                                         ("New York Times", "NYT"), ("Washington Post", "WP"), ("Süddeutsche", "SZ"), ("SPIEGEL", "SP"),
                                         ("DER SPIEGEL", "SP"), ("ZEIT", "Z"), ("DIE ZEIT", "Z"), ("Der Standard", "DS"), ("Quanta", "Q"),
                                         ("Aeon", "Ae"), ("Spektrum", "Sp"), ("Quarks", "Qu"), ("NASA", "NASA"), ("Smithsonian", "Sm"),
                                         ("Our World in Data", "OWD"), ("The Conversation", "TC"), ("Ars Technica", "Ars")]
        if let k = known.first(where: { source.hasPrefix($0.0) }) { return k.1 }
        if isPodcast { return "🎙" }
        let letters = source.split(separator: " ").compactMap(\.first).prefix(2)
        return letters.isEmpty ? "•" : String(letters).uppercased()
    }
}

struct QueueRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL
    let item: FeedItem
    var alsoAt: [String] = []
    var showExpiry = false
    @State private var hover = false

    var body: some View {
        let selected = model.selectedFeed?.id == item.id
        HStack(alignment: .top, spacing: 12) {
            SourceChip(text: SourceChip.abbreviation(source: item.sourceName, isVideo: item.isVideo, isPodcast: item.isPodcast))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(Theme.sans(14.5, weight: .semibold)).lineLimit(2)
                if !item.summary.isEmpty {
                    Text(Self.firstSentence(item.summary)).font(Theme.serif(13.5)).foregroundStyle(Theme.mute).lineLimit(2)
                }
                if !alsoAt.isEmpty {
                    Text("auch bei: \(alsoAt.joined(separator: ", "))").font(Theme.sans(11)).foregroundStyle(Theme.faint)
                }
                if selected || hover { actions.padding(.top, 4) }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                if let s = model.signal(item) {
                    HStack(spacing: 2) {
                        Text("★").foregroundStyle(Theme.amber)
                        Text(Signal.label(s)).font(Theme.sans(12, weight: .semibold))
                    }
                }
                Text(meta).font(Theme.sans(11)).foregroundStyle(Theme.mute).lineLimit(1)
                if showExpiry, let left = Expiry.daysLeft(published: item.published), left <= 2 {
                    Text(Expiry.label(daysLeft: left)).font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.amber)
                } else {
                    Text(tag).font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
                        .padding(.horizontal, 5).padding(.vertical, 1).overlay(Capsule().strokeBorder(Theme.line))
                }
                if item.isPaid { AboBadge() }
            }
            .frame(minWidth: 110, alignment: .trailing)
        }
        .padding(.horizontal, 12).padding(.vertical, 11)
        .raisedCard(10, selected: selected)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(Motion.fade) { model.select(item) } }
        .onTapGesture(count: 2) { open() }
        .onHover { hover = $0 }
        .opacity(model.status(item.id) == .done ? 0.55 : 1)
    }

    var meta: String {
        let short = item.sourceName.components(separatedBy: " – ").first ?? item.sourceName
        guard let m = model.minutes(item) else { return short }
        return "\(short) · \(m.estimated ? "≈" : "")\(m.minutes) Min"
    }

    var tag: String { item.isPodcast ? "Podcast" : (item.isVideo ? "Video" : "Artikel") }

    @ViewBuilder var actions: some View {
        let learn = model.learnItem(item)
        HStack(spacing: 10) {
            let playing = model.player.episode?.id == item.id && model.player.isPlaying
            if playing { Equalizer() }
            Button(item.isPodcast ? (playing ? "Pause" : "Abspielen") : (item.isVideo ? "Ansehen" : "Lesen")) {
                if item.isPodcast && model.player.episode?.id == item.id { model.player.toggle() } else { open() }
            }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
            ItemActions(item: learn)
        }
        .controlSize(.small)
    }

    func open() {
        model.select(item)
        let learn = model.learnItem(item)
        model.started(learn)
        if item.isPodcast { model.player.play(item); return }
        if item.isVideo { model.openVideo(learn, feed: item); return }
        model.openReader(learn, feed: item)
    }

    /// One sentence of the original teaser
    static func firstSentence(_ s: String) -> String {
        if let r = s.range(of: "[.!?](\\s|$)", options: .regularExpression), s.distance(from: s.startIndex, to: r.lowerBound) > 40 {
            return String(s[..<r.upperBound]).trimmingCharacters(in: .whitespaces)
        }
        return s
    }
}

/// Inspector content for the selected / open item: archive links, glossary terms, highlights, Kontrast-Modus
struct InspectorContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL
    let item: LearnItem
    @State private var links: [AppModel.ArchiveLink] = []

    var body: some View {
        let jump = Jump(model: model, openWindow: openWindow, openURL: openURL)
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(Theme.serif(16, weight: .semibold))
                Text([item.source, item.durationMinutes.map { "\($0) Min" }].compactMap { $0 }.joined(separator: " · "))
                    .font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
            }

            InspectorSection("Aus deinem Archiv") {
                if links.isEmpty {
                    Text("Noch nichts Verwandtes gespeichert.").font(Theme.sans(12)).foregroundStyle(Theme.faint)
                }
                ForEach(links) { l in
                    Button {
                        if let h = l.highlight { jump.highlight(h) } else if let it = l.item { jump.item(it) }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(l.when).font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
                            Text(l.title).font(Theme.sans(12.5, weight: .semibold)).lineLimit(2)
                            if let q = l.quote, !q.isEmpty { Text(q).font(Theme.serif(12.5)).foregroundStyle(Theme.mute).lineLimit(3) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10).raisedCard(8)
                    }
                    .buttonStyle(.plain)
                }
            }

            let terms = model.glossaryTerms(for: item)
            InspectorSection("Begriffe aus deinem Glossar") {
                if terms.isEmpty {
                    Text("Keine. Markiere im Lesemodus einen Begriff → „Begriff ins Wiki“.").font(Theme.sans(12)).foregroundStyle(Theme.faint)
                } else {
                    FlowLayout(spacing: 5) {
                        ForEach(terms) { t in
                            HStack(spacing: 4) {
                                Text(t.term).font(Theme.sans(12))
                                if Glossary.isNew(t, today: model.today) { Text("neu").font(Theme.sans(9.5, weight: .semibold)).foregroundStyle(Theme.accent) }
                            }
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .overlay(Capsule().strokeBorder(Theme.line))
                            .help(t.definition)
                        }
                    }
                }
            }

            let hs = model.highlights(for: item.id)
            InspectorSection("Deine Highlights hier") {
                if hs.isEmpty {
                    Text("Noch keine.").font(Theme.sans(12)).foregroundStyle(Theme.faint)
                }
                ForEach(hs) { h in
                    VStack(alignment: .leading, spacing: 3) {
                        if !h.quote.isEmpty { Text(h.quote).font(Theme.serif(13)).padding(.horizontal, 3).background(Theme.amberSoft) }
                        if let t = h.timestamp { Text(Transcript.clock(t)).font(Theme.mono(10.5)).foregroundStyle(Theme.mute) }
                        Text(h.note).font(Theme.sans(12)).foregroundStyle(Theme.mute)
                    }
                    .onTapGesture { jump.highlight(h) }
                }
            }

            ContrastBox(item: item)
        }
        .task(id: item.id) { links = model.archiveLinks(for: item) }
    }
}

/// Amber dashed box: other perspectives on the same subject (⌘⇧K) – your sources and Wikipedia, links only
struct ContrastBox: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL
    let item: LearnItem
    @State private var result: ContrastFinder.Result?
    @State private var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(Motion.fade) { model.showContrast.toggle() } } label: {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kontrast-Modus").font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.amber)
                        Text("Gegenthese anzeigen – Quellen, die das anders sehen").font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
                    }
                    Spacer()
                    KeyChip(text: "⌘⇧K")
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if model.showContrast {
                if let q = model.contrastQuery {
                    Text("Zu: „\(q.prefix(140))“").font(Theme.serif(12)).foregroundStyle(Theme.mute)
                }
                if loading {
                    HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Suche andere Perspektiven …").font(Theme.sans(11.5)).foregroundStyle(Theme.mute) }
                } else if let r = result {
                    if r.isEmpty {
                        Text("Keine andere Perspektive in deinen Quellen gefunden.").font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
                        Button("Auf Wikipedia suchen") { openWikiSearch() }.font(Theme.sans(11.5))
                    }
                    if !r.other.isEmpty { group(r.labeled ? "Andere Sicht" : "Andere Redaktionen", r.other) }
                    if !r.complementary.isEmpty { group("Ergänzend", r.complementary) }
                    if !r.wiki.isEmpty {
                        Text("HINTERGRUND (WIKIPEDIA)").font(Theme.sans(10, weight: .semibold)).foregroundStyle(Theme.faint)
                        ForEach(r.wiki, id: \.self) { w in
                            Button { openWindow(id: "browser", value: BrowserTarget(url: w.url, title: w.title, doneID: nil)) } label: {
                                HStack(spacing: 8) {
                                    SourceChip(text: "W")
                                    Text(w.section.map { "\(w.title) – Abschnitt „\($0)“" } ?? w.title).font(Theme.sans(12)).lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if r.labeled { Text("Einordnung mit Apple Intelligence (auf dem Mac) – die Texte sind die Originale.").font(Theme.sans(10)).foregroundStyle(Theme.faint) }
                }
            }
        }
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.amber.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        .task(id: "\(item.id)-\(model.showContrast)-\(model.contrastQuery ?? "")") {
            guard model.showContrast else { return }
            loading = true
            // results first, then (optionally) the on-device perspective labels
            result = await ContrastFinder.find(model, item: item, query: model.contrastQuery)
            loading = false
            if model.aiActive, let r = result, !r.other.isEmpty {
                let labeled = await ContrastFinder.find(model, item: item, query: model.contrastQuery, classify: true)
                if !Task.isCancelled { withAnimation(Motion.fade) { result = labeled } }
            }
        }
    }

    func group(_ title: String, _ items: [FeedItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(Theme.sans(10, weight: .semibold)).foregroundStyle(Theme.faint)
            ForEach(items) { o in
                Button {
                    LinkOpener(model: model, openWindow: openWindow, openURL: openURL).open(o.link, title: o.title, paid: o.isPaid, doneID: o.id)
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        SourceChip(text: SourceChip.abbreviation(source: o.sourceName, isVideo: o.isVideo, isPodcast: o.isPodcast))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(o.sourceName).font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.mute).lineLimit(1)
                                if o.isPaid { AboBadge() }
                            }
                            Text(o.title).font(Theme.sans(12, weight: .medium)).foregroundStyle(Theme.fg).lineLimit(2).multilineTextAlignment(.leading)
                            if !o.summary.isEmpty { Text(o.summary).font(Theme.serif(11.5)).foregroundStyle(Theme.mute).lineLimit(2).multilineTextAlignment(.leading) }
                        }
                        Spacer(minLength: 0)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    func openWikiSearch() {
        let q = (model.contrastQuery ?? item.title).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let lang = model.settings.preferGerman ? "de" : "en"
        if let u = URL(string: "https://\(lang).wikipedia.org/w/index.php?search=\(q)") {
            openWindow(id: "browser", value: BrowserTarget(url: u, title: "Wikipedia-Suche", doneID: nil))
        }
    }
}

/// ⌘K: semantic search in your archive, commands, and "paste a URL to save it"
struct CommandPalette: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL
    @State private var query = ""
    @State private var index = 0
    @State private var results: [Passage] = []
    @FocusState private var focused: Bool

    struct Command: Identifiable { let id = UUID(); let title: String; let hint: String; let run: () -> Void }

    var commands: [Command] {
        var list: [Command] = []
        let q = query.trimmingCharacters(in: .whitespaces)
        if let url = URL(string: q), url.scheme?.hasPrefix("http") == true, url.host != nil {
            list.append(Command(title: "Link speichern: \(url.host ?? q)", hint: "im Hintergrund → Meine Liste") { model.saveURL(url) })
            return list
        }
        list.append(Command(title: "Audio-Briefing starten", hint: "⌘⇧A") { model.startBriefing() })
        list.append(Command(title: "Kontrast-Ansicht öffnen", hint: "⌘⇧K") { model.openContrast() })
        list.append(Command(title: "Ich habe 10 Minuten", hint: "Session") { model.startTenMinutes() })
        let nav: [(String, Page)] = [("Heute", .today), ("Inbox", .inbox), ("News", .news), ("Wiederholen", .review), ("Meine Liste", .myList),
                                     ("Highlights", .highlights), ("Glossar", .glossary), ("Wissens-Graph", .graph), ("Karten", .allCards),
                                     ("Einstellungen", .settings)] + Topics.all.map { ("\($0.emoji) \($0.name)", Page.topic($0.id)) }
        for (title, page) in nav { list.append(Command(title: title, hint: "öffnen") { model.page = page }) }
        list.append(Command(title: "Synchronisieren", hint: "⌘R") { Task { await model.sync() } })
        guard !q.isEmpty else { return list }
        return list.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        let cmds = commands
        let total = results.count + cmds.count
        VStack(spacing: 0) {
            TextField("Suchen, Befehl oder URL einfügen", text: $query)
                .textFieldStyle(.plain).font(Theme.sans(18)).padding(16).focused($focused)
                .onSubmit { run(cmds) }
            Rectangle().fill(Theme.line).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    if !results.isEmpty {
                        section("In deinem Archiv")
                        ForEach(Array(results.enumerated()), id: \.element.id) { i, p in
                            HStack(alignment: .top, spacing: 10) {
                                SourceChip(text: SourceChip.abbreviation(source: p.source, isVideo: p.format == .video, isPodcast: p.format == .podcast))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(p.title) · \(p.section)").font(Theme.sans(12.5, weight: .semibold)).lineLimit(1)
                                    Text(ArchiveSearch.snippet(p, query: query)).font(Theme.serif(13)).foregroundStyle(Theme.mute).lineLimit(2)
                                }
                                Spacer()
                                Text(kind(p)).font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 7)
                            .background(i == index ? Theme.accentSoft : .clear)
                            .contentShape(Rectangle())
                            .onTapGesture { index = i; run(cmds) }
                        }
                    }
                    section("Befehle")
                    ForEach(Array(cmds.enumerated()), id: \.element.id) { j, c in
                        let i = results.count + j
                        HStack {
                            Text(c.title).font(Theme.sans(13.5))
                            Spacer()
                            Text(c.hint).font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 7)
                        .background(i == index ? Theme.accentSoft : .clear)
                        .contentShape(Rectangle())
                        .onTapGesture { index = i; run(cmds) }
                    }
                }
            }
            .frame(height: 380)
            Rectangle().fill(Theme.line).frame(height: 1)
            Text("↵ öffnen · ↑↓ auswählen · esc schließen").font(Theme.mono(10.5)).foregroundStyle(Theme.faint).padding(9)
        }
        .frame(width: 680)
        .background(Theme.raise)
        .onAppear { focused = true; ArchiveSearch.shared.build(model) }
        .task(id: query) {
            index = 0
            try? await Task.sleep(for: .milliseconds(250))   // debounce
            if Task.isCancelled { return }
            let q = query
            results = URL(string: q)?.scheme?.hasPrefix("http") == true ? [] : ArchiveSearch.shared.search(q)
        }
        .onKeyPress(.downArrow) { index = min(index + 1, max(0, total - 1)); return .handled }
        .onKeyPress(.upArrow) { index = max(0, index - 1); return .handled }
        .onExitCommand { dismiss() }
    }

    func section(_ t: String) -> some View {
        Text(t.uppercased()).font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.faint).padding(.horizontal, 16).padding(.top, 10)
    }

    func kind(_ p: Passage) -> String {
        switch p.kind { case .highlight: "Highlight"; case .paragraph: p.section; case .transcript: p.section }
    }

    func run(_ cmds: [Command]) {
        if results.indices.contains(index) {
            open(results[index])
        } else if cmds.indices.contains(index - results.count) {
            cmds[index - results.count].run()
        }
        dismiss()
    }

    func open(_ p: Passage) {
        let jump = Jump(model: model, openWindow: openWindow, openURL: openURL)
        if let h = p.highlight { jump.highlight(h); return }
        let item = model.progress.items[p.itemId] ?? LearnItem(id: p.itemId, title: p.title, source: p.source, sourceKind: "feed",
                                                                format: p.format, url: p.url, addedAt: model.today)
        if p.format == .video { model.openVideo(item, start: p.timestamp) } else { model.openReader(item) }
    }
}
