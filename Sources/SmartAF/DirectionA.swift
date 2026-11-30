import SwiftUI
import SmartAFCore

// Direction A "Nur Heute" (docs/ui-spec-a.md): three destinations, few items, a clear end.

/// Top bar: SmartAF · Heute | News | Börse | Bibliothek · ⌘K Suchen
struct TopBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            HStack {
                Text("SmartAF").font(Theme.serif(16, weight: .semibold)).padding(.leading, 78)
                Spacer()
                Button { model.showPalette = true } label: {
                    HStack(spacing: 6) {
                        Text("⌘K").font(Theme.mono(11))
                        Text("Suchen").font(Theme.sans(12.5))
                    }
                    .foregroundStyle(Theme.mute)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.line))
                }
                .buttonStyle(.plain)
                .padding(.trailing, 16)
            }
            HStack(spacing: 2) {
                tab("Heute", .today, dot: false)
                tab("News", .news, dot: model.hasUnreadNews)
                tab("Börse", .markets, dot: false)
                tab("Bibliothek", .library, dot: false)
            }
        }
        .frame(height: 44)
        .background(Theme.bg)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    func tab(_ title: String, _ page: Page, dot: Bool) -> some View {
        let active = model.section == page
        return Button { withAnimation(Motion.fade) { model.page = page } } label: {
            HStack(spacing: 5) {
                Text(title).font(Theme.sans(13, weight: active ? .semibold : .regular))
                if dot { Circle().fill(Theme.amber).frame(width: 5, height: 5) }
            }
            .foregroundStyle(active ? Theme.accent : Theme.mute)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(active ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Heute

struct HeuteView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let topic = Topics.ofDay(model.today)
        let due = model.queue().ids.count
        let main = model.todayMain(topic: topic)
        let extra = model.todayExtras(excluding: main.map { [$0.id] } ?? [])
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.de)).uppercased())
                    .font(Theme.sans(12, weight: .medium)).kerning(0.7).foregroundStyle(Theme.mute)
                Text("Heute").font(Theme.serif(32, weight: .semibold)).padding(.top, 2)
                LearnStrip().padding(.top, 14)

                SectionLabel("Zuerst").padding(.top, 28).padding(.bottom, 8)
                if due > 0 {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(due) Karte\(due == 1 ? "" : "n") wiederholen").font(Theme.sans(14, weight: .semibold))
                            Text("etwa \(max(1, Int((Double(due) * 0.5).rounded()))) Minuten · aus Schicht Habits").font(Theme.sans(12)).foregroundStyle(Theme.mute)
                        }
                        Spacer()
                        Button { model.page = .review } label: {
                            Text("Starten").font(Theme.sans(13, weight: .semibold)).foregroundStyle(Theme.bg)
                                .padding(.horizontal, 14).padding(.vertical, 6)
                                .background(Theme.fg, in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.return, modifiers: .command)
                    }
                    .padding(.vertical, 14).padding(.horizontal, 16)
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
                } else {
                    Text("Keine Karten fällig – gut gemacht.").font(Theme.serif(15)).foregroundStyle(Theme.mute)
                }

                SectionLabel("Heute lesen").padding(.top, 28).padding(.bottom, 10)
                if let m = main { MainRead(item: m) } else {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Suche etwas für heute …").foregroundStyle(Theme.mute) }
                }

                if !extra.isEmpty {
                    SectionLabel("Falls noch Zeit ist").padding(.top, 28).padding(.bottom, 4)
                    VStack(spacing: 0) {
                        ForEach(extra) { f in
                            Divider().overlay(Theme.line)
                            CalmRow(item: model.learnItem(f), feed: f, meta: model.metaLine(f))
                        }
                        Divider().overlay(Theme.line)
                    }
                }

                Text("Nach diesen drei Dingen ist für heute Schluss.")
                    .font(Theme.serif(15).italic()).foregroundStyle(Theme.mute).padding(.top, 30)
            }
            .padding(.top, 18).padding(.bottom, 40)
            .frame(width: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task {
            if model.discoveries[topic.id] == nil { await model.discover(topic) }
            await model.loadAllFeeds()
        }
    }
}

/// Learning first: today's goal, "Weiterlesen" (what you started) and the 10-minute session
struct LearnStrip: View {
    @Environment(AppModel.self) private var model
    static let goal = 3

