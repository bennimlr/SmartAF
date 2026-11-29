import SwiftUI
import SmartAFCore

extension AppModel {
    /// How many outlets report the same story as this news item (nil for non-news)
    func outletsReporting(_ id: String) -> Int? {
        let key = trustKey
        if let c = coverageCache, c.key == key { return c.map[id] }
        var map: [String: Int] = [:]
        for c in StoryClusters.build(newsItems(), labels: aiActive ? labels : [:], minOutlets: 1, limit: 2000) {
            for f in c.items { map[f.id] = c.outlets.count }
        }
        coverageCache = (key, map)
        return map[id]
    }

    func trust(_ item: LearnItem, feed: FeedItem? = nil, outlets: Int? = nil, primaryLinks: [String]? = nil) -> TrustScore.Result {
        let f = feed ?? feedItems.values.joined().first { $0.id == item.id }
        let mine = Ratings.average(progress.ratings, source: item.source)
        return TrustScore.compute(.init(source: item.source, title: item.title, link: item.url, summary: f?.summary ?? "",
                                        topicId: item.topicId, outletsReporting: outlets ?? outletsReporting(item.id),
                                        primaryLinks: primaryLinks, myAverage: mine?.average, myCount: mine?.count ?? 0))
    }
}

/// 1–5 dots next to the source plus a tiny left/right scale. Low scores turn amber (marked, never hidden).
/// Click: why the score is what it is, and where the numbers come from.
struct TrustBadge: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem
    var feed: FeedItem? = nil
    var outlets: Int? = nil
    var primaryLinks: [String]? = nil
    @State private var open = false

    var body: some View {
        let r = model.trust(item, feed: feed, outlets: outlets, primaryLinks: primaryLinks)
        let lean = TrustScore.leaning(source: item.source, topicId: item.topicId)
        Button { open.toggle() } label: {
            HStack(spacing: 6) {
                TrustDots(result: r)
                if case let .rated(v, _, _) = lean { LeaningMini(value: v) }
            }
            .padding(.vertical, 3).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(r.isLow ? "Niedriger Vertrauenswert – klicken für Details" : "Vertrauen \(r.label) von 5 – klicken für Details")
        .popover(isPresented: $open, arrowEdge: .bottom) { TrustDetail(item: item, result: r, leaning: lean).environment(model) }
    }
}

struct TrustDots: View {
    let result: TrustScore.Result
    var size: CGFloat = 5

    var body: some View {
        let color = result.isLow ? Theme.amber : Theme.mute
        HStack(spacing: 2.5) {
            ForEach(1...5, id: \.self) { n in
                Circle()
                    .fill(n <= result.dots ? color : Color.clear)
                    .overlay(Circle().strokeBorder(n <= result.dots ? color : Theme.faint, lineWidth: 0.8))
                    .frame(width: size, height: size)
            }
        }
        .opacity(result.thinData ? 0.6 : 1)
        .accessibilityLabel("Vertrauen \(result.dots) von 5")
    }
}

/// 24 px hairline with a marker: left … right
struct LeaningMini: View {
    let value: Double
    var width: CGFloat = 24

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(Theme.faint).frame(width: width, height: 1)
            Rectangle().fill(Theme.faint).frame(width: 1, height: 5).offset(x: width / 2 - 0.5)
            Circle().fill(Theme.mute).frame(width: 5, height: 5)
                .offset(x: (value + 1) / 2 * (width - 5))
        }
        .frame(width: width, height: 6)
        .accessibilityLabel("Ausrichtung \(TrustScore.germanLabel(value))")
    }
}

struct TrustDetail: View {
    let item: LearnItem
    let result: TrustScore.Result
    let leaning: TrustScore.LeaningState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(result.outlet?.name ?? (item.source.components(separatedBy: " – ").first ?? item.source))
                    .font(Theme.serif(17, weight: .semibold))
                Spacer()
                TrustDots(result: result, size: 7)
                Text(result.label).font(Theme.sans(12)).foregroundStyle(Theme.mute)
            }
            if result.isLow {
                Text("Niedriger Wert: hier lieber eine zweite Quelle lesen. Die Meldung bleibt sichtbar.")
                    .font(Theme.sans(12)).foregroundStyle(Theme.amber)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("VERTRAUEN").font(Theme.sans(10.5)).kerning(0.8).foregroundStyle(Theme.mute)
                ForEach(result.reasons, id: \.self) { r in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(r.text).font(Theme.sans(12.5)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 6)
                        if abs(r.delta) >= 0.05 {
                            Text((r.delta > 0 ? "+" : "−") + Signal.label(abs(r.delta)))
                                .font(Theme.mono(11)).foregroundStyle(r.delta > 0 ? Theme.good : Theme.amber)
                        }
                    }
                }
                if result.thinData {
                    Text("Wenig Daten: deine Sterne am Ende jedes Beitrags zählen hier mit.")
                        .font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("POLITISCHE AUSRICHTUNG").font(Theme.sans(10.5)).kerning(0.8).foregroundStyle(Theme.mute)
                switch leaning {
                case let .rated(v, label, basis):
                    LeaningScale(value: v)
                    Text("\(label) – laut \(basis?.label ?? "externer Einstufung")").font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
                        .fixedSize(horizontal: false, vertical: true)
                case .unrated:
                    LeaningScale(value: nil)
                    Text("Noch nicht eingestuft. Es gibt keinen erfundenen Wert.").font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
                case .unpolitical:
                    Text("Unpolitische Quelle (Wissenschaft, Erklärstück, Nachschlagewerk)").font(Theme.sans(12)).foregroundStyle(Theme.mute)
                }
            }

            let links = sources
            if !links.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("QUELLEN").font(Theme.sans(10.5)).kerning(0.8).foregroundStyle(Theme.mute)
                    ForEach(links, id: \.url) { b in
                        if let u = URL(string: b.url) {
                            Link(b.label, destination: u).font(Theme.sans(11.5))
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 340, alignment: .leading)
        .background(Theme.bg)
    }

    var sources: [OutletBasis] {
        var seen = Set<String>()
        var out = result.reasons.compactMap(\.basis)
        if case let .rated(_, _, b?) = leaning { out.append(b) }
        return out.filter { seen.insert($0.url).inserted }
    }
}

/// links · mitte-links · Mitte · mitte-rechts · rechts, with a marker (none when unrated)
struct LeaningScale: View {
    let value: Double?

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.line).frame(height: 2).frame(maxHeight: .infinity)
                    ForEach(0..<5) { i in
                        Rectangle().fill(Theme.faint).frame(width: 1, height: 6)
                            .offset(x: CGFloat(i) / 4 * (g.size.width - 1))
                            .frame(maxHeight: .infinity)
                    }
                    if let v = value {
                        Circle().fill(Theme.fg).frame(width: 9, height: 9)
                            .offset(x: (v + 1) / 2 * (g.size.width - 9))
                            .frame(maxHeight: .infinity)
                    }
                }
            }
            .frame(height: 10)
            HStack {
                Text("links"); Spacer(); Text("Mitte"); Spacer(); Text("rechts")
            }
            .font(Theme.sans(10)).foregroundStyle(Theme.mute)
        }
    }
}
