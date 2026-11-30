import SwiftUI
import SmartAFCore

// News as a calm newspaper (docs/ui-spec-a.md): lead photo, card grid, Alle Meldungen by section, filters.

/// og:image of an article page, fetched lazily and cached on disk (only the page's image metadata – never its text)
@MainActor
final class ArticleImages {
    static let shared = ArticleImages()
    private var cache: [String: String] = DiskStore.load([String: String].self, "ogimages") ?? [:]
    private var pending: Set<String> = []

    func cached(_ link: String) -> String? { cache[link].flatMap { $0.isEmpty ? nil : $0 } }

    func fetch(_ link: String) async -> String? {
        if let c = cache[link] { return c.isEmpty ? nil : c }
        guard !pending.contains(link), let url = URL(string: link) else { return nil }
        pending.insert(link)
        defer { pending.remove(link) }
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        var found = ""
        if let (data, _) = try? await URLSession.shared.data(for: req), let html = String(data: data.prefix(200_000), encoding: .utf8) {
            for pattern in ["property=\"og:image\"[^>]*content=\"([^\"]+)\"", "content=\"([^\"]+)\"[^>]*property=\"og:image\"",
                            "name=\"twitter:image\"[^>]*content=\"([^\"]+)\""] {
                if let r = html.range(of: pattern, options: .regularExpression) {
                    let tag = String(html[r])
                    if let c = tag.range(of: "content=\"([^\"]+)\"", options: .regularExpression) {
                        found = String(tag[c].dropFirst(9).dropLast()).replacingOccurrences(of: "&amp;", with: "&")
                        break
                    }
                }
            }
        }
        cache[link] = found
        DiskStore.save(cache, "ogimages")
        return found.isEmpty ? nil : found
    }
}

/// Photo of a story: feed image, else og:image (lazy), else a calm source-coloured placeholder with the outlet name
struct NewsImage: View {
    let item: FeedItem
    var ratio: CGFloat = 16 / 9
    /// Lead story: the article's own large image first (feed thumbnails are often tiny)
    var large = false
    @State private var url: URL?

    /// Some feeds link small renditions; ask for a bigger one where the URL scheme allows it
    static func bigger(_ s: String) -> String {
        s.replacingOccurrences(of: "/standard/240/", with: "/standard/976/")
            .replacingOccurrences(of: "/standard/480/", with: "/standard/976/")
    }

