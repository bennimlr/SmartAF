import SwiftUI
import SmartAFCore

/// "Börse & Wirtschaft": the learning path (modules with real sources) and the newest business news,
/// each headline linked to the module that explains its terms. Nothing here is generated.
struct MarketsPage: View {
    @Environment(AppModel.self) private var model
    @State private var expanded: String?

    var body: some View {
        let path = Markets.progress(isDone: model.isReadingDone)
        let news = model.marketNews()
        let media = model.marketMedia()
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.de)).uppercased())
                        .font(Theme.sans(12, weight: .medium)).kerning(0.7).foregroundStyle(Theme.mute)
                    Text("Börse & Wirtschaft").font(Theme.serif(32, weight: .semibold)).padding(.top, 2)
                    Text("Ein Lernpfad aus echten Quellen und die aktuellen Wirtschafts-News, verknüpft mit dem, was du gerade lernst.")
                        .font(Theme.serif(15)).foregroundStyle(Theme.mute).padding(.top, 4)

                    progressBox(path) { id in open(id, proxy) }.padding(.top, 18)

                    SectionLabel("Lernpfad").padding(.top, 30).padding(.bottom, 4)
                    ForEach(Markets.modules) { m in
                        Divider().overlay(Theme.line)
                        ModuleRow(module: m, expanded: expanded == m.id) {
                            withAnimation(Motion.fade) { expanded = expanded == m.id ? nil : m.id }
                        }
                        .id(m.id)
                    }
                    Divider().overlay(Theme.line)

                    HStack(alignment: .firstTextBaseline) {
                        SectionLabel("Aktuell")
                        Spacer()
                        Text("Begriffe antippen, um das passende Modul zu öffnen").font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
                    }
                    .padding(.top, 34).padding(.bottom, 4)
                    if news.isEmpty {
                        Text("Noch keine Wirtschafts-News geladen.").font(Theme.serif(15)).foregroundStyle(Theme.mute).padding(.vertical, 12)
                    }
                    ForEach(news) { f in
                        Divider().overlay(Theme.line)
                        MarketNewsRow(feed: f) { term in open(term.module, proxy) }
                    }
                    if !news.isEmpty { Divider().overlay(Theme.line) }

                    if !media.isEmpty {
                        SectionLabel("Zum Anschauen und Hören").padding(.top, 34).padding(.bottom, 4)
                        ForEach(media) { f in
                            Divider().overlay(Theme.line)
                            CalmRow(item: model.learnItem(f), feed: f, meta: model.metaLine(f))
                        }
                        Divider().overlay(Theme.line)
                    }
                    Button("Alle Videos, Artikel und Podcasts →") { model.page = .topic(Markets.topicId) }
                        .buttonStyle(QuietButtonStyle()).padding(.top, 14).padding(.leading, -8)
                }
                .padding(.top, 18).padding(.bottom, 40)
                .frame(width: 620, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .task { await model.loadAllFeeds() }
    }

    func open(_ module: String, _ proxy: ScrollViewProxy) {
        withAnimation(Motion.fade) { expanded = module }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { withAnimation { proxy.scrollTo(module, anchor: .top) } }
    }

    @ViewBuilder
    func progressBox(_ p: Markets.PathProgress, openModule: @escaping (String) -> Void) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(p.done == p.total ? "Lernpfad abgeschlossen ✓" : "\(p.done) von \(p.total) Texten gelernt")
                    .font(Theme.sans(14, weight: .semibold))
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.line)
                        Capsule().fill(Theme.good).frame(width: g.size.width * CGFloat(p.done) / CGFloat(max(1, p.total)))
                    }
                }
                .frame(width: 220, height: 5)
                if let m = p.nextModule.flatMap(Markets.module), let r = p.nextReading {
                    Text("Als Nächstes: \(r.title) · Modul \(m.number) \(m.title)").font(Theme.sans(12)).foregroundStyle(Theme.mute).lineLimit(1)
                }
            }
            Spacer()
            if let r = p.nextReading {
                Button { model.openItem(model.readingItem(r)); if let m = p.nextModule { openModule(m) } } label: {
                    Text(p.done == 0 ? "Anfangen" : "Weiterlernen").font(Theme.sans(13, weight: .semibold)).foregroundStyle(Theme.bg)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(Theme.fg, in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 14).padding(.horizontal, 16)
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
    }
}

/// One module: number, title, how far you are; expands to its readings and terms
struct ModuleRow: View {
    @Environment(AppModel.self) private var model
    let module: Markets.Module
    let expanded: Bool
    let toggle: () -> Void

