import SwiftUI
import SwiftData

/// Bibliothek: gespeicherte Artikel, Markierungen und eigene Notizen.
struct LibraryView: View {
    enum Section: String, CaseIterable, Identifiable {
        case saved = "Gespeichert", highlights = "Markierungen", notes = "Notizen", notebook = "Notizbuch", glossary = "Glossar", timeline = "Zeitleiste", stats = "Statistik", sources = "Quellen"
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
            case .notebook: NotebookView(query: query)
            case .glossary: GlossaryView(query: query)
            case .timeline: LibraryTimeline(query: query)
            case .stats: ReadingStatsView()
            case .sources: FavoriteSourcesView(query: query)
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
                                    ProgressBadge(url: URL(string: item.url), kind: ReaderTarget.Kind(rawValue: item.kind))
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
    @Environment(AppModel.self) private var model
    @State private var selection: Note.ID?
    @AppStorage("notesBoard") private var board = false

    private var list: [Note] {
        notes.filter { matches(query, $0.title, $0.body, $0.itemTitle ?? "") }
            .sorted { ($0.pinned ? 1 : 0, $0.updatedAt) > ($1.pinned ? 1 : 0, $1.updatedAt) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { let n = Library(context: context).newNote(); selection = n.id; board = false } label: { Label("Neue Notiz", systemImage: "square.and.pencil") }
                    .buttonStyle(.plain).foregroundStyle(Theme.accent)
                    .keyboardShortcut("n", modifiers: .command)
                Text("Schnellnotiz von überall: ⇧⌘N").font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
                Spacer()
                Picker("", selection: $board) {
                    Label("Liste", systemImage: "list.bullet").tag(false)
                    Label("Pinnwand", systemImage: "square.grid.2x2").tag(true)
                }
                .pickerStyle(.segmented).fixedSize()
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            Divider().overlay(Theme.line)
            if board { pinboard } else { split }
        }
        .onAppear { if selection == nil { selection = list.first?.id } }
    }

    private var pinboard: some View {
        ScrollView {
            if list.isEmpty {
                EmptyHint(text: "Noch keine Notizen. ⌘N für eine neue, ⇧⌘N für eine Schnellnotiz.")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16) {
                ForEach(list) { n in
                    NoteCard(note: n)
                        .onTapGesture { selection = n.id; board = false }
                        .contextMenu { noteMenu(n) }
                }
            }
            .padding(24)
        }
    }

