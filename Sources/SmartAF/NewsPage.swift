import SwiftUI
import SmartAFCore

/// News: Top-Themen (stories covered by several outlets) and sections by Ressort, or a time view.
/// Pure noise (sport results, weather, crime briefs – learning value 0) is hidden by default.
struct NewsPage: View {
    @Environment(AppModel.self) private var model
    @AppStorage("newsOnlyWorthwhile") private var onlyWorthwhile = true
    @AppStorage("newsByTime") private var byTime = false
    @State private var showNoise = false
    @State private var expanded: Set<String> = []
    @State private var collapsed: Set<String> = []
    @State private var showAll: Set<String> = []

    var body: some View {
        let all = model.newsItems().filter { model.passesQuickFilters($0) && model.fits($0, model.settings.timeBudget) }
        let noise = all.filter { model.isNoise($0) }
        let items = (onlyWorthwhile && !showNoise) ? all.filter { !model.isNoise($0) } : all
        let clusters = model.topStories(items)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("News").font(Theme.serif(26, weight: .semibold))
                        Text("\(items.count) Meldungen · \(clusters.count) Top-Themen").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                    }
                    Spacer()
                    Picker("", selection: $byTime) { Text("Nach Thema").tag(false); Text("Nach Zeit").tag(true) }
                        .pickerStyle(.segmented).frame(width: 210).labelsHidden()
                }
                HStack(spacing: 10) {
                    Toggle("Nur Lohnendes", isOn: $onlyWorthwhile).toggleStyle(.switch).controlSize(.small)
                    if onlyWorthwhile && !noise.isEmpty {
                        Button(showNoise ? "\(noise.count) wieder ausblenden" : "\(noise.count) ausgeblendet · zeigen") { showNoise.toggle() }
                            .buttonStyle(.plain).font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
                            .help("Sport-Ergebnisse, Wetter, Polizeimeldungen u. Ä. (Lernwert 0)")
                    }
                    Spacer()
                    TimePicker()
                }
                if byTime { timeView(items) } else { topicView(items, clusters) }
            }
            .padding(.horizontal, 32).padding(.vertical, 18)
            .frame(maxWidth: 840, alignment: .leading).frame(maxWidth: .infinity)
        }
    }

    // MARK: by topic

    @ViewBuilder func topicView(_ items: [FeedItem], _ clusters: [StoryClusters.Cluster]) -> some View {
        if !clusters.isEmpty {
            Text("Top-Themen").font(Theme.serif(19, weight: .semibold)).padding(.top, 4)
            ForEach(clusters) { c in clusterCard(c) }
        }
        let inClusters = Set(clusters.flatMap { $0.items.map(\.id) })
        let rest = items.filter { !inClusters.contains($0.id) }
        let grouped = Dictionary(grouping: rest) { model.ressort($0) }
        ForEach(Ressort.allCases, id: \.self) { r in
            if let list = grouped[r], !list.isEmpty {
                let key = r.rawValue
                let isCollapsed = collapsed.contains(key)
                Button { withAnimation(Motion.fade) { if isCollapsed { collapsed.remove(key) } else { collapsed.insert(key) } } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isCollapsed ? "chevron.right" : "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.faint)
                        Text(r.rawValue).font(Theme.sans(14, weight: .semibold))
                        Text("\(list.count)").font(Theme.mono(11)).foregroundStyle(Theme.faint)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                if !isCollapsed {
                    let sorted = list.sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }
                    let shown = showAll.contains(key) ? sorted : Array(sorted.prefix(5))
                    VStack(spacing: 1) { ForEach(shown) { NewsRow(item: $0) } }
                    if sorted.count > 5 {
                        Button(showAll.contains(key) ? "weniger" : "alle \(sorted.count) anzeigen") {
                            if showAll.contains(key) { showAll.remove(key) } else { showAll.insert(key) }
                        }
                        .buttonStyle(.plain).font(Theme.sans(11.5)).foregroundStyle(Theme.accent)
                    }
                }
            }
        }
        if items.isEmpty { empty }
    }

    func clusterCard(_ c: StoryClusters.Cluster) -> some View {
        let open = expanded.contains(c.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.main.title).font(Theme.sans(15, weight: .semibold)).lineLimit(2)
                    if !c.main.summary.isEmpty { Text(QueueRow.firstSentence(c.main.summary)).font(Theme.serif(13)).foregroundStyle(Theme.mute).lineLimit(1) }
                    HStack(spacing: 6) {
                        Text("\(c.outlets.count) Quellen").font(Theme.sans(11.5, weight: .semibold))
                        ForEach(Array(Set(c.items.map(\.sourceName))).sorted().prefix(6), id: \.self) { s in
                            Text(SourceChip.abbreviation(source: s, isVideo: false, isPodcast: false)).font(Theme.sans(9.5, weight: .bold)).foregroundStyle(Theme.mute)
                                .padding(.horizontal, 5).padding(.vertical, 2).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
                        }
                        if let d = c.freshest { Text("· \(d.formatted(.relative(presentation: .named).locale(.de)))").font(Theme.sans(11)).foregroundStyle(Theme.faint) }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Button("Kontrast") { model.select(c.main); model.contrastQuery = nil; model.openContrast() }
                        .controlSize(.small).foregroundStyle(Theme.amber)
                    Button { withAnimation(Motion.fade) { if open { expanded.remove(c.id) } else { expanded.insert(c.id) } } } label: {
                        Text(open ? "zuklappen" : "\(c.items.count) Artikel").font(Theme.sans(11))
                    }
                    .buttonStyle(.plain).foregroundStyle(Theme.accent)
                }
            }
            if open { VStack(spacing: 1) { ForEach(c.items) { NewsRow(item: $0) } } }
        }
        .padding(14).raisedCard(10)
        .contentShape(Rectangle())
        .onTapGesture { model.select(c.main) }
    }

    // MARK: by time

    @ViewBuilder func timeView(_ items: [FeedItem]) -> some View {
        let grouped = Dictionary(grouping: items) { DayBucket.of($0.published) }
        ForEach(DayBucket.allCases, id: \.self) { b in
            if let list = grouped[b], !list.isEmpty {
                HStack(spacing: 6) {
                    Text(b.rawValue).font(Theme.sans(14, weight: .semibold))
                    Text("\(list.count)").font(Theme.mono(11)).foregroundStyle(Theme.faint)
                }
                .padding(.top, 8)
                VStack(spacing: 1) {
                    ForEach(list.sorted { ($0.published ?? .distantPast) > ($1.published ?? .distantPast) }) { NewsRow(item: $0) }
                }
            }
        }
        if items.isEmpty { empty }
    }

    var empty: some View {
        Text("Keine aktuellen Meldungen.").font(Theme.serif(15)).foregroundStyle(Theme.mute).frame(maxWidth: .infinity, minHeight: 120)
    }
}

