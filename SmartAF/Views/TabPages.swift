import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news
    @Environment(LearnStore.self) private var learn

    var body: some View {
        TimelineView(.everyMinute) { context in
            let hour = Calendar.current.component(.hour, from: context.date)
            let top = news.top(NewsFilter(), limit: 4)
            PageScaffold(kicker: Greeting.dateLine(context.date), title: Greeting.text(hour: hour)) {
                if let theme = top.first(where: { $0.outletIDs.count >= 3 }) ?? top.first {
                    DailyTopic(story: theme)
                }
                SectionHeader(title: "Top-Meldungen")
                if top.isEmpty {
                    Text(news.phase == .loading ? "Meldungen werden geladen …" : "Keine Meldungen geladen.").font(Theme.sans(13)).foregroundStyle(Theme.mute)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], alignment: .leading, spacing: 24) {
                        ForEach(top) { s in Button { model.open(story: s) } label: { TopCard(story: s) }.buttonStyle(.plain).accessibilityIdentifier("heute-meldung") }
                    }
                }
                ReadLaterSection()
                TermOfDayCard(date: context.date).id("begriff")
                AustriaFocusSection().id("oesterreich")
                OnThisDaySection(date: context.date)
            }
        }
        .accessibilityIdentifier("seite-heute")
        .task { await learn.loadIfNeeded() }
    }
}

/// Thema des Tages: die meistberichtete Meldung plus Hintergrund aus Lernquellen und Nachschlagewerken.
struct DailyTopic: View {
    let story: Story
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news

    var body: some View {
        let countries = news.info[story.id]?.countries ?? []
        let related = Background.matches(for: story, countries: countries, limit: 4).map(\.resource)
        let term = Background.lookupTerm(title: story.lead.title, countries: countries)
        VStack(alignment: .leading, spacing: 14) {
            Kicker(text: "Thema des Tages", color: .white.opacity(0.85)).usageSection("Thema des Tages")
            Button { model.open(story: story) } label: {
                Text(story.lead.title).font(Theme.serif(30, weight: .bold)).foregroundStyle(.white).multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            Text("\(story.outletIDs.count) Medien berichten").font(Theme.sans(12.5)).foregroundStyle(.white.opacity(0.8))
            HStack(spacing: 10) {
                Text("Hintergrund nachschlagen:").font(Theme.sans(12.5, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                ForEach(LearningCatalog.shared.lookup, id: \.self) { l in
                    if let u = l.url(for: term) {
                        Button("\(l.name): „\(term)“") { model.read(ReaderTarget(url: u, title: "\(l.name): \(term)", source: l.name)) }
                            .buttonStyle(.plain).font(Theme.sans(12.5, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 5).background(.white.opacity(0.18), in: Capsule())
                    }
                }
            }
            if !related.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Passende Lernquellen").font(Theme.sans(12, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    ForEach(related) { r in
                        Button { model.read(r.target) } label: {
                            Label("\(r.title) · \(r.source)", systemImage: r.kind.symbol).font(Theme.sans(13)).foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0.71, green: 0.38, blue: 0.18), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct OnThisDaySection: View {
    let date: Date
    @Environment(AppModel.self) private var model
    @Environment(LearnStore.self) private var learn

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "An diesem Tag", detail: date.formatted(.dateTime.day().month(.wide).locale(.de)))
            PeopleOnThisDay(date: date)
            ForEach(PrimarySources.anniversaries(on: date)) { PrimarySourceCard(source: $0) }
            ArchiveFindSection(date: date)
            if learn.onThisDay.isEmpty {
                Text("Wird geladen …").font(Theme.sans(13)).foregroundStyle(Theme.mute)
            }
            ForEach(learn.onThisDay) { item in
                Button { if let t = item.episode.target(show: item.source.name) { model.read(t) } } label: {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: "calendar").font(.system(size: 18)).foregroundStyle(Theme.amber).frame(width: 34, height: 34)
                            .background(Theme.amberSoft.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(item.source.name).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                                if !Calendar.current.isDate(item.episode.published, inSameDayAs: date), item.episode.published != .distantPast {
                                    Text("· vom " + item.episode.published.formatted(.dateTime.day().month(.abbreviated).locale(.de))).font(Theme.sans(11)).foregroundStyle(Theme.faint)
                                }
                            }
                            Text(item.episode.title).font(Theme.serif(18, weight: .semibold)).multilineTextAlignment(.leading)
                            if !item.episode.summary.isEmpty {
                                Text(item.episode.summary).font(Theme.serif(14)).foregroundStyle(Theme.mute).lineLimit(2)
                            }
                        }
                        Spacer()
                        if item.episode.audio != nil { Image(systemName: "play.circle").font(.system(size: 20)).foregroundStyle(Theme.accent) }
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider().overlay(Theme.line)
            }
        }
    }
}