    var body: some View {
        let learned = model.learnedToday
        let cont = model.progress.items.values.filter { $0.status == .inProgress && $0.topicId != "news" }.max { $0.updatedAt < $1.updatedAt }
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(learned >= Self.goal ? "Heute gelernt: \(learned) ✓" : "Heute gelernt: \(learned) von \(Self.goal)")
                    .font(Theme.sans(13, weight: .semibold)).foregroundStyle(learned >= Self.goal ? Theme.good : Theme.fg)
                HStack(spacing: 4) {
                    ForEach(0..<Self.goal, id: \.self) { i in
                        Circle().fill(i < learned ? Theme.good : Theme.line).frame(width: 8, height: 8)
                    }
                }
            }
            HStack(spacing: 8) {
                if let c = cont {
                    stripButton("Weiterlesen", c.title) { model.openItem(c) }
                }
                stripButton("10 Minuten", "Karten, ein Highlight, ein kurzer Text") { model.startTenMinutes() }
            }
        }
    }

    func stripButton(_ title: String, _ sub: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Theme.sans(13, weight: .semibold)).foregroundStyle(Theme.accent)
                Text(sub).font(Theme.sans(11.5)).foregroundStyle(Theme.mute).lineLimit(1)
            }
            .frame(maxWidth: 240, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The one article of the day: serif title, original extract, meta line
struct MainRead: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem
    @State private var hover = false

    var body: some View {
        let extract = model.extract(for: item)
        VStack(alignment: .leading, spacing: 8) {
            Text(item.title).font(Theme.serif(24, weight: .semibold))
            if !extract.isEmpty {
                Text(extract).font(Theme.serif(16)).lineSpacing(16 * 0.55 - 4).foregroundStyle(Theme.mute).lineLimit(7)
            }
            HStack(spacing: 6) {
                Text(model.metaLine(item)).font(Theme.sans(12)).foregroundStyle(Theme.mute)
                TrustBadge(item: item)
                if let s = model.stars(for: item) {
                    Text("·").foregroundStyle(Theme.mute)
                    Text("★").foregroundStyle(Theme.amber)
                    Text(Signal.label(s)).font(Theme.sans(12)).foregroundStyle(Theme.mute)
                }
                Spacer()
                if hover { HoverActions(item: item) }
            }
            .font(Theme.sans(12))
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { model.openItem(item) }
        .contextMenu { ItemMenu(item: item) }
    }
}

/// Hairline row: title left, meta right; actions on hover / context menu
struct CalmRow: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem
    var feed: FeedItem? = nil
    let meta: String
    var titleFont: Font = Theme.sans(14)
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            Text(item.title).font(titleFont).lineLimit(2)
            Spacer(minLength: 12)
            if hover { HoverActions(item: item) } else {
                HStack(spacing: 8) {
                    TrustBadge(item: item, feed: feed)
                    Text(meta).font(Theme.sans(12)).foregroundStyle(Theme.mute).lineLimit(1)
                }
            }
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { model.openItem(item, feed: feed) }
        .contextMenu { ItemMenu(item: item) }
    }
}

struct HoverActions: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem
    var body: some View {
        HStack(spacing: 2) {
            Button("Später") { model.setStatus(item, .queued) }.disabled(model.status(item.id) == .queued)
            Button(model.doneLabel(item)) { model.setStatus(item, .done) }.disabled(model.status(item.id) == .done)
            Button("Ausblenden") { model.setStatus(item, .dropped) }
        }
        .buttonStyle(QuietButtonStyle())
    }
}

struct ItemMenu: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem
    var body: some View {
        Button("Öffnen") { model.openItem(item) }
        Button("Später") { model.setStatus(item, .queued) }
        Button(model.doneLabel(item)) { model.setStatus(item, .done) }
        Button("Ausblenden") { model.setStatus(item, .dropped) }
        if item.topicId == "news" {
            Button(model.isPinned(item.id) ? "Nicht mehr anpinnen" : "Als zeitloses Wissen anpinnen") { model.setPinned(item, !model.isPinned(item.id)) }
        }
        Divider()
        Button("Kontrast") { model.selected = item; model.contrastQuery = nil; model.openContrast() }
    }
}

// MARK: News

