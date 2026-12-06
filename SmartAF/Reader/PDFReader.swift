import SwiftUI
import PDFKit

/// PDFs in der App: Text auswählbar, Zoom, Seitenansicht.
struct PDFReaderView: View {
    let target: ReaderTarget
    @State private var document: PDFDocument?
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            ReaderToolbar(target: target) {
                if let d = document { Text("\(d.pageCount) Seiten").font(Theme.sans(12)).foregroundStyle(Theme.mute) }
            }
            if let document {
                PDFKitView(document: document)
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
            if let d = PDFDocument(data: data) { document = d } else { error = "Die Datei ist kein lesbares PDF." }
        } catch {
            self.error = "PDF konnte nicht geladen werden: \(error.localizedDescription)"
        }
    }
}

struct PDFKitView: NSViewRepresentable {
    let document: PDFDocument
    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displaysPageBreaks = true
        v.backgroundColor = NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: 0x131312) : NSColor(hex: 0xF4F2EE) }
        v.document = document
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) { if v.document !== document { v.document = document } }
}
