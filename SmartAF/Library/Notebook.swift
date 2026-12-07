import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers

/// Notizbuch: alle Markierungen und Notizen, nach Seite gesammelt, zum Durchlesen und Exportieren.
enum Notebook {
    enum Entry: Identifiable {
        case highlight(Highlight)
        case note(Note)

        var id: String {
            switch self {
            case .highlight(let h): "h-" + h.id.uuidString
            case .note(let n): "n-" + n.id.uuidString
            }
        }
        var date: Date {
            switch self {
            case .highlight(let h): h.createdAt
            case .note(let n): n.createdAt
            }
        }
        var text: String {
            switch self {
            case .highlight(let h): h.quote + " " + h.note
            case .note(let n): n.title + " " + n.body
            }
        }
    }

    struct Page: Identifiable {
        /// nil = eigene Notizen ohne Seite
        let url: String?
        var title: String
        var source: String?
        var kind: String?
        var entries: [Entry]
        var id: String { url ?? "eigene-notizen" }
        var last: Date { entries.map(\.date).max() ?? .distantPast }
        var highlightCount: Int { entries.filter { if case .highlight = $0 { true } else { false } }.count }
        var target: ReaderTarget? {
            url.flatMap(URL.init(string:)).map { ReaderTarget(url: $0, title: title, source: source, kind: kind.flatMap(ReaderTarget.Kind.init(rawValue:))) }
        }
    }

    static let ownNotesTitle = "Eigene Notizen"

    /// Seiten mit ihren Einträgen. Einträge in Lesereihenfolge (älteste zuerst), Seiten nach letzter Aktivität,
    /// eigene Notizen ohne Seite am Schluss. Mit Suchbegriff nur passende Einträge (oder alle einer passenden Seite).
    static func pages(highlights: [Highlight], notes: [Note], query: String = "") -> [Page] {
        var byURL: [String: Page] = [:]
        var own = Page(url: nil, title: ownNotesTitle, source: nil, kind: nil, entries: [])
        for h in highlights {
            var p = byURL[h.url] ?? Page(url: h.url, title: h.itemTitle, source: h.source, kind: h.kind, entries: [])
            if p.source == nil { p.source = h.source }
            p.entries.append(.highlight(h))
            byURL[h.url] = p
        }
        for n in notes {
            guard let u = n.url, !u.isEmpty else { own.entries.append(.note(n)); continue }
            var p = byURL[u] ?? Page(url: u, title: n.itemTitle ?? "", source: nil, kind: nil, entries: [])
            if p.title.isEmpty { p.title = n.itemTitle ?? "" }
            p.entries.append(.note(n))
            byURL[u] = p
        }
        var out = byURL.values.map { p -> Page in
            var p = p
            if p.title.isEmpty { p.title = URL(string: p.url ?? "")?.host() ?? "Seite" }
            return p
        }
        .sorted { $0.last != $1.last ? $0.last > $1.last : $0.id < $1.id }
        if !own.entries.isEmpty { out.append(own) }

        let q = query.trimmingCharacters(in: .whitespaces)
        return out.compactMap { p in
            var p = p
            if !q.isEmpty, !contains(p.title, q), !contains(p.source ?? "", q) {
                p.entries = p.entries.filter { contains($0.text, q) }
            }
            p.entries.sort { $0.date < $1.date }
            return p.entries.isEmpty ? nil : p
        }
    }

    private static func contains(_ s: String, _ q: String) -> Bool {
        s.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// Das Notizbuch als Markdown (für Notizen-Apps, Obsidian, E-Mail)
    static func markdown(_ pages: [Page], date: Date = .now) -> String {
        var s = "# Notizbuch\n\n_Aus SmartAF, \(date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "de_AT"))))_\n"
        for p in pages {
            s += "\n## \(p.title)\n"
            if let u = p.url {
                s += "\n" + [p.source, u].compactMap { $0 }.joined(separator: " · ") + "\n"
            }
            for e in p.entries {
                switch e {
                case .highlight(let h):
                    let time = h.timestamp.map { "[\(Transcript.clock($0))] " } ?? ""
                    let quote = h.quote.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\n> ")
                    s += "\n> \(time)\(quote)\n"
                    if !h.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { s += "\n\(h.note)\n" }
                case .note(let n):
                    let t = n.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    s += "\n" + (t.isEmpty ? "" : "**\(t)**\n") + n.body + "\n"
                }
            }
        }
        return s
    }
}

/// Bibliothek → Notizbuch: links das Inhaltsverzeichnis, rechts alle Seiten zum Durchlesen.
struct NotebookView: View {
    let query: String
    @Query(sort: \Highlight.createdAt) private var highlights: [Highlight]
    @Query(sort: \Note.createdAt) private var notes: [Note]
    @Environment(AppModel.self) private var model
    @State private var editing: Highlight?
    @State private var copied = false

