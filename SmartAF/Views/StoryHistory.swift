import SwiftUI

/// „Verlauf“ auf der Meldungsseite: frühere Meldungen zum selben Thema als Zeitleiste.
struct StoryHistorySection: View {
    let story: Story
    @Environment(AppModel.self) private var model
    @Environment(NewsStore.self) private var news
    @State private var archive = StoryArchive.shared

    var body: some View {
        let past = archive.history(for: story)
        if !past.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "Verlauf", detail: "\(past.count) frühere Meldungen")
                    .padding(.bottom, 10)
                HistoryEntry(date: story.first, outlet: "Jetzt", title: story.lead.title, now: true, last: false) {}
                ForEach(Array(past.enumerated()), id: \.element.id) { i, r in
                    HistoryEntry(date: r.first, outlet: news.outletName(r.outletID) + (r.outlets > 1 ? " +\(r.outlets - 1)" : ""),
                                 title: r.title, now: false, last: i == past.count - 1) { open(r) }
                }
                Text("Zugeordnet über gemeinsame Stichwörter in den Schlagzeilen der letzten 30 Tage.")
                    .font(Theme.sans(10.5)).foregroundStyle(Theme.faint).padding(.top, 8)
            }
            .accessibilityIdentifier("verlauf")
        }
    }

    /// Ist die Meldung noch geladen, ihre Seite öffnen, sonst den Artikel im Lesemodus
    private func open(_ r: StoryArchive.Record) {
        let ids = Set(r.articleIDs)
        if let s = news.stories.first(where: { $0.articles.contains { ids.contains($0.id) } }) {
            model.open(story: s)
        } else {
            model.read(ReaderTarget(url: r.link, title: r.title, source: news.outletName(r.outletID)))
        }
    }
}

private struct HistoryEntry: View {
    let date: Date
    let outlet: String
    let title: String
    let now: Bool
    let last: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Text(date.formatted(.dateTime.day().month(.abbreviated).locale(.de)))
                    .font(Theme.mono(11)).foregroundStyle(now ? Theme.accent : Theme.faint)
                    .frame(width: 58, alignment: .trailing).padding(.top, 2)
                VStack(spacing: 0) {
                    Circle().fill(now ? Theme.accent : Theme.line).frame(width: 9, height: 9).padding(.top, 5)
                    if !last { Rectangle().fill(Theme.line).frame(width: 1.5).frame(maxHeight: .infinity) }
                }
                .frame(width: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(outlet).font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(now ? Theme.accent : Theme.mute).textCase(.uppercase)
                    Text(title).font(Theme.serif(15, weight: now ? .semibold : .regular)).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 14)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(now)
    }
}