struct NewsBriefView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let brief = model.newsBrief()
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.de)).uppercased())
                            .font(Theme.sans(12, weight: .medium)).kerning(0.7).foregroundStyle(Theme.mute)
                        Text("News").font(Theme.serif(32, weight: .semibold))
                    }
                    Spacer()
                    Text("Stand \(brief.updated.formatted(date: .omitted, time: .shortened)) · etwa \(brief.minutes) Min")
                        .font(Theme.sans(12)).foregroundStyle(Theme.mute).padding(.bottom, 6)
                }

                SectionLabel("Das Wichtigste heute").padding(.top, 28).padding(.bottom, 4)
                if brief.stories.isEmpty {
                    Text("Noch keine Meldungen geladen.").font(Theme.serif(15)).foregroundStyle(Theme.mute).padding(.vertical, 12)
                }
                ForEach(Array(brief.stories.enumerated()), id: \.element.id) { i, c in
                    Divider().overlay(Theme.line)
                    StoryRow(cluster: c, lead: i == 0)
                }
                if !brief.stories.isEmpty { Divider().overlay(Theme.line) }

                if !brief.background.isEmpty {
                    SectionLabel("Hintergrund").padding(.top, 28).padding(.bottom, 4)
                    ForEach(brief.background) { f in
                        Divider().overlay(Theme.line)
                        CalmRow(item: model.learnItem(f), feed: f, meta: model.metaLine(f))
                    }
                    Divider().overlay(Theme.line)
                }

                HStack(spacing: 6) {
                    Text("✓").foregroundStyle(Theme.accent)
                    Text("Du bist auf dem Stand. Neue Meldungen kommen morgen früh.").foregroundStyle(Theme.mute)
                }
                .font(Theme.serif(15).italic()).padding(.top, 30)

                Button("Alle Meldungen →") { model.page = .allNews }.buttonStyle(QuietButtonStyle()).padding(.top, 14).padding(.leading, -8)
            }
            .padding(.top, 18).padding(.bottom, 40)
            .frame(width: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task { await model.loadAllFeeds() }
        .onAppear { model.markNewsSeen() }
    }
}

struct StoryRow: View {
    @Environment(AppModel.self) private var model
    let cluster: StoryClusters.Cluster
    let lead: Bool
    @State private var hover = false

    var body: some View {
        let f = cluster.main
        let item = model.learnItem(f)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(ContrastRanking.outlet(f.sourceName) == ContrastRanking.outlet(f.sourceName) ? (f.sourceName.components(separatedBy: " – ").first ?? f.sourceName) : f.sourceName)
                if let d = f.published { Text("· \(d.formatted(date: .omitted, time: .shortened))") }
                if cluster.outlets.count > 1 { Text("· \(cluster.outlets.count) Quellen") }
                TrustBadge(item: item, feed: f, outlets: cluster.outlets.count).padding(.leading, 2)
                if let until = model.validUntil(f) { Text("· aktuell bis \(until)").foregroundStyle(Theme.amber) }
                Spacer()
                if hover { HoverActions(item: item) }
            }
            .font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
            Text(f.title).font(Theme.serif(lead ? 24 : 19, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            if lead, !f.summary.isEmpty {
                Text(f.summary).font(Theme.serif(15)).foregroundStyle(Theme.mute).lineLimit(4)
            }
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { model.openItem(item, feed: f) }
        .contextMenu { ItemMenu(item: item) }
    }
}

// MARK: Bibliothek

struct LibraryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Bibliothek").font(Theme.serif(32, weight: .semibold)).padding(.bottom, 8)
                group("Lernen", [
                    ("Wiederholen", "\(model.queue().ids.count) fällig", .review),
                    ("Karten", "\(model.cards.count)", .allCards),
                    ("Meine Liste", "\(model.listItems([.queued, .inProgress]).count)", .myList),
                    ("Highlights", "\(Highlights.visible(model.progress.highlights).count)", .highlights),
                    ("Glossar", "\(Glossary.visible(model.progress.glossary).count)", .glossary),
                    ("Rückblick", "", .recap),
                ])
                group("Entdecken", [
                    ("Inbox", "\(model.inboxItems().count)", .inbox),
                    ("Alle Meldungen", "", .allNews),
                    ("Audio-Briefing", "", .briefing),
                    ("Wissens-Graph", "", .graph),
                ])
                SectionLabel("Themen").padding(.top, 28).padding(.bottom, 4)
                ForEach(Topics.all) { t in
                    Divider().overlay(Theme.line)
                    row("\(t.emoji)  \(t.name)", "", t.id == Markets.topicId ? .markets : .topic(t.id))
                }
                Divider().overlay(Theme.line)
                group("Einstellungen", [
                    ("Quellen verwalten", "", .settings),
                    ("Einstellungen", "", .settings),
                ])
            }
            .padding(.top, 18).padding(.bottom, 40)
            .frame(width: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    func group(_ title: String, _ rows: [(String, String, Page)]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(title).padding(.top, 28).padding(.bottom, 4)
            ForEach(rows, id: \.0) { r in
                Divider().overlay(Theme.line)
                row(r.0, r.1, r.2)
            }
            Divider().overlay(Theme.line)
        }
    }

    func row(_ title: String, _ meta: String, _ page: Page) -> some View {
        Button {
            if title == "Quellen verwalten" { model.openSettings(tab: "sources", topic: "") } else { model.page = page }
        } label: {
            HStack {
                Text(title).font(Theme.sans(14))
                Spacer()
                Text(meta).font(Theme.sans(12)).foregroundStyle(Theme.mute)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.faint)
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
