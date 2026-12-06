import SwiftUI
import SwiftData

/// Bibliothek: gespeicherte Artikel, Markierungen und eigene Notizen.
struct LibraryView: View {
    enum Section: String, CaseIterable, Identifiable {
        case saved = "Gespeichert", highlights = "Markierungen", notes = "Notizen"
        var id: String { rawValue }
    }

    @AppStorage("librarySection") private var section: Section = .saved
    @State private var query = ""
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Kicker(text: "Deine Sammlung", color: Theme.accent)
                    Text("Bibliothek").font(Theme.serif(38, weight: .bold))
                }
                HStack {
                    Picker("", selection: $section) { ForEach(Section.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).fixedSize()
                    Spacer()
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.mute)
                        TextField("In der Bibliothek suchen", text: $query).textFieldStyle(.plain).frame(width: 220)
                    }
                    .padding(7).hairline(8)
                }
            }
            .frame(maxWidth: Theme.contentWidth, alignment: .leading)
            .padding(.horizontal, 40).padding(.top, 32).padding(.bottom, 16)
            .frame(maxWidth: .infinity)

            switch section {
            case .saved: SavedList(query: query)
            case .highlights: HighlightList(query: query)
            case .notes: NotesView(query: query)
            }
        }
        .task { DemoLibrary.seedIfRequested(context)
            if let s = UserDefaults.standard.string(forKey: "librarySection").flatMap(Section.init(rawValue:)) { section = s } }
    }
}

private func matches(_ q: String, _ fields: String?...) -> Bool {
    let q = q.trimmingCharacters(in: .whitespaces)
    guard !q.isEmpty else { return true }
    return fields.contains { ($0 ?? "").range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
}

struct SavedList: View {
    let query: String
    @Query(sort: \SavedItem.savedAt, order: .reverse) private var items: [SavedItem]
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context

    var body: some View {
        let list = items.filter { matches(query, $0.title, $0.source, $0.url) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if list.isEmpty {
                    EmptyHint(text: items.isEmpty ? "Noch nichts gespeichert. Beim Lesen auf das Lesezeichen klicken (⌘S)." : "Keine Treffer.")
                }
                ForEach(list) { item in
                    Button { if let t = item.target { model.read(t) } } label: {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: icon(item.kind)).foregroundStyle(Theme.mute).frame(width: 20)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(item.source ?? URL(string: item.url)?.host() ?? "").font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                                    Text("· gespeichert " + item.savedAt.dayHM).font(Theme.mono(11)).foregroundStyle(Theme.faint)
                                }
                                Text(item.title).font(Theme.serif(18, weight: .semibold)).multilineTextAlignment(.leading)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 12).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu { Button("Entfernen", role: .destructive) { Library(context: context).delete(item) } }
                    Divider().overlay(Theme.line)
                }
            }
            .frame(maxWidth: Theme.contentWidth, alignment: .leading)
            .padding(.horizontal, 40).padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
    }

    private func icon(_ kind: String) -> String {
        switch ReaderTarget.Kind(rawValue: kind) {
        case .pdf: "doc.richtext"
        case .video: "play.rectangle"
        case .audio, .feed: "waveform"
        default: "doc.text"
        }
    }
}

struct HighlightList: View {
    let query: String
    @Query(sort: \Highlight.createdAt, order: .reverse) private var highlights: [Highlight]
    @Environment(AppModel.self) private var model
    @State private var editing: Highlight?

    var body: some View {
        let list = highlights.filter { matches(query, $0.quote, $0.note, $0.itemTitle, $0.source) }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if list.isEmpty {
                    EmptyHint(text: highlights.isEmpty ? "Noch keine Markierungen. Beim Lesen Text auswählen und ⇧⌘H drücken." : "Keine Treffer.")
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], alignment: .leading, spacing: 16) {
                    ForEach(list) { h in
                        HighlightCard(highlight: h)
                            .onTapGesture { editing = h }
                            .contextMenu {
                                if let t = h.target { Button("Quelle öffnen") { model.read(t) } }
                                Button("Notiz bearbeiten") { editing = h }
                            }
                    }
                }
            }
            .frame(maxWidth: Theme.contentWidth, alignment: .leading)
            .padding(.horizontal, 40).padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $editing) { HighlightEditor(highlight: $0) }
    }
}

struct NotesView: View {
    let query: String
    @Query(sort: \Note.updatedAt, order: .reverse) private var notes: [Note]
    @Environment(\.modelContext) private var context
    @State private var selection: Note.ID?

    var body: some View {
        let list = notes.filter { matches(query, $0.title, $0.body) }
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Button { selection = Library(context: context).newNote().id } label: { Label("Neue Notiz", systemImage: "square.and.pencil") }
                    .buttonStyle(.plain).foregroundStyle(Theme.accent).padding(12)
                    .keyboardShortcut("n", modifiers: .command)
                Divider().overlay(Theme.line)
                List(list, selection: $selection) { n in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(n.displayTitle).font(Theme.sans(13, weight: .semibold)).lineLimit(1)
                        Text(n.updatedAt.dayHM).font(Theme.mono(10.5)).foregroundStyle(Theme.faint)
                    }
                    .tag(n.id)
                    .contextMenu { Button("Löschen", role: .destructive) { Library(context: context).delete(n) } }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
            }
            .frame(width: 260)
            .background(Theme.bar)
            Divider().overlay(Theme.line)
            if let n = notes.first(where: { $0.id == selection }) {
                NoteEditor(note: n).id(n.id)
            } else {
                EmptyHint(text: notes.isEmpty ? "Noch keine eigenen Notizen. Mit ⌘N eine neue anlegen." : "Notiz auswählen.")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { if selection == nil { selection = notes.first?.id } }
    }
}

struct NoteEditor: View {
    @Bindable var note: Note

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Titel", text: $note.title).textFieldStyle(.plain).font(Theme.serif(26, weight: .bold))
            Text("Zuletzt geändert " + note.updatedAt.dayHM).font(Theme.mono(11)).foregroundStyle(Theme.faint)
            TextEditor(text: $note.body).font(Theme.serif(16)).scrollContentBackground(.hidden)
        }
        .padding(28)
        .frame(maxWidth: Theme.readingWidth + 80, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: note.body) { note.updatedAt = .now }
        .onChange(of: note.title) { note.updatedAt = .now }
    }
}

struct EmptyHint: View {
    let text: String
    var body: some View {
        Text(text).font(Theme.sans(13)).foregroundStyle(Theme.mute).padding(.vertical, 30).frame(maxWidth: .infinity)
    }
}

/// Nur für Screenshots in der CI (SmartAF -demoLibrary YES): Beispiel-Einträge, damit die Ansicht nicht leer ist.
@MainActor
enum DemoLibrary {
    static func seedIfRequested(_ context: ModelContext) {
        guard UserDefaults.standard.bool(forKey: "demoLibrary"),
              (try? context.fetchCount(FetchDescriptor<SavedItem>())) == 0 else { return }
        let lib = Library(context: context)
        let t = ReaderTarget(url: URL(string: "https://www.britannica.com/biography/Charlemagne")!, title: "Charlemagne | Biography, Accomplishments, & Facts", source: "Britannica")
        lib.toggleSaved(t)
        lib.highlight(t, quote: "Charlemagne was king of the Franks (768–814) and emperor (800–814).", note: "Kaiserkrönung 800 in Rom: Beginn des Heiligen Römischen Reichs?")
        lib.newNote(body: "Fragen zur Karolingerzeit\nWie hat Karl der Große Bildung gefördert?")
    }
}
