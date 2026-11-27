import SwiftUI
import AppKit
import UniformTypeIdentifiers
import SmartAFCore

/// "Als Karte": fact or cloze card from a highlight. Optional on-device suggestions must be accepted one by one.
struct CardFromHighlight: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let highlight: Highlight
    @State private var type = CardType.fact
    @State private var title = ""
    @State private var gaps: Set<Int> = []
    @State private var suggestedGaps: Set<Int> = []
    @State private var suggestedTitle: String?
    @State private var suggesting = false

    var body: some View {
        let words = CardDraft.words(highlight.quote)
        let card = CardDraft.card(from: highlight, type: type, title: title, gaps: gaps, today: model.today)
        VStack(alignment: .leading, spacing: 12) {
            Text("Als Karte in Schicht Habits").font(.title2.bold())
            Picker("", selection: $type) {
                Text("💡 Fakt").tag(CardType.fact)
                Text("🧩 Lückentext").tag(CardType.cloze)
            }
            .pickerStyle(.segmented).labelsHidden()
            .disabled(highlight.quote.isEmpty)

            TextField(type == .fact ? "Titel / Frage (Pflicht)" : "Titel (optional)", text: $title)
                .textFieldStyle(.roundedBorder)
            if let s = suggestedTitle {
                HStack {
                    Text("Vorschlag: \(s)").font(.callout).foregroundStyle(.secondary)
                    Button("Übernehmen") { title = s; suggestedTitle = nil }
                    Button("Verwerfen") { suggestedTitle = nil }
                }
                .controlSize(.small)
            }

            if type == .cloze {
                Text("Wörter anklicken, die zur Lücke werden").font(.caption).foregroundStyle(.secondary)
                FlowLayout(spacing: 4) {
                    ForEach(Array(words.enumerated()), id: \.offset) { i, w in
                        Button(w) { toggle(i) }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(gaps.contains(i) ? Color.accentColor.opacity(0.3) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(suggestedGaps.contains(i) && !gaps.contains(i) ? Color.orange : .clear, style: StrokeStyle(lineWidth: 1.5, dash: [3])))
                            .help(suggestedGaps.contains(i) && !gaps.contains(i) ? "Vorschlag – anklicken zum Übernehmen" : "")
                    }
                }
            }

            if model.aiActive && !highlight.quote.isEmpty {
                HStack {
                    Button { suggest() } label: { Label("Vorschläge holen", systemImage: "apple.intelligence") }
                        .disabled(suggesting)
                    if suggesting { ProgressView().controlSize(.small) }
                    Text("Apple Intelligence auf dem Mac – nur Vorschläge, du entscheidest.").font(.caption).foregroundStyle(.secondary)
                }
            }

            GroupBox("Vorschau") {
                VStack(alignment: .leading, spacing: 6) {
                    Text(card.title.isEmpty ? "Füll die Lücken" : card.title).font(.headline)
                    Text(card.type == .cloze ? Cloze.parse(card.text).segments.map { seg -> String in
                        switch seg { case .text(let t): t; case .gap: "_____" }
                    }.joined() : card.text)
                    .font(.callout)
                    Text("\(CardCategories.of(card.category ?? "other").emoji) \(CardCategories.of(card.category ?? "other").label) · Link: \(card.url)")
                        .font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !model.isConnected {
                Text("Erst in den Einstellungen mit Schicht Habits verbinden.").font(.callout).foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button("Abbrechen", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Karte anlegen") { model.createCard(card); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.isConnected || (type == .fact ? title.trimmingCharacters(in: .whitespaces).isEmpty : gaps.isEmpty))
            }
        }
        .padding(20)
        .frame(width: 560)
        .onAppear { if highlight.quote.isEmpty { type = .fact } }
    }

    func toggle(_ i: Int) {
        if gaps.contains(i) { gaps.remove(i) } else { gaps.insert(i) }
        suggestedGaps.remove(i)
    }

    func suggest() {
        suggesting = true
        Task {
            let s = await Curator.suggestCard(quote: highlight.quote, note: highlight.note)
            suggestedGaps = CardDraft.gapIndexes(for: s.gaps, in: highlight.quote).subtracting(gaps)
            suggestedTitle = s.question
            suggesting = false
        }
    }
}

/// Simple wrapping layout for the word chips
struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 500
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += line + spacing; line = 0 }
            x += size.width + spacing
            line = max(line, size.height)
        }
        return CGSize(width: width, height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += line + spacing; line = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

/// Markdown export of highlights (one .md per item)
enum HighlightExport {
    @MainActor static func exportItem(_ highlights: [Highlight], today: String) {
        guard let first = highlights.first else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = MarkdownExport.fileName(first.itemTitle)
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? MarkdownExport.document(highlights, exported: today).write(to: url, atomically: true, encoding: .utf8)
    }

    /// All items into a folder you pick; returns how many files were written
    @MainActor static func exportAll(_ highlights: [Highlight], today: String) -> Int? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Hier speichern"
        panel.message = "Ordner für die Markdown-Dateien wählen (z. B. in deinem Obsidian-Vault)"
        guard panel.runModal() == .OK, let folder = panel.url else { return nil }
        var used = Set<String>()
        var n = 0
        for (_, list) in Dictionary(grouping: highlights, by: \.itemId) {
            guard let first = list.first else { continue }
            var name = MarkdownExport.fileName(first.itemTitle)
            var k = 2
            while used.contains(name) { name = MarkdownExport.fileName("\(first.itemTitle) \(k)"); k += 1 }
            used.insert(name)
            if (try? MarkdownExport.document(list, exported: today).write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)) != nil { n += 1 }
        }
        return n
    }
}
