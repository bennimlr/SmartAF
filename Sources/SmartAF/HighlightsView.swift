import SwiftUI
import SmartAFCore

/// Asks for your own note before a highlight is saved
struct HighlightSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let request: HighlightRequest
    @State private var note = ""
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Markieren").font(.title2.bold())
            Text(request.itemTitle).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            if !request.quote.isEmpty {
                Text("„\(request.quote)“")
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.yellow.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                    .textSelection(.enabled)
            }
            if let t = request.timestamp {
                Label("Stelle bei \(Transcript.clock(t))", systemImage: "clock").font(.callout)
            }
            Text("Warum relevant? / In eigenen Worten").font(.headline)
            TextEditor(text: $note)
                .font(.body)
                .frame(minHeight: 110)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.secondary.opacity(0.3)))
            if let problem { Text(problem).foregroundStyle(.red).font(.callout) }
            HStack {
                Spacer()
                Button("Abbrechen", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Speichern") {
                    problem = model.addHighlight(request, note: note)
                    if problem == nil { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).count < Highlights.minNote)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

extension View {
    func highlightSheet(_ request: Binding<HighlightRequest?>) -> some View {
        sheet(item: request) { HighlightSheet(request: $0) }
    }
}

/// All highlights with search and jump back to the passage / timestamp
struct HighlightsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL
    @State private var search = ""
    @State private var editing: Highlight?
    @State private var carding: Highlight?
    @State private var exportNote: String?

    var body: some View {
        let all = Highlights.visible(model.progress.highlights, search: search)
        let groups = Dictionary(grouping: all, by: \.itemId)
        let order = all.reduce(into: [String]()) { if !$0.contains($1.itemId) { $0.append($1.itemId) } }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Highlights").font(.largeTitle.bold())
                    Spacer()
                    if let exportNote { Text(exportNote).font(.caption).foregroundStyle(.secondary) }
                    Button("Alle als Markdown …", systemImage: "square.and.arrow.down") {
                        if let n = HighlightExport.exportAll(Highlights.visible(model.progress.highlights), today: model.today) {
                            exportNote = "\(n) Datei\(n == 1 ? "" : "en") gespeichert"
                        }
                    }
                    .disabled(all.isEmpty)
                }
                if all.isEmpty {
                    Text(search.isEmpty
                         ? "Noch keine Highlights. Markiere im Lesemodus Text, im Transkript eine Zeile oder im Player eine Stelle – immer mit eigener Notiz."
                         : "Nichts gefunden.")
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 120)
                }
                ForEach(order, id: \.self) { itemId in
                    let list = groups[itemId] ?? []
                    if let first = list.first {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: MyListView.icon(first.format)).foregroundStyle(.secondary)
                                Text(first.itemTitle).font(.headline).lineLimit(2)
                                Spacer()
                                Text(first.source).font(.caption).foregroundStyle(.secondary)
                                Button { HighlightExport.exportItem(list, today: model.today) } label: { Image(systemName: "square.and.arrow.down") }
                                    .buttonStyle(.borderless).help("Als Markdown speichern")
                            }
                            ForEach(list.sorted { ($0.timestamp ?? 0) < ($1.timestamp ?? 0) }) { h in row(h) }
                        }
                        .padding(14)
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .searchable(text: $search, prompt: "Highlights durchsuchen")
        .navigationTitle("Highlights")
        .sheet(item: $editing) { NoteEditor(highlight: $0) }
        .sheet(item: $carding) { CardFromHighlight(highlight: $0) }
    }

    @ViewBuilder func row(_ h: Highlight) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !h.quote.isEmpty {
                Text("„\(h.quote)“").textSelection(.enabled)
                    .padding(.leading, 10)
                    .overlay(alignment: .leading) { Rectangle().fill(.yellow).frame(width: 3) }
            }
            Text(h.note).foregroundStyle(.secondary).textSelection(.enabled)
            HStack(spacing: 10) {
                if let t = h.timestamp { Label(Transcript.clock(t), systemImage: "clock").font(.caption) }
                Text(h.created).font(.caption).foregroundStyle(.tertiary)
                Spacer()
                Button("Zur Stelle", systemImage: "arrow.uturn.backward") { jump(h) }
                Button("Als Karte", systemImage: "rectangle.stack.badge.plus") { carding = h }
                    .help("Schicht-Habits-Karte aus deiner Notiz und dem Zitat")
                Button("Notiz bearbeiten", systemImage: "pencil") { editing = h }
                Button(role: .destructive) { model.deleteHighlight(h) } label: { Image(systemName: "trash") }.help("Löschen")
            }
            .controlSize(.small)
            .buttonStyle(.borderless)
        }
    }

    func jump(_ h: Highlight) { Jump(model: model, openWindow: openWindow, openURL: openURL).highlight(h) }
}

/// Opens a highlight at its passage / timestamp, or an item where you left it
@MainActor
struct Jump {
    let model: AppModel
    let openWindow: OpenWindowAction
    let openURL: OpenURLAction

    func item(_ item: LearnItem) {
        model.started(item)
        switch item.format {
        case .podcast:
            if let f = model.feedItems.values.joined().first(where: { $0.id == item.id }), f.isPodcast {
                model.player.play(f)
                if item.progress > 5 { model.player.seek(to: item.progress) }
                return
            }
        case .video:
            model.openVideo(item, feed: model.feedItems.values.joined().first { $0.id == item.id })
            return
        default: break
        }
        model.openReader(item, feed: model.feedItems.values.joined().first { $0.id == item.id })
    }

    func highlight(_ h: Highlight) {
        switch h.format {
        case .video:
            let it = model.progress.items[h.itemId] ?? LearnItem(id: h.itemId, title: h.itemTitle, source: h.source, sourceKind: "youtube",
                                                                  format: .video, url: h.url, addedAt: h.created)
            model.openVideo(it, feed: model.feedItems.values.joined().first { $0.id == h.itemId }, start: h.timestamp)
        case .podcast:
            if let ep = model.feedItems.values.joined().first(where: { $0.id == h.itemId }), ep.isPodcast {
                model.player.play(ep)
                if let t = h.timestamp { model.player.seek(to: t) }
            } else if let u = URL(string: h.sourceLink) { openURL(u) }
        default:
            if let u = URL(string: h.sourceLink) {
                openWindow(id: "browser", value: BrowserTarget(url: u, title: h.itemTitle, doneID: h.itemId))
            }
        }
    }
}

struct NoteEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let highlight: Highlight
    @State private var note = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Notiz bearbeiten").font(.headline)
            TextEditor(text: $note).frame(minHeight: 120).overlay(RoundedRectangle(cornerRadius: 6).stroke(.secondary.opacity(0.3)))
            HStack {
                Spacer()
                Button("Abbrechen", role: .cancel) { dismiss() }
                Button("Speichern") { model.updateHighlightNote(highlight, note); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).count < Highlights.minNote)
            }
        }
        .padding(20).frame(width: 480)
        .onAppear { note = highlight.note }
    }
}