    private var split: some View {
        HStack(spacing: 0) {
            List(list, selection: $selection) { n in
                HStack(spacing: 8) {
                    Circle().fill(hexColor(NoteColor(n.color).hex)).frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(.black.opacity(0.15)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(n.displayTitle).font(Theme.sans(13, weight: .semibold)).lineLimit(1)
                        HStack(spacing: 4) {
                            if n.pinned { Image(systemName: "pin.fill") }
                            if n.isSticky { Image(systemName: "note.text") }
                            Text(n.updatedAt.dayHM)
                        }
                        .font(Theme.mono(10.5)).foregroundStyle(Theme.faint)
                    }
                }
                .tag(n.id)
                .contextMenu { noteMenu(n) }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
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
    }

    @ViewBuilder private func noteMenu(_ n: Note) -> some View {
        Button(n.pinned ? "Nicht mehr anheften" : "Anheften") { n.pinned.toggle(); try? context.save() }
        Menu("Farbe") {
            ForEach(NoteColor.allCases) { c in Button(c.name) { n.color = c.rawValue; try? context.save() } }
        }
        if let t = n.target { Button("Seite öffnen") { model.read(t) } }
        Divider()
        Button("Löschen", role: .destructive) { Library(context: context).delete(n) }
    }
}

struct NoteEditor: View {
    @Bindable var note: Note
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ColorDots(selection: Binding(get: { NoteColor(note.color) }, set: { note.color = $0.rawValue }))
                Toggle(isOn: $note.pinned) { Label("Angeheftet", systemImage: "pin") }.toggleStyle(.button).controlSize(.small)
                Spacer()
                if let t = note.target {
                    Button { model.read(t) } label: { Label(note.itemTitle ?? "Seite öffnen", systemImage: note.isSticky ? "note.text" : "link").lineLimit(1) }
                        .buttonStyle(.plain).font(Theme.sans(12)).foregroundStyle(Theme.accent)
                        .help(note.isSticky ? "Haftnotiz auf dieser Seite – öffnen" : "Zugehörige Seite öffnen")
                }
            }
            TextField("Titel", text: $note.title).textFieldStyle(.plain).font(Theme.serif(26, weight: .bold))
            Text("Zuletzt geändert " + note.updatedAt.dayHM).font(Theme.mono(11)).foregroundStyle(Theme.faint)
            TextEditor(text: $note.body).font(Theme.serif(16)).scrollContentBackground(.hidden)
                .padding(10).background(hexColor(NoteColor(note.color).hex).opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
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
        let t = ReaderTarget(url: URL(string: "https://en.wikipedia.org/wiki/Charlemagne")!, title: "Charlemagne", source: "Wikipedia")
        lib.toggleSaved(t)
        History.shared.setDone(t.url, kind: .article, true)
        lib.highlight(t, quote: "Charlemagne was king of the Franks (768–814) and emperor (800–814).", note: "Kaiserkrönung 800 in Rom: Beginn des Heiligen Römischen Reichs?")
        lib.highlight(t, quote: "He united the majority of Western and Central Europe and was the first recognised emperor to rule from western Europe since the fall of the Western Roman Empire.")
        let pod = ReaderTarget(url: URL(string: "https://example.org/geschichte/karl.mp3")!, title: "GAG: Karl der Große und Aachen", source: "Geschichten aus der Geschichte", kind: .audio)
        lib.highlight(pod, quote: "Aachen lag günstig zwischen den Kerngebieten des Reiches, und die warmen Quellen spielten eine Rolle.", note: "Mit der Haftnotiz zu Aachen vergleichen", timestamp: 1284)
        lib.newNote(body: "Fragen zur Karolingerzeit\nWie hat Karl der Große Bildung gefördert?")
        lib.newNote(body: "Aachen: warum gerade dort die Pfalz?", page: t, posY: 0.004, color: .rosa)
        let p = lib.newNote(body: "Lernplan Dezember\n– Kalter Krieg fertig\n– Börse Schritt 2\n– Statistik-Kurs anfangen", color: .gruen)
        p.pinned = true
        let etf = lib.newNote(body: "ETF vs. Einzelaktie: Kosten vergleichen (TER)", color: .blau)
        // Für die Zeitleiste: Einträge über mehrere Tage verteilt
        let day: TimeInterval = 86400
        etf.createdAt = .now.addingTimeInterval(-day * 1 - 3600 * 3)
        p.createdAt = .now.addingTimeInterval(-day * 3)
        lib.toggleSaved(ReaderTarget(url: URL(string: "https://www.bpb.de/themen/kalter-krieg/")!, title: "Kalter Krieg", source: "bpb"))
        if let k = try? context.fetch(FetchDescriptor<SavedItem>()).first(where: { $0.url.contains("bpb.de") }) { k.savedAt = .now.addingTimeInterval(-day * 3 - 7200) }
        try? context.save()
        if History.shared.entries.count < 5 {
            let reads: [(String, String)] = [
                ("https://www.derstandard.at/story/1", "Der Standard"), ("https://www.derstandard.at/story/2", "Der Standard"),
                ("https://www.derstandard.at/story/3", "Der Standard"), ("https://www.zeit.de/politik/1", "ZEIT"),
                ("https://www.sueddeutsche.de/politik/1", "Süddeutsche Zeitung"), ("https://www.theguardian.com/world/1", "The Guardian"),
                ("https://www.theguardian.com/world/2", "The Guardian"), ("https://www.nytimes.com/2026/12/01/world/1.html", "New York Times"),
                ("https://orf.at/stories/1", "ORF"), ("https://orf.at/stories/2", "ORF"), ("https://www.bbc.com/news/1", "BBC"),
                ("https://www.ft.com/content/1", "Financial Times"),
            ]
            for (u, s) in reads { History.shared.opened(URL(string: u)!, kind: .article, source: s) }
            History.shared.setDone(URL(string: "https://www.derstandard.at/story/1")!, kind: .article, true)
        }
        if Glossary.shared.terms.isEmpty {
            let wiki = URL(string: "https://en.wikipedia.org/wiki/Charlemagne")!
            Glossary.shared.add("Karolinger", url: wiki, itemTitle: "Charlemagne")
            if let p = Glossary.shared.add("Pfalz", url: wiki, itemTitle: "Charlemagne") { Glossary.shared.setNote(p.id, "Wechselnde Königsresidenz, kein fester Hauptstadt-Sitz") }
            Glossary.shared.add("Leitzins")
            Glossary.shared.add("Total Expense Ratio")
            Glossary.shared.add("Eiserner Vorhang")
        }
    }
}
