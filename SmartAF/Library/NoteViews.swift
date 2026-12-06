import SwiftUI
import SwiftData

/// Zettel unten rechts für eine schnelle Notiz, von überall mit ⇧⌘N.
/// Ist gerade eine Seite offen, wird die Notiz mit ihr verknüpft.
struct QuickNotePanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @State private var text = ""
    @State private var color: NoteColor = .gelb
    @State private var linkPage = true
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Schnellnotiz").font(Theme.sans(12, weight: .semibold)).foregroundStyle(.black.opacity(0.6))
                Spacer()
                ColorDots(selection: $color)
                Button { model.quickNote = false } label: { Image(systemName: "xmark") }.buttonStyle(.plain).foregroundStyle(.black.opacity(0.5))
            }
            TextEditor(text: $text)
                .font(Theme.serif(15)).scrollContentBackground(.hidden).foregroundStyle(.black.opacity(0.85))
                .frame(height: 130).focused($focused)
            HStack {
                if let page = model.reader {
                    Toggle(isOn: $linkPage) {
                        Text("Zu „\(page.title.isEmpty ? (page.url.host() ?? "") : page.title)“").lineLimit(1)
                    }
                    .toggleStyle(.checkbox).font(Theme.sans(11.5)).foregroundStyle(.black.opacity(0.6))
                }
                Spacer()
                Button("Sichern") { save() }.keyboardShortcut(.return, modifiers: .command).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14)
        .frame(width: 340)
        .background(hexColor(color.hex), in: RoundedRectangle(cornerRadius: 10))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        .rotationEffect(.degrees(-0.5))
        .onAppear { focused = true }
    }

    private func save() {
        Library(context: context).newNote(body: text, page: linkPage ? model.reader : nil, color: color)
        text = ""
        model.quickNote = false
    }
}

/// Farbauswahl für Zettel
struct ColorDots: View {
    @Binding var selection: NoteColor
    var body: some View {
        HStack(spacing: 5) {
            ForEach(NoteColor.allCases) { c in
                Circle().fill(hexColor(c.hex)).frame(width: 14, height: 14)
                    .overlay(Circle().strokeBorder(.black.opacity(selection == c ? 0.55 : 0.15), lineWidth: selection == c ? 2 : 1))
                    .onTapGesture { selection = c }
                    .help(c.name)
            }
        }
    }
}

/// Ein Zettel als Karte (Pinnwand, Seitenleiste)
struct NoteCard: View {
    let note: Note
    var showPage = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                if note.pinned { Image(systemName: "pin.fill").font(.system(size: 10)) }
                if note.isSticky { Image(systemName: "note.text").font(.system(size: 10)).help("Haftnotiz auf der Seite") }
                Text(note.updatedAt.dayHM).font(Theme.mono(10))
                Spacer()
            }
            .foregroundStyle(.black.opacity(0.45))
            if !note.title.isEmpty { Text(note.title).font(Theme.serif(15, weight: .bold)) }
            Text(note.body.isEmpty ? "Leere Notiz" : note.body).font(Theme.serif(13.5)).lineLimit(8)
            if showPage, let t = note.itemTitle {
                Label(t, systemImage: "link").font(Theme.sans(11)).foregroundStyle(.black.opacity(0.5)).lineLimit(1)
            }
        }
        .foregroundStyle(.black.opacity(0.85))
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(hexColor(NoteColor(note.color).hex), in: RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
    }
}

/// Notizen zu einer Seite (Seitenleiste im Leser)
struct PageNotesSection: View {
    @Query private var notes: [Note]
    @State private var editing: Note?

    init(url: URL) {
        let s = url.absoluteString
        _notes = Query(filter: #Predicate<Note> { $0.url == s }, sort: \.createdAt)
    }

    var body: some View {
        if !notes.isEmpty {
            Kicker(text: "Deine Notizen")
            ForEach(notes) { n in
                NoteCard(note: n, showPage: false).onTapGesture { editing = n }
            }
            .sheet(item: $editing) { n in
                NoteEditor(note: n).frame(width: 520, height: 460)
                    .overlay(alignment: .topTrailing) { Button("Fertig") { editing = nil }.padding(12).keyboardShortcut(.defaultAction) }
            }
        }
    }
}
