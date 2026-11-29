import SwiftUI
import SmartAFCore

struct TodayView: View {
    @Environment(AppModel.self) private var model
    /// "Trotzdem weiter" after the daily cap, only for that day
    @AppStorage("continueDay") private var continueDay = ""

    var body: some View {
        let topic = Topics.ofDay(model.today)
        let q = model.queue()
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header(q: q)

                let back = model.resurfacing
                if !back.isEmpty {
                    SectionTitle("Wiederentdecken", subtitle: "Deine Highlights und Angefangenes – nach 3, 10 und 30 Tagen")
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(back) { ResurfaceCard(entry: $0) }
                    }
                }

                if model.capReached && continueDay != model.today {
                    EnoughForToday(learned: model.learnedToday, onContinue: { continueDay = model.today })
                } else {
                SectionTitle("Entdeckung des Tages", subtitle: "\(topic.emoji) Heute: \(topic.name)")
                DiscoveryCard(topic: topic)

                let picks = model.dailyPicks(budget: model.settings.timeBudget)
                HStack(alignment: .bottom) {
                    SectionTitle("Dein Tag", subtitle: "Ausgewählt aus deinen Quellen – quer durch verschiedene Themen")
                    Spacer()
                    TimePicker()
                }
                if picks.isEmpty {
                    Text(model.settings.timeBudget == .any ? "Die Quellen werden noch geladen …" : "Nichts Neues, das in \(model.settings.timeBudget.label) passt.")
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(picks) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                if let t = model.topicOf(item) {
                                    Text("\(t.emoji) \(t.name)").font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.faint).padding(.leading, 12).padding(.top, 6)
                                }
                                QueueRow(item: item)
                            }
                        }
                    }
                    if model.aiActive { CuratorNote() }
                }
                }

                if let f = model.featured {
                    if let a = f.article {
                        SectionTitle(model.settings.preferGerman ? "Artikel des Tages" : "Today's featured article",
                                     subtitle: "Von der Wikipedia-Community ausgewählt und geprüft")
                        ArticleCard(article: a)
                    }
                    if !f.onThisDay.isEmpty {
                        SectionTitle("Heute vor …", subtitle: "Ereignisse an diesem Datum")
                        OnThisDayList(events: Array(f.onThisDay.shuffledStable(seed: model.today).prefix(3)))
                    }
                    if let img = f.imageURL, let url = URL(string: img) {
                        SectionTitle("Bild des Tages", subtitle: f.imageCredit.map { "Foto: \($0)" })
                        VStack(alignment: .leading, spacing: 8) {
                            AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { Color.secondary.opacity(0.1).frame(height: 200) }
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .frame(maxHeight: 360)
                            if let t = f.imageTitle { Text(t).font(.callout).foregroundStyle(.secondary) }
                        }
                    }
                }

                let videos = model.items(for: topic, videos: true).filter { !model.isDone($0.id) }
                if let v = videos.first {
                    SectionTitle("Neues Video", subtitle: v.sourceName)
                    QueueRow(item: v)
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 22)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Heute")
        .task(id: model.settings.timeBudget) {
            if model.settings.timeBudget != .any {
                model.loadDurations(for: model.feedItems.values.flatMap { $0 }.filter { $0.isVideo && model.status($0.id) == .new })
            }
        }
        .task {
            if model.featured == nil { await model.loadFeatured() }
            if model.discoveries[topic.id] == nil { await model.discover(topic) }
            await model.loadFeeds(for: topic)
            await model.loadAllFeeds()
        }
    }

    @ViewBuilder func header(q: SRS.Queue) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Heute").font(Theme.serif(26, weight: .semibold))
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.de))).font(Theme.sans(12.5, weight: .medium)).foregroundStyle(Theme.fg.opacity(0.8))
                let learned = model.progress.perDay[model.today] ?? 0
                let streak = model.progress.streak(today: model.today)
                Text(learned == 0 ? "Noch nichts Neues heute – unten wartet etwas."
                     : "Heute schon \(learned) neue Sache\(learned == 1 ? "" : "n") gelernt\(streak > 1 ? " · 🔥 \(streak) Tage in Folge" : "")")
                    .font(Theme.sans(13)).foregroundStyle(Theme.mute)
            }
            Spacer()
            Button { model.page = .review } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(q.ids.count)").font(Theme.serif(28, weight: .semibold)).foregroundStyle(q.ids.isEmpty ? Theme.faint : Theme.accent)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(q.ids.count == 1 ? "Karte fällig" : "Karten fällig").font(Theme.sans(12.5, weight: .semibold)).foregroundStyle(Theme.fg)
                        Text("Wiederholen →").font(Theme.sans(11)).foregroundStyle(Theme.mute)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .raisedCard(10)
            }
            .buttonStyle(.plain)
            .disabled(q.ids.isEmpty)
        }
    }
}

