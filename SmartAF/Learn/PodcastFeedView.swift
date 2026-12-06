import SwiftUI

/// Folgen eines Podcasts; Klick spielt die Folge in der App ab.
struct PodcastFeedView: View {
    let target: ReaderTarget
    @Environment(AppModel.self) private var model
    @State private var episodes: [Episode]?

    var body: some View {
        VStack(spacing: 0) {
            ReaderToolbar(target: target) { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Kicker(text: "Podcast" + ((target.source ?? "").isEmpty ? "" : " · " + target.source!), color: Theme.accent)
                    Text(target.title.isEmpty ? (target.url.host ?? "") : target.title).font(Theme.serif(34, weight: .bold)).padding(.bottom, 18)
                    if let episodes {
                        if episodes.isEmpty { EmptyHint(text: "Folgen konnten nicht geladen werden.") }
                        ForEach(episodes.prefix(60)) { e in
                            Button { if let t = e.target(show: target.title) { model.read(t) } } label: { EpisodeRow(episode: e) }
                                .buttonStyle(.plain)
                            Divider().overlay(Theme.line)
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 160)
                    }
                }
                .frame(maxWidth: Theme.readingWidth + 120, alignment: .leading)
                .padding(.horizontal, 40).padding(.vertical, 28)
                .frame(maxWidth: .infinity)
            }
        }
        .task { episodes = await PodcastLoader.episodes(target.url) }
    }
}

struct EpisodeRow: View {
    let episode: Episode
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: episode.audio == nil ? "doc.text" : "play.circle").font(.system(size: 22)).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(episode.published == .distantPast ? "" : episode.published.formatted(.dateTime.day().month(.wide).year().locale(.de)))
                        .font(Theme.mono(11)).foregroundStyle(Theme.faint)
                    ProgressBadge(url: episode.audio, kind: .audio)
                    if episode.transcript != nil {
                        Text("Transkript").font(Theme.sans(10.5, weight: .medium)).foregroundStyle(Theme.good)
                            .padding(.horizontal, 5).padding(.vertical, 1).overlay(Capsule().strokeBorder(Theme.good.opacity(0.5)))
                    }
                }
                Text(episode.title).font(Theme.serif(17, weight: .semibold)).multilineTextAlignment(.leading)
                if !episode.summary.isEmpty {
                    Text(episode.summary).font(Theme.serif(14)).foregroundStyle(Theme.mute).lineLimit(2)
                }
                if let e = History.shared.entry(episode.audio), !e.done, e.progress > 0.04 {
                    ProgressView(value: e.progress).progressViewStyle(.linear).tint(Theme.accent).frame(maxWidth: 220)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}