    var body: some View {
        let pages = Notebook.pages(highlights: highlights, notes: notes, query: query)
        ScrollViewReader { proxy in
            HStack(alignment: .top, spacing: 0) {
                contents(pages, proxy: proxy)
                    .frame(width: 250)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 34) {
                        if pages.isEmpty {
                            EmptyHint(text: highlights.isEmpty && notes.isEmpty
                                      ? "Das Notizbuch ist noch leer. Beim Lesen Text auswählen und ⇧⌘H drücken oder eine Notiz schreiben."
                                      : "Keine Treffer.")
                        }
                        ForEach(pages) { p in NotebookPageView(page: p, editing: $editing).id(p.id) }
                    }
                    .frame(maxWidth: Theme.readingWidth, alignment: .leading)
                    .padding(.horizontal, 36).padding(.bottom, 48)
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: Theme.contentWidth + 120)
            .padding(.horizontal, 40)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $editing) { HighlightEditor(highlight: $0) }
    }

    private func contents(_ pages: [Notebook.Page], proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button { copy(pages) } label: { Label(copied ? "Kopiert" : "Kopieren", systemImage: copied ? "checkmark" : "doc.on.doc") }
                    .help("Notizbuch als Markdown kopieren")
                Button { export(pages) } label: { Label("Exportieren", systemImage: "square.and.arrow.up") }
                    .help("Notizbuch als Markdown-Datei sichern")
            }
            .controlSize(.small).disabled(pages.isEmpty)
            Text("INHALT").font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.faint).padding(.top, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(pages) { p in
                        Button { withAnimation { proxy.scrollTo(p.id, anchor: .top) } } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(p.title).font(Theme.sans(12.5, weight: .medium)).lineLimit(2).multilineTextAlignment(.leading)
                                Spacer(minLength: 4)
                                Text("\(p.entries.count)").font(Theme.mono(11)).foregroundStyle(Theme.faint)
                            }
                            .padding(.vertical, 5).padding(.horizontal, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.trailing, 12)
    }

    private func copy(_ pages: [Notebook.Page]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Notebook.markdown(pages), forType: .string)
        copied = true
        Task { try? await Task.sleep(for: .seconds(2)); copied = false }
    }

    private func export(_ pages: [Notebook.Page]) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Notizbuch.md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? Notebook.markdown(pages).write(to: url, atomically: true, encoding: .utf8)
    }
}

struct NotebookPageView: View {
    let page: Notebook.Page
    @Binding var editing: Highlight?
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                if page.url != nil {
                    Text(page.source ?? page.target?.url.host() ?? "").font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                }
                Button { if let t = page.target { model.read(t) } } label: {
                    Text(page.title).font(Theme.serif(25, weight: .bold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain).disabled(page.target == nil)
                .help(page.target == nil ? "" : "Seite öffnen")
            }
            ForEach(page.entries) { e in
                switch e {
                case .highlight(let h):
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 10) {
                            Rectangle().fill(Theme.amber).frame(width: 3)
                            VStack(alignment: .leading, spacing: 3) {
                                if let t = h.timestamp { Text(Transcript.clock(t)).font(Theme.mono(11)).foregroundStyle(Theme.faint) }
                                Text(h.quote).font(Theme.serif(16.5)).lineSpacing(3).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                            }
                        }
                        if !h.note.isEmpty {
                            Text(h.note).font(Theme.sans(13.5)).foregroundStyle(Theme.fg.opacity(0.85)).padding(.leading, 13)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { editing = h }
                    .contextMenu {
                        Button("Notiz bearbeiten") { editing = h }
                        if let t = h.target { Button("Quelle öffnen") { model.read(t) } }
                    }
                case .note(let n):
                    VStack(alignment: .leading, spacing: 4) {
                        Label(n.isSticky ? "Haftnotiz" : "Notiz", systemImage: n.isSticky ? "note" : "square.and.pencil")
                            .font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.mute)
                        if !n.title.trimmingCharacters(in: .whitespaces).isEmpty {
                            Text(n.title).font(Theme.sans(14, weight: .semibold))
                        }
                        Text(n.body).font(Theme.sans(14)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.accentSoft.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            Divider().overlay(Theme.line).padding(.top, 6)
        }
    }
}
