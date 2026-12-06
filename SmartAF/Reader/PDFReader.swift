import SwiftUI
import PDFKit
import SwiftData

/// PDFs in der App: Text auswählbar, Zoom, Seitenansicht, Markieren.
struct PDFReaderView: View {
    let target: ReaderTarget
    @State private var document: PDFDocument?
    @State private var error: String?
    @State private var holder = PDFHolder()
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(spacing: 0) {
            ReaderToolbar(target: target) {
                if let d = document { Text("\(d.pageCount) Seiten").font(Theme.sans(12)).foregroundStyle(Theme.mute) }
                Button { mark() } label: { Label("Markieren", systemImage: "highlighter") }
                    .buttonStyle(.plain).foregroundStyle(Theme.mute)
                    .keyboardShortcut("h", modifiers: [.command, .shift])
                    .help("Ausgewählten Text markieren (⇧⌘H)")
            }
            if let document {
                PDFKitView(document: document, holder: holder)
            } else if let error {
                Text(error).font(Theme.sans(13)).foregroundStyle(Theme.mute).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView("PDF wird geladen …").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: target.url) { await load() }
    }

    private func load() async {
        do {
            let (data, _) = try await URLSession.shared.data(from: target.url)
            guard let d = PDFDocument(data: data) else { error = "Die Datei ist kein lesbares PDF."; return }
            for h in Library(context: context).highlights(for: target.url) {
                if let sel = d.findString(h.quote, withOptions: [.caseInsensitive]).first { PDFHolder.paint(sel) }
            }
            document = d
        } catch {
            self.error = "PDF konnte nicht geladen werden: \(error.localizedDescription)"
        }
    }

    private func mark() {
        guard let sel = holder.view?.currentSelection, let text = sel.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        PDFHolder.paint(sel)
        var t = target
        if t.title.isEmpty { t.title = document?.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String ?? target.url.lastPathComponent }
        Library(context: context).highlight(t, quote: text)
        holder.view?.clearSelection()
    }
}

final class PDFHolder {
    weak var view: PDFView?

    /// Gelbe Markierung je Zeile der Auswahl
    static func paint(_ selection: PDFSelection) {
        for line in selection.selectionsByLine() {
            for page in line.pages {
                let a = PDFAnnotation(bounds: line.bounds(for: page), forType: .highlight, withProperties: nil)
                a.color = NSColor(hex: 0xE8AA28, alpha: 0.4)
                page.addAnnotation(a)
            }
        }
    }
}

struct PDFKitView: NSViewRepresentable {
    let document: PDFDocument
    let holder: PDFHolder
    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displaysPageBreaks = true
        v.backgroundColor = NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: 0x131312) : NSColor(hex: 0xF4F2EE) }
        v.document = document
        holder.view = v
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) { if v.document !== document { v.document = document }; holder.view = v }
}