/// Compact news row: outlet chip, title, one-line teaser, time, length, Abo; actions on hover
struct NewsRow: View {
    @Environment(AppModel.self) private var model
    let item: FeedItem
    @State private var hover = false

    var body: some View {
        let selected = model.selectedFeed?.id == item.id
        let learn = model.learnItem(item)
        HStack(alignment: .center, spacing: 10) {
            Text(SourceChip.abbreviation(source: item.sourceName, isVideo: item.isVideo, isPodcast: item.isPodcast))
                .font(Theme.sans(9.5, weight: .bold)).foregroundStyle(Theme.mute)
                .frame(width: 30, height: 22).background(Theme.side, in: RoundedRectangle(cornerRadius: 5))
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(Theme.sans(13.5, weight: .medium)).lineLimit(1)
                if !item.summary.isEmpty { Text(item.summary).font(Theme.serif(12)).foregroundStyle(Theme.mute).lineLimit(1) }
            }
            Spacer(minLength: 8)
            if hover || selected {
                HStack(spacing: 6) {
                    Button("Lesen") { if item.isVideo { model.openVideo(learn, feed: item) } else { model.openReader(learn, feed: item) } }
                    Button("Später") { model.setStatus(learn, .queued) }.disabled(model.status(item.id) != .new)
                    Button("Kontrast") { model.select(item); model.contrastQuery = nil; model.openContrast() }
                }
                .controlSize(.mini)
            } else {
                if item.isPaid { AboBadge() }
                if let m = model.minutes(item) { Text("\(m.minutes) Min").font(Theme.sans(10.5)).foregroundStyle(Theme.faint) }
                if let d = item.published { Text(d.formatted(date: .omitted, time: .shortened)).font(Theme.mono(10.5)).foregroundStyle(Theme.faint) }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(selected ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { model.select(item) }
        .onTapGesture(count: 2) { if item.isVideo { model.openVideo(learn, feed: item) } else { model.openReader(learn, feed: item) } }
        .opacity(model.status(item.id) == .done ? 0.55 : 1)
    }
}
