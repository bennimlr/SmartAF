import SwiftUI
import SwiftData

/// Lesezeichen-Knopf: Artikel in der Bibliothek speichern oder entfernen.
struct SaveButton: View {
    let target: ReaderTarget
    @Environment(\.modelContext) private var context
    @Query private var match: [SavedItem]

    init(target: ReaderTarget) {
        self.target = target
        let s = target.url.absoluteString
        _match = Query(filter: #Predicate<SavedItem> { $0.url == s })
    }

    var body: some View {
        let saved = !match.isEmpty
        Button { Library(context: context).toggleSaved(target) } label: {
            Image(systemName: saved ? "bookmark.fill" : "bookmark")
        }
        .buttonStyle(.plain)
        .foregroundStyle(saved ? Theme.accent : Theme.mute)
        .keyboardShortcut("s", modifiers: .command)
        .help(saved ? "Aus der Bibliothek entfernen (⌘S)" : "In der Bibliothek speichern (⌘S)")
    }
}

/// Seitenleiste beim Lesen: Markierungen dieses Artikels mit Notizen.
struct HighlightPanel: View {
    let url: URL
    var onEdit: (Highlight) -> Void
    @Query private var highlights: [Highlight]

    init(url: URL, onEdit: @escaping (Highlight) -> Void) {
        self.url = url
        self.onEdit = onEdit
        let s = url.absoluteString
        _highlights = Query(filter: #Predicate<Highlight> { $0.url == s }, sort: \.createdAt)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Kicker(text: "Deine Markierungen")
                if highlights.isEmpty {
                    Text("Text auswählen und „Markieren“ klicken (⇧⌘H) oder Rechtsklick → Markieren.")
                        .font(Theme.sans(12)).foregroundStyle(Theme.faint)
                }
                ForEach(highlights) { h in
                    HighlightCard(highlight: h, showSource: false).onTapGesture { onEdit(h) }
                }
                PageNotesSection(url: url)
                Text("Schnellnotiz zu dieser Seite: ⇧⌘N · Haftnotiz auf die Seite: ⇧⌘J").font(Theme.sans(11)).foregroundStyle(Theme.faint)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.bar)
    }
}

struct HighlightCard: View {
    let highlight: Highlight
    var showSource = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showSource {
                HStack(spacing: 6) {
                    Text(highlight.source ?? URL(string: highlight.url)?.host() ?? "").font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                    Text("· " + highlight.createdAt.dayHM).font(Theme.mono(10.5)).foregroundStyle(Theme.faint)
                }
                Text(highlight.itemTitle).font(Theme.serif(14, weight: .semibold)).lineLimit(2)
            }
            HStack(alignment: .top, spacing: 8) {
                Rectangle().fill(Theme.amber).frame(width: 3)
                VStack(alignment: .leading, spacing: 4) {
                    if let t = highlight.timestamp { Text(Transcript.clock(t)).font(Theme.mono(10.5)).foregroundStyle(Theme.faint) }
                    Text(highlight.quote).font(Theme.serif(14.5)).lineLimit(showSource ? 6 : nil).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !highlight.note.isEmpty {
                Text(highlight.note).font(Theme.sans(12.5)).foregroundStyle(Theme.fg.opacity(0.85))
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(12)
        .raisedCard(10)
        .contentShape(Rectangle())
    }
}

/// Notiz zu einer Markierung bearbeiten oder Markierung löschen.
struct HighlightEditor: View {
    @Bindable var highlight: Highlight
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Kicker(text: "Markierung")
            Text(highlight.quote).font(Theme.serif(16)).padding(10)
                .background(Theme.amberSoft, in: RoundedRectangle(cornerRadius: 8))
            Text("Notiz").font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.mute)
            TextEditor(text: $highlight.note).font(Theme.sans(14)).frame(minHeight: 120).padding(6).hairline(8)
            HStack {
                Button("Markierung löschen", role: .destructive) { Library(context: context).delete(highlight); dismiss() }
                Spacer()
                Button("Fertig") { try? context.save(); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 480)
    }
}