    var body: some View {
        let done = module.readings.filter { model.isReadingDone($0.id) }.count
        let total = module.readings.count
        let minutes = module.readings.filter { !model.isReadingDone($0.id) }.reduce(0) { $0 + $1.minutes }
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(module.number)").font(Theme.serif(20, weight: .semibold))
                        .foregroundStyle(done == total ? Theme.good : Theme.accent).frame(width: 22, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(module.title).font(Theme.serif(17, weight: .semibold))
                        Text(module.blurb).font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                    }
                    Spacer()
                    Text(done == total ? "✓ fertig" : "\(done)/\(total) · \(minutes) Min").font(Theme.sans(12))
                        .foregroundStyle(done == total ? Theme.good : Theme.mute)
                    Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.faint)
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(module.readings) { r in ReadingRow(reading: r) }
                    if !module.terms.isEmpty {
                        Text("Begriffe dieses Moduls in den News").font(Theme.sans(11.5, weight: .semibold)).foregroundStyle(Theme.mute)
                            .padding(.top, 12).padding(.bottom, 6)
                        TermChips(terms: module.terms) { model.openTerm($0) }
                    }
                    Text("Am Ende jedes Textes fasst du ihn in eigenen Worten zusammen. Markierte Sätze kannst du im Reader als Karte speichern.")
                        .font(Theme.sans(11.5)).foregroundStyle(Theme.faint).padding(.top, 12)
                }
                .padding(.leading, 34).padding(.bottom, 14)
            }
        }
    }
}

struct ReadingRow: View {
    @Environment(AppModel.self) private var model
    let reading: Markets.Reading
    @State private var hover = false

    var body: some View {
        let item = model.readingItem(reading)
        let done = model.isReadingDone(reading.id)
        HStack(spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : (model.status(reading.id) == .inProgress ? "circle.lefthalf.filled" : "circle"))
                .font(.system(size: 12)).foregroundStyle(done ? Theme.good : Theme.faint)
            Text(reading.title).font(Theme.sans(14)).foregroundStyle(done ? Theme.mute : Theme.fg).lineLimit(1)
            Spacer(minLength: 10)
            if hover && !done {
                Button("Gelernt") { model.setStatus(item, .done) }.buttonStyle(QuietButtonStyle())
            } else {
                Text("\(reading.source) · \(reading.minutes) Min").font(Theme.sans(12)).foregroundStyle(Theme.mute).lineLimit(1)
            }
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { model.openItem(item) }
        .contextMenu { ItemMenu(item: item) }
    }
}

struct TermChips: View {
    let terms: [Markets.Term]
    let tap: (Markets.Term) -> Void

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(terms) { t in
                Button { tap(t) } label: {
                    Text(t.name).font(Theme.sans(11.5))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .overlay(Capsule().strokeBorder(Theme.line))
                        .foregroundStyle(Theme.accent)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A business headline with the terms it touches ("Leitzins → Modul 5")
struct MarketNewsRow: View {
    @Environment(AppModel.self) private var model
    let feed: FeedItem
    let openModule: (Markets.Term) -> Void
    @State private var hover = false

    var body: some View {
        let item = model.learnItem(feed)
        let title = Markets.cleanTitle(feed.title)
        let terms = Markets.terms(in: title + " " + feed.summary.prefix(200))
        let read = model.status(feed.id) == .done || model.isDone(feed.id)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(feed.sourceName.components(separatedBy: " – ").first ?? feed.sourceName)
                if let d = feed.published { Text("· \(d.formatted(.relative(presentation: .named).locale(.de)))") }
                if feed.isPaid { Text("· Abo") }
                Spacer()
                if hover { HoverActions(item: item) }
            }
            .font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
            Text(title).font(Theme.serif(17, weight: .semibold)).foregroundStyle(read ? Theme.mute : Theme.fg)
                .fixedSize(horizontal: false, vertical: true)
            if !terms.isEmpty {
                HStack(spacing: 6) {
                    ForEach(terms) { t in
                        Button { openModule(t) } label: {
                            HStack(spacing: 3) {
                                Text(t.name).font(Theme.sans(11.5, weight: .medium))
                                Text("· Modul \(Markets.module(t.module)?.number ?? 0)").font(Theme.sans(11))
                            }
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Theme.accentSoft, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help("\(t.name): Modul öffnen")
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { model.openItem(item, feed: feed) }
        .contextMenu { ItemMenu(item: item) }
    }
}