/// One "Wiederentdecken" entry: Behalten / Archivieren / open
struct ResurfaceCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL
    let entry: Resurfacing.Entry

    var body: some View {
        let jump = Jump(model: model, openWindow: openWindow, openURL: openURL)
        VStack(alignment: .leading, spacing: 8) {
            switch entry.kind {
            case .highlight(let h):
                Label(h.itemTitle, systemImage: "highlighter").font(.caption.bold()).foregroundStyle(.secondary).lineLimit(1)
                if !h.quote.isEmpty {
                    Text("„\(h.quote)“").padding(.leading, 10).overlay(alignment: .leading) { Rectangle().fill(.yellow).frame(width: 3) }
                }
                Text(h.note).foregroundStyle(.secondary)
                buttons(open: ("Zur Stelle", { jump.highlight(h) }))
            case .item(let it):
                Label(it.status == .inProgress ? "Angefangen" : "Auf deiner Liste", systemImage: MyListView.icon(it.format))
                    .font(.caption.bold()).foregroundStyle(.secondary)
                Text(it.title).font(.headline)
                HStack(spacing: 6) {
                    Text(it.source)
                    if let m = it.durationMinutes { Text("· \(m) min") }
                }
                .font(.caption).foregroundStyle(.secondary)
                buttons(open: ("Weitermachen", { jump.item(it) }))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raisedCard(12)
    }

    @ViewBuilder func buttons(open: (String, () -> Void)) -> some View {
        HStack {
            Button(open.0, systemImage: "arrow.up.right.square", action: open.1)
            Button("Behalten", systemImage: "arrow.clockwise") { model.keep(entry) }
                .help(entry.state.stage + 1 < Resurfacing.intervals.count
                      ? "Kommt in \(Resurfacing.intervals[entry.state.stage + 1]) Tagen wieder" : "Danach nicht mehr")
            Button("Archivieren", systemImage: "archivebox") { model.archive(entry) }
        }
        .controlSize(.small)
    }
}

/// Shown on Heute once the daily cap is reached
struct EnoughForToday: View {
    @Environment(AppModel.self) private var model
    let learned: Int
    let onContinue: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Heute reicht's 🎉").font(.title2.bold())
            Text("Du hast heute schon \(learned) neue Dinge gelernt. Lieber wenig und behalten als viel und vergessen – deine Karten und „Meine Liste“ warten trotzdem.")
                .foregroundStyle(.secondary)
            HStack {
                Button("Trotzdem weiter", action: onContinue)
                Button("Tageslimit ändern") { model.openSettings(tab: "general") }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.green.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct SectionTitle: View {
    let title: String
    let subtitle: String?
    init(_ title: String, subtitle: String? = nil) { self.title = title; self.subtitle = subtitle }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Theme.serif(20, weight: .semibold))
            if let subtitle { Text(subtitle).font(Theme.sans(12.5)).foregroundStyle(Theme.mute) }
        }
        .padding(.top, 6)
    }
}

/// A fresh important Wikipedia article for a topic, with "next", "learned" and "save as card".
struct DiscoveryCard: View {
    @Environment(AppModel.self) private var model
    let topic: Topic

    var body: some View {
        Group {
            if let a = model.discoveries[topic.id] {
                ArticleCard(article: a, topic: topic, onNext: { Task { await model.discover(topic) } })
            } else if model.loadingDiscovery.contains(topic.id) {
                HStack { ProgressView(); Text("Suche einen Artikel, den du noch nicht kennst …").foregroundStyle(.secondary) }
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                VStack(spacing: 8) {
                    Text(model.discoveryError[topic.id] ?? "Noch nichts geladen.").foregroundStyle(.secondary)
                    Button("Etwas entdecken") { Task { await model.discover(topic) } }
                }
                .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
    }
}

struct ArticleCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow
    let article: ArticleSummary
    var topic: Topic? = nil
    var onNext: (() -> Void)? = nil
    @State private var saved = false
    @State private var hover = false

    var body: some View {
        let learn = model.learnItem(article, topic: topic)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(article.displayTitle).font(Theme.serif(22, weight: .semibold))
                    if let d = article.description { Text(d).font(Theme.sans(12.5)).foregroundStyle(Theme.mute) }
                    Text(article.extract).font(Theme.serif(15.5)).lineSpacing(4).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 600, alignment: .leading)
                }
                Spacer(minLength: 0)
                if let t = article.thumbnail, let url = URL(string: t) {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Theme.line }
                        .frame(width: 120, height: 120).clipShape(RoundedRectangle(cornerRadius: 8)).hairline(8)
                }
            }
            HStack(spacing: 4) {
                Text("Wikipedia (\(article.lang)) · CC BY-SA").font(Theme.sans(11)).foregroundStyle(Theme.faint)
                Spacer()
                if hover || model.selected?.id == learn.id {
                    Button("Lesen") { model.openReader(learn) }.buttonStyle(PrimaryPillStyle())
                    ItemActions(item: learn)
                    if model.isConnected {
                        Button(saved ? "In der Inbox" : "Als Karte merken") {
                            Task { saved = await model.saveToInbox(text: "\(article.displayTitle) – \(article.description ?? "")", url: article.url, isVideo: false) }
                        }
                        .disabled(saved)
                    }
                }
                if let onNext { Button("Anderer Artikel ↻", action: onNext) }
            }
            .frame(minHeight: 26)
        }
        .padding(18)
        .raisedCard(12)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { model.selected = learn; model.selectedFeed = nil }
        .onTapGesture(count: 2) { model.openReader(learn) }
        .onChange(of: article.id) { saved = false }
    }
}

struct OnThisDayList: View {
    @Environment(\.openURL) private var openURL
    let events: [OnThisDay]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(events) { e in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(String(e.year)).font(.headline.monospacedDigit()).frame(width: 52, alignment: .trailing)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.text)
                        if let a = e.article, let u = URL(string: a.url) {
                            Button(a.displayTitle) { openURL(u) }.buttonStyle(.link).font(.callout)
                        }
                    }
                }
            }
        }
        .padding(16)
        .raisedCard(14)
    }
}

extension Array {
    /// Same order for the whole day
    func shuffledStable(seed: String) -> [Element] {
        var gen = SeededGenerator(seed: UInt64(truncatingIfNeeded: seed.hashValueStable))
        return shuffled(using: &gen)
    }
}

extension String {
    var hashValueStable: Int { unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) } }
}

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
}