    var body: some View {
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .overlay {
                if let url {
                    AsyncImage(url: url) { phase in
                        if case .success(let img) = phase { img.resizable().scaledToFill() } else { placeholder }
                    }
                } else { placeholder }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .task(id: item.id) {
                if large, !item.isVideo, let s = await ArticleImages.shared.fetch(item.link), let u = URL(string: s) { url = u; return }
                if let s = (item.imageURL.map(Self.bigger)) ?? ArticleImages.shared.cached(item.link), let u = URL(string: s) { url = u; return }
                if !item.isVideo, let s = await ArticleImages.shared.fetch(item.link), let u = URL(string: s) { url = u }
            }
    }

    var placeholder: some View {
        let outlet = item.sourceName.components(separatedBy: " – ").first ?? item.sourceName
        let hue = Double(abs(outlet.hashValueStable) % 360) / 360
        return ZStack {
            LinearGradient(colors: [Color(hue: hue, saturation: 0.22, brightness: 0.86), Color(hue: hue, saturation: 0.30, brightness: 0.70)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(outlet).font(Theme.serif(20, weight: .semibold)).foregroundStyle(.white.opacity(0.9)).padding(12).multilineTextAlignment(.center)
        }
    }
}

/// Source line: outlet · time · trust dots + leaning label · Meinung · aktuell bis …
struct NewsSourceLine: View {
    @Environment(AppModel.self) private var model
    let item: FeedItem
    var outlets: Int? = nil
    /// Every article of the story (one per outlet): "n Quellen" opens a menu to read the one you want
    var sources: [FeedItem] = []

    var body: some View {
        let learn = model.learnItem(item)
        let r = model.trust(learn, feed: item, outlets: outlets)
        HStack(spacing: 5) {
            Text(item.sourceName.components(separatedBy: " – ").first ?? item.sourceName).lineLimit(1)
            if let d = item.published { Text("· \(d.formatted(date: .omitted, time: .shortened))") }
            if let o = outlets, o > 1 {
                let perOutlet = Self.onePerOutlet(sources)
                if perOutlet.count > 1 {
                    Text("·")
                    Menu {
                        ForEach(perOutlet, id: \.id) { f in
                            Button {
                                model.openItem(model.learnItem(f), feed: f)
                            } label: {
                                Text("\(ContrastRanking.outlet(f.sourceName)): \(f.title)" + (f.isPaid ? " (Abo)" : ""))
                            }
                        }
                    } label: {
                        Text("\(o) Quellen ▾")
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .help("Wähle, welche Zeitung du liest")
                } else {
                    Text("· \(o) Quellen")
                }
            }
            TrustBadge(item: learn, feed: item, outlets: outlets)
            if case let .rated(_, label, _) = TrustScore.leaning(source: item.sourceName, topicId: learn.topicId) {
                Text(label).foregroundStyle(Theme.mute)
            }
            if r.kind == .opinion {
                Text("Meinung").font(Theme.sans(10.5, weight: .semibold)).padding(.horizontal, 5).padding(.vertical, 1)
                    .overlay(Capsule().strokeBorder(Theme.line))
            }
            if item.isPaid { AboBadge() }
            if let until = model.validUntil(item) { Text("· aktuell bis \(until)").foregroundStyle(Theme.amber).lineLimit(1) }
        }
        .font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
    }

    static func onePerOutlet(_ items: [FeedItem]) -> [FeedItem] {
        var seen = Set<String>()
        return items.filter { seen.insert(ContrastRanking.outlet($0.sourceName)).inserted }
    }
}

/// Story card: photo on top, source line, serif headline, 2-line original teaser
struct StoryCard: View {
    @Environment(AppModel.self) private var model
    let item: FeedItem
    var outlets: Int? = nil
    var sources: [FeedItem] = []
    var headline: CGFloat = 18
    var thumb = true
    @State private var hover = false

    var body: some View {
        let learn = model.learnItem(item)
        VStack(alignment: .leading, spacing: 7) {
            if thumb { NewsImage(item: item) }
            NewsSourceLine(item: item, outlets: outlets, sources: sources)
            Text(item.title).font(Theme.serif(headline, weight: .semibold)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            if !item.summary.isEmpty { Text(item.summary).font(Theme.serif(13.5)).foregroundStyle(Theme.mute).lineLimit(2) }
            if hover { HoverActions(item: learn).padding(.leading, -8) }
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { model.openItem(learn, feed: item) }
        .contextMenu { ItemMenu(item: learn) }
        .opacity(model.status(item.id) == .done ? 0.55 : 1)
    }
}

/// Region / Land / Thema of a news item (from the outlet catalog, the feed section and the on-device labels)
enum NewsFacets {
    static let regions = ["Alle", "Österreich", "Deutschland", "Europa", "USA", "Welt"]
    static let topics = ["Alle", "Politik", "Wirtschaft", "Wissenschaft", "Gesundheit", "Kultur", "Panorama", "Sport"]

    static func country(_ f: FeedItem) -> String? {
        OutletCatalog.shared.outlet(for: f.sourceName)?.country ?? Outlets.info(f.sourceName)?.country
    }

    @MainActor static func region(_ f: FeedItem, _ model: AppModel) -> String {
        let c = country(f)
        switch model.ressort(f) {
        case .europa: return "Europa"
        case .welt: return c == "US" ? "USA" : "Welt"
        case .dach: return c == "AT" ? "Österreich" : (c == "DE" ? "Deutschland" : (c == "US" ? "USA" : "Welt"))
        default: return c == "AT" ? "Österreich" : (c == "DE" ? "Deutschland" : (c == "US" ? "USA" : (c == "GB" ? "Europa" : "Welt")))
        }
    }

    @MainActor static func topic(_ f: FeedItem, _ model: AppModel) -> String {
        let s = f.sourceName.lowercased()
        if s.contains("sport") || (model.aiActive && model.labels[f.id]?.topic == "everyday" && model.labels[f.id]?.subject.contains("sport") == true) { return "Sport" }
        switch model.ressort(f) {
        case .wirtschaft: return "Wirtschaft"
        case .wissen: return "Wissenschaft"
        case .gesundheit: return "Gesundheit"
        case .kultur: return "Kultur"
        default: return NewsTopic.fallback(title: f.title, summary: f.summary)
        }
    }
}

/// Calm pill menu ("Region ▾"): a pill that opens a small list
struct PillMenu: View {
    let title: String
    let options: [String]
    @Binding var selection: String
    @State private var open = false

    var body: some View {
        let active = selection != "Alle"
        Button { open.toggle() } label: {
            HStack(spacing: 4) {
                Text(active ? selection : title).font(Theme.sans(12.5, weight: active ? .semibold : .regular))
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(active ? Theme.accent : Theme.mute)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(active ? Theme.accentSoft : .clear, in: Capsule())
            .overlay(Capsule().strokeBorder(active ? .clear : Theme.line))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(options, id: \.self) { o in
                    Button { selection = o; open = false } label: {
                        HStack {
                            Text(o).font(Theme.sans(13))
                            Spacer()
                            if o == selection { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.accent) }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 6).frame(minWidth: 180)
        }
    }
}

/// The News page: "Das Wichtigste" (lead + cards + Hintergrund) or "Alle Meldungen" (grid by section); filters remembered
struct NewsSiteView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("newsTab") private var tab = "brief"
    @AppStorage("newsRegion") private var region = "Alle"
    @AppStorage("newsCountry") private var country = "Alle"
    @AppStorage("newsTopic") private var topic = "Alle"
    @State private var more: Set<String> = []

    func passes(_ f: FeedItem) -> Bool {
        (region == "Alle" || NewsFacets.region(f, model) == region)
            && (country == "Alle" || NewsFacets.country(f) == country)
            && (topic == "Alle" || NewsFacets.topic(f, model) == topic)
    }

    var body: some View {
        let brief = model.newsBrief(filter: passes)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.de)).uppercased())
                            .font(Theme.sans(12, weight: .medium)).kerning(0.7).foregroundStyle(Theme.mute)
                        Text("News").font(Theme.serif(32, weight: .semibold))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 8) {
                        Text("Stand \(brief.updated.formatted(date: .omitted, time: .shortened)) · etwa \(brief.minutes) Min")
                            .font(Theme.sans(12)).foregroundStyle(Theme.mute)
                        HStack(spacing: 2) {
                            tabButton("Das Wichtigste", "brief")
                            tabButton("Alle Meldungen", "all")
                        }
                    }
                }
                filterBar.padding(.top, 14)

                if tab == "brief" { briefView(brief) } else { allView }
            }
            .padding(.top, 18).padding(.bottom, 40).padding(.horizontal, 32)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task { await model.loadAllFeeds() }
        .onAppear { model.markNewsSeen() }
    }

    func tabButton(_ title: String, _ value: String) -> some View {
        Button { withAnimation(Motion.fade) { tab = value } } label: {
            Text(title).font(Theme.sans(12.5, weight: tab == value ? .semibold : .regular))
                .foregroundStyle(tab == value ? Theme.accent : Theme.mute)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(tab == value ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }

    var filterBar: some View {
        let countries = ["Alle"] + Array(Set(model.newsItems().compactMap(NewsFacets.country))).sorted()
        return HStack(spacing: 8) {
            PillMenu(title: "Region", options: NewsFacets.regions, selection: $region)
            PillMenu(title: "Land", options: countries, selection: $country)
            PillMenu(title: "Thema", options: NewsFacets.topics, selection: $topic)
            if region != "Alle" || country != "Alle" || topic != "Alle" {
                Button("zurücksetzen") { region = "Alle"; country = "Alle"; topic = "Alle" }
                    .buttonStyle(.plain).font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
            }
            Spacer()
        }
    }

    @ViewBuilder func briefView(_ brief: AppModel.NewsBrief) -> some View {
        if let lead = brief.stories.first {
            SectionLabel("Das Wichtigste heute").padding(.top, 24).padding(.bottom, 10)
            let item = model.learnItem(lead.main)
            VStack(alignment: .leading, spacing: 8) {
                NewsImage(item: lead.main, large: true).frame(maxHeight: 420).clipped()
                NewsSourceLine(item: lead.main, outlets: lead.outlets.count, sources: lead.items)
                Text(lead.main.title).font(Theme.serif(27, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                if !lead.main.summary.isEmpty { Text(lead.main.summary).font(Theme.serif(15.5)).foregroundStyle(Theme.mute).lineLimit(4) }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.openItem(item, feed: lead.main) }
            .contextMenu { ItemMenu(item: item) }
            let rest = Array(brief.stories.dropFirst())
            if !rest.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 22), GridItem(.flexible(), spacing: 22)], alignment: .leading, spacing: 24) {
                    ForEach(rest) { c in StoryCard(item: c.main, outlets: c.outlets.count, sources: c.items) }
                }
                .padding(.top, 26)
            }
        } else {
            Text("Keine passenden Meldungen.").font(Theme.serif(15)).foregroundStyle(Theme.mute).padding(.top, 24)
        }
        if !brief.background.isEmpty {
            SectionLabel("Hintergrund").padding(.top, 32).padding(.bottom, 10)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 22), GridItem(.flexible(), spacing: 22)], alignment: .leading, spacing: 18) {
                ForEach(brief.background) { f in
                    HStack(alignment: .top, spacing: 12) {
                        NewsImage(item: f, ratio: 1).frame(width: 84)
                        StoryCard(item: f, headline: 15.5, thumb: false)
                    }
                }
            }
        }
        HStack(spacing: 6) {
            Text("✓").foregroundStyle(Theme.accent)
            Text("Du bist auf dem Stand. Neue Meldungen kommen morgen früh.").foregroundStyle(Theme.mute)
        }
        .font(Theme.serif(15).italic()).padding(.top, 32)
    }

    @ViewBuilder var allView: some View {
        let items = model.newsItems().filter { !model.isNoise($0) && passes($0) }
        let grouped = Dictionary(grouping: items) { model.ressort($0) }
        if items.isEmpty { Text("Keine passenden Meldungen.").font(Theme.serif(15)).foregroundStyle(Theme.mute).padding(.top, 24) }
        ForEach(Ressort.allCases, id: \.self) { r in
            if let list = grouped[r], !list.isEmpty {
                let sorted = list.sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }
                let shown = more.contains(r.rawValue) ? sorted : Array(sorted.prefix(6))
                HStack(alignment: .firstTextBaseline) {
                    SectionLabel(r.rawValue)
                    Text("\(list.count)").font(Theme.mono(11)).foregroundStyle(Theme.faint)
                }
                .padding(.top, 28).padding(.bottom, 10)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 22, alignment: .top)], alignment: .leading, spacing: 24) {
                    ForEach(shown) { StoryCard(item: $0, headline: 16.5) }
                }
                if sorted.count > 6 {
                    Button(more.contains(r.rawValue) ? "weniger" : "alle \(sorted.count) anzeigen") {
                        if more.contains(r.rawValue) { more.remove(r.rawValue) } else { more.insert(r.rawValue) }
                    }
                    .buttonStyle(.plain).font(Theme.sans(12)).foregroundStyle(Theme.accent).padding(.top, 10)
                }
            }
        }
    }
}
