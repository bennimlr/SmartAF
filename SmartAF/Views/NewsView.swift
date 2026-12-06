import SwiftUI

struct NewsView: View {
    @Environment(NewsStore.self) private var news

    var body: some View {
        PageScaffold(kicker: "Aus seriösen Quellen", title: "News") {
            StatusLine()
            if news.stories.isEmpty {
                if news.phase == .loading {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    SectionPlaceholder(title: "Keine Meldungen", text: "Es konnten keine Feeds geladen werden. Mit ⌘R erneut versuchen.")
                }
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(news.stories.prefix(150)) { story in
                        StoryRow(story: story)
                        Divider().overlay(Theme.line)
                    }
                }
            }
        }
    }
}

/// „412 Meldungen aus 61 Feeds · aktualisiert 14:05“
struct StatusLine: View {
    @Environment(NewsStore.self) private var news

    var body: some View {
        HStack(spacing: 8) {
            if news.phase == .loading { ProgressView().controlSize(.small) }
            Text(text).font(Theme.sans(12)).foregroundStyle(Theme.mute)
        }
    }

    private var text: String {
        var parts = ["\(news.stories.count) Meldungen aus \(news.articleCount) Berichten"]
        if let u = news.updated { parts.append("aktualisiert \(u.formatted(date: .omitted, time: .shortened))") }
        if !news.failedFeeds.isEmpty { parts.append("\(news.failedFeeds.count) Feeds nicht erreichbar") }
        return parts.joined(separator: " · ")
    }
}

struct StoryRow: View {
    let story: Story
    @Environment(NewsStore.self) private var news

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(outletNames).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                Text("· \(story.latest.formatted(date: .omitted, time: .shortened))").font(Theme.mono(11)).foregroundStyle(Theme.faint)
            }
            Text(story.lead.title).font(Theme.serif(19, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            if !story.lead.summary.isEmpty {
                Text(story.lead.summary).font(Theme.serif(14)).foregroundStyle(Theme.mute).lineLimit(2)
            }
        }
        .padding(.vertical, 14)
    }

    private var outletNames: String {
        let names = story.outletIDs.compactMap { news.catalog.outlet($0)?.name }
        return names.count > 3 ? names.prefix(3).joined(separator: ", ") + " +\(names.count - 3)" : names.joined(separator: ", ")
    }
}
