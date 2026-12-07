import SwiftUI

/// Abschnitt „Zum Anhören“: passende Podcast-Folgen und Vorträge. Klick spielt die Folge in der App ab.
struct ListenSection: View {
    let keywords: [Listening.Keyword]
    /// Bei Meldungen: neue Folgen bevorzugen
    var preferRecent = false
    @Environment(AppModel.self) private var model
    @State private var store = ListeningStore.shared

    var body: some View {
        let matches = store.loaded ? Listening.matches(keywords, in: store.items, recentTo: preferRecent ? .now : nil) : []
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Zum Anhören", detail: matches.isEmpty ? nil : "\(matches.count) Folgen")
            if !store.loaded {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Sendungen und Vorträge werden durchsucht …").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                }
            } else if matches.isEmpty {
                Text("Keine passende Folge in den Sendungen und Vortragsreihen gefunden.").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
            } else {
                ForEach(matches) { m in
                    Button { if let t = m.item.episode.target(show: m.item.show.name) { model.read(t) } } label: { ListenRow(match: m) }
                        .buttonStyle(.plain)
                    Divider().overlay(Theme.line)
                }
            }
            Text("Ausgewählt aus \(Listening.shows().count) Sendungen und Vortragsreihen (u. a. Deutschlandfunk, Ö1, BBC, LSE) anhand von Stichwörtern. Titel und Beschreibung stammen von der Sendung.")
                .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
        }
        .task { await store.loadIfNeeded() }
    }
}

struct ListenRow: View {
    let match: Listening.Match

    var body: some View {
        let e = match.item.episode
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: e.audio == nil ? "doc.text" : "play.circle").font(.system(size: 22)).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Label(match.item.show.kind.title, systemImage: match.item.show.kind.symbol)
                        .font(Theme.sans(10.5, weight: .medium)).foregroundStyle(Theme.mute)
                    Text("\(match.item.show.source) · \(match.item.show.name)").font(Theme.sans(11.5, weight: .semibold)).foregroundStyle(Theme.mute).lineLimit(1)
                    if e.published != .distantPast {
                        Text(e.published.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "de_AT"))))
                            .font(Theme.mono(11)).foregroundStyle(Theme.faint)
                    }
                    ProgressBadge(url: e.audio, kind: .audio)
                }
                Text(e.title).font(Theme.serif(16.5, weight: .semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if !e.summary.isEmpty {
                    Text(e.summary).font(Theme.serif(13.5)).foregroundStyle(Theme.mute).lineLimit(2)
                }
                Text("passt zu: \(match.reason)").font(Theme.sans(10.5, weight: .medium)).foregroundStyle(Theme.amber)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
