import SwiftUI
import SmartAFCore

/// Kontrast page in the centre column: the original item, its names as chips, other perspectives in sections,
/// filters, and a side-by-side comparison. Original texts only – nothing generated.
struct ContrastPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let item: LearnItem
    @State private var result: ContrastFinder.Result?
    @State private var loading = true
    @State private var off: Set<String> = []
    @State private var language = "Alle"
    @State private var country = "Alle"
    @State private var paid = PaidFilter.all
    @State private var period = Period.all
    @State private var compare: FeedItem?

    enum Period: String, CaseIterable { case day = "24 Std", week = "7 Tage", all = "Alle" }

    var feed: FeedItem? { model.feedItems.values.joined().first { $0.id == item.id } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Button { model.closeOpen() } label: { Text("← Zurück").font(Theme.sans(12)) }.buttonStyle(.plain).foregroundStyle(Theme.mute)
                    Spacer()
                    if let q = model.contrastQuery { Text("Zu: „\(q.prefix(80))“").font(Theme.serif(12)).foregroundStyle(Theme.mute) }
                }
                Text("Kontrast").font(Theme.serif(26, weight: .semibold))
                origin
                if let r = result, !r.entities.isEmpty { chips(r.entities) }
                filters
                if loading {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Suche andere Perspektiven …").foregroundStyle(Theme.mute) }
                } else if let r = result {
                    let other = filtered(r.other), comp = filtered(r.complementary), same = filtered(r.same)
                    if other.isEmpty && comp.isEmpty && same.isEmpty && r.wiki.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("In deinen Quellen gibt es dazu (noch) keine andere Perspektive.").font(Theme.serif(15)).foregroundStyle(Theme.mute)
                            Button("Auf Wikipedia suchen") { wikiSearch() }
                        }
                    }
                    section(r.labeled ? "Andere Sicht" : "Andere Redaktionen", other)
                    section("Ergänzend", comp)
                    section("Gleiche Meldung, andere Quelle", same)
                    if !r.wiki.isEmpty {
                        header("Hintergrund (Wikipedia, inkl. Kritik/Debatte)", r.wiki.count)
                        ForEach(r.wiki, id: \.self) { w in
                            Button { openWindow(id: "browser", value: BrowserTarget(url: w.url, title: w.title, doneID: nil)) } label: {
                                HStack(spacing: 10) {
                                    SourceChip(text: "W")
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(w.title).font(Theme.sans(13.5, weight: .semibold))
                                        Text(w.section.map { "Abschnitt „\($0)“" } ?? "Artikel").font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
                                    }
                                    Spacer()
                                }
                                .padding(12).raisedCard(10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if r.labeled { Text("Einordnung mit Apple Intelligence (auf dem Mac) – Titel und Teaser sind die Originale.").font(Theme.sans(10.5)).foregroundStyle(Theme.faint) }
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 18)
            .frame(maxWidth: 820, alignment: .leading).frame(maxWidth: .infinity)
        }
        .sheet(item: $compare) { other in CompareView(left: feed, leftItem: item, right: other).environment(model) }
        .task(id: "\(item.id)-\(off.sorted().joined())-\(model.contrastQuery ?? "")") { await load() }
    }

    func load() async {
        loading = true
        let all = result?.entities ?? []
        let only: Set<String>? = off.isEmpty ? nil : Set(all).subtracting(off)
        var r = await ContrastFinder.find(model, item: item, query: model.contrastQuery, onlyEntities: only, limit: 12)
        if r.entities.isEmpty { r.entities = all }
        result = r
        loading = false
        if model.aiActive, !r.other.isEmpty || !r.same.isEmpty {
            var labeled = await ContrastFinder.find(model, item: item, query: model.contrastQuery, classify: true, onlyEntities: only, limit: 12)
            if labeled.entities.isEmpty { labeled.entities = all }
            if !Task.isCancelled { withAnimation(Motion.fade) { result = labeled } }
        }
    }

    var origin: some View {
        HStack(alignment: .top, spacing: 12) {
            SourceChip(text: SourceChip.abbreviation(source: item.source, isVideo: item.format == .video, isPodcast: item.format == .podcast))
            VStack(alignment: .leading, spacing: 4) {
                Text("AUSGANGSBEITRAG").font(Theme.sans(10, weight: .semibold)).foregroundStyle(Theme.faint)
                Text(item.title).font(Theme.serif(18, weight: .semibold))
                if let s = feed?.summary, !s.isEmpty { Text(s).font(Theme.serif(14)).foregroundStyle(Theme.mute).lineLimit(3) }
                Text([item.source, feed?.published.map { $0.formatted(.relative(presentation: .named).locale(.de)) }].compactMap { $0 }.joined(separator: " · "))
                    .font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
            }
            Spacer()
        }
        .padding(14).raisedCard(10)
    }

    func chips(_ entities: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Abgleich über diese Namen – antippen zum Ein-/Ausschalten").font(Theme.sans(11)).foregroundStyle(Theme.faint)
            FlowLayout(spacing: 6) {
                ForEach(entities, id: \.self) { e in
                    let on = !off.contains(e)
                    Button { if on { off.insert(e) } else { off.remove(e) } } label: {
                        Text(e).font(Theme.sans(12)).padding(.horizontal, 9).padding(.vertical, 3)
                            .background(on ? Theme.accentSoft : .clear, in: Capsule())
                            .overlay(Capsule().strokeBorder(on ? Theme.accent.opacity(0.5) : Theme.line))
                            .foregroundStyle(on ? Theme.accent : Theme.faint)
                            .strikethrough(!on)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    var filters: some View {
        let all = (result.map { $0.other + $0.complementary + $0.same } ?? [])
        let countries = ["Alle"] + Array(Set(all.compactMap { Outlets.info($0.sourceName)?.country })).sorted()
        return HStack(spacing: 10) {
            Picker("Sprache", selection: $language) { ForEach(["Alle", "DE", "EN"], id: \.self) { Text($0).tag($0) } }.fixedSize()
            Picker("Land", selection: $country) { ForEach(countries, id: \.self) { Text($0).tag($0) } }.fixedSize()
            Picker("", selection: $paid) { ForEach(PaidFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).frame(width: 190)
            Picker("Zeitraum", selection: $period) { ForEach(Period.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.fixedSize()
            Spacer()
        }
        .font(Theme.sans(12))
    }

    func filtered(_ list: [FeedItem]) -> [FeedItem] {
        list.filter { f in
            (language == "Alle" || lang(f) == language.lowercased())
                && (country == "Alle" || Outlets.info(f.sourceName)?.country == country)
                && (paid == .all || (paid == .paid) == f.isPaid)
                && {
                    guard let d = f.published else { return period == .all }
                    switch period { case .day: return Date().timeIntervalSince(d) < 86400; case .week: return Date().timeIntervalSince(d) < 7 * 86400; case .all: return true }
                }()
        }
    }

    func lang(_ f: FeedItem) -> String { SemanticIndex.shared.language(of: f.title + " " + f.summary.prefix(120)).rawValue }

    func header(_ t: String, _ n: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(t).font(Theme.sans(13, weight: .semibold))
            Text("\(n)").font(Theme.mono(11)).foregroundStyle(Theme.faint)
        }
        .padding(.top, 6)
    }

    @ViewBuilder func section(_ title: String, _ list: [FeedItem]) -> some View {
        if !list.isEmpty {
            header(title, list.count)
            ForEach(list) { f in ContrastCard(item: f) { compare = f } }
        }
    }

    func wikiSearch() {
        let q = (model.contrastQuery ?? item.title).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let lang = model.settings.preferGerman ? "de" : "en"
        if let u = URL(string: "https://\(lang).wikipedia.org/w/index.php?search=\(q)") {
            openWindow(id: "browser", value: BrowserTarget(url: u, title: "Wikipedia-Suche", doneID: nil))
        }
    }
}

/// Compact result card: outlet chip, flag + language, Gratis/Abo, date, title, original teaser, actions
struct ContrastCard: View {
    @Environment(AppModel.self) private var model
    let item: FeedItem
    let onCompare: () -> Void

    var body: some View {
        let learn = model.learnItem(item)
        HStack(alignment: .top, spacing: 12) {
            SourceChip(text: SourceChip.abbreviation(source: item.sourceName, isVideo: item.isVideo, isPodcast: item.isPodcast))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.sourceName).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.mute).lineLimit(1)
                    if let o = Outlets.info(item.sourceName) { Text("\(o.flag) \(o.country)").font(Theme.sans(10.5)).foregroundStyle(Theme.faint) }
                    if item.isPaid { AboBadge() } else { Text("Gratis").font(Theme.sans(10)).foregroundStyle(Theme.faint) }
                    if let d = item.published { Text(d.formatted(.relative(presentation: .named).locale(.de))).font(Theme.sans(10.5)).foregroundStyle(Theme.faint) }
                }
                Text(item.title).font(Theme.sans(14, weight: .semibold)).lineLimit(2)
                if !item.summary.isEmpty { Text(item.summary).font(Theme.serif(13)).foregroundStyle(Theme.mute).lineLimit(2) }
                HStack(spacing: 10) {
                    Button("Lesen") { if item.isVideo { model.openVideo(learn, feed: item) } else { model.openReader(learn, feed: item) } }
                        .buttonStyle(.borderedProminent).tint(Theme.accent)
                    Button(model.status(item.id) == .queued ? "Gemerkt" : "Später") { model.setStatus(learn, .queued) }.disabled(model.status(item.id) != .new)
                    Button("Gegenüberstellen", action: onCompare)
                }
                .controlSize(.small).padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(12).raisedCard(10)
    }
}

/// Side by side: the two items' original titles and teasers (or reader text if cached); shared names marked
struct CompareView: View {
    @Environment(\.dismiss) private var dismiss
    let left: FeedItem?
    let leftItem: LearnItem
    let right: FeedItem

    var body: some View {
        let lText = text(id: leftItem.id, fallback: left?.summary ?? "")
        let rText = text(id: right.id, fallback: right.summary)
        let shared = Set(ContrastFinder.entities(leftItem.title + ". " + lText)).intersection(ContrastFinder.entities(right.title + ". " + rText))
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Gegenüberstellung").font(Theme.serif(20, weight: .semibold))
                Spacer()
                if !shared.isEmpty { Text("Gemeinsam: \(shared.sorted().joined(separator: ", "))").font(Theme.sans(11.5)).foregroundStyle(Theme.mute).lineLimit(1) }
                Button("Schließen") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            HStack(alignment: .top, spacing: 16) {
                column(source: leftItem.source, title: leftItem.title, text: lText, shared: shared)
                Rectangle().fill(Theme.line).frame(width: 1)
                column(source: right.sourceName, title: right.title, text: rText, shared: shared)
            }
            Text("Originaltexte der Quellen – nichts davon ist generiert.").font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
        }
        .padding(20)
        .frame(width: 960, height: 620)
        .background(Theme.bg)
    }

    func text(id: String, fallback: String) -> String {
        if let blocks = TextCache.loadBlocks(id), !blocks.isEmpty { return blocks.filter { $0.kind == "p" }.prefix(12).map(\.text).joined(separator: "\n\n") }
        return fallback
    }

    func column(source: String, title: String, text: String, shared: Set<String>) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(source).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.mute)
                Text(marked(title, shared)).font(Theme.serif(17, weight: .semibold))
                Text(marked(text, shared)).font(Theme.serif(14)).lineSpacing(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    func marked(_ s: String, _ names: Set<String>) -> AttributedString {
        var a = AttributedString(s)
        for n in names {
            var from = s.startIndex
            while let r = s.range(of: n, options: .caseInsensitive, range: from..<s.endIndex) {
                if let ar = Range(r, in: a) { a[ar].backgroundColor = Theme.accentSoft; a[ar].foregroundColor = Theme.accent }
                from = r.upperBound
            }
        }
        return a
    }
}
