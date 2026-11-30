import SwiftUI
import PDFKit
import AppKit
import WebKit
import SmartAFCore

/// What is open in the centre column (reader or video workspace)
struct OpenTarget: Equatable {
    var item: LearnItem
    var feed: FeedItem?
    var chapters: [Chapter] = []
    var start: Double? = nil
}

/// The four actions of the floating selection bar
enum SelectionAction { case highlight, note, glossary, counter }

/// Dark pill over the selection: ● Highlight | Notiz | Begriff ins Wiki | Gegenargument prüfen
struct SelectionBar: View {
    let onAction: (SelectionAction) -> Void
    var body: some View {
        HStack(spacing: 0) {
            button("Highlight", dot: true, .highlight)
            divider
            button("Notiz", .note)
            divider
            button("Begriff ins Wiki", .glossary)
            divider
            button("Gegenargument prüfen", .counter)
        }
        .font(Theme.sans(12, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 4).padding(.vertical, 2)
        .background(Color(nsColor: NSColor(hex: 0x1D1C1A)), in: Capsule())
        .fixedSize()
    }
    var divider: some View { Rectangle().fill(.white.opacity(0.2)).frame(width: 1, height: 14) }
    func button(_ title: String, dot: Bool = false, _ a: SelectionAction) -> some View {
        Button { onAction(a) } label: {
            HStack(spacing: 5) {
                if dot { Circle().fill(Color(nsColor: NSColor(hex: 0xF0B43C))).frame(width: 7, height: 7) }
                Text(title)
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: native article text

/// Selectable, non-scrolling serif text (65ch) with amber marks and the selection bar over the selection
struct ArticleTextView: NSViewRepresentable {
    let blocks: [WebController.Block]
    let quotes: [String]
    let onAction: (SelectionAction, String) -> Void

    static let width: CGFloat = 640

    func makeNSView(context: Context) -> NSTextView {
        let tv = NSTextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.drawsBackground = false
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = true
        tv.isVerticallyResizable = false
        tv.selectedTextAttributes = [.backgroundColor: Theme.NS.selection]
        tv.delegate = context.coordinator
        context.coordinator.textView = tv
        return tv
    }

    func updateNSView(_ tv: NSTextView, context: Context) {
        context.coordinator.onAction = onAction
        apply(tv, context.coordinator)
    }

    /// Sets the text if it changed – also called from sizeThatFits, so the height is always measured on the real text
    /// (SwiftUI may ask for the size before updateNSView ran; measuring an empty view let the card below overlap)
    private func apply(_ tv: NSTextView, _ c: Coordinator) {
        let key = "\(blocks.count)-\(blocks.first?.text.prefix(30) ?? "")-\(blocks.last?.text.suffix(30) ?? "")-\(quotes.count)"
        guard c.rendered != key else { return }
        c.rendered = key
        tv.textStorage?.setAttributedString(Self.attributed(blocks, quotes: quotes))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView tv: NSTextView, context: Context) -> CGSize? {
        apply(tv, context.coordinator)
        let w = min(proposal.width ?? Self.width, Self.width)
        guard let lm = tv.layoutManager, let tc = tv.textContainer else { return nil }
        tc.widthTracksTextView = false
        tc.containerSize = NSSize(width: w, height: .greatestFiniteMagnitude)
        lm.ensureLayout(for: tc)
        let h = ceil(lm.usedRect(for: tc).height) + 12
        tv.setFrameSize(NSSize(width: w, height: h))
        return CGSize(width: w, height: h)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, NSTextViewDelegate {
        weak var textView: NSTextView?
        var rendered = ""
        var onAction: (SelectionAction, String) -> Void = { _, _ in }
        private var bar: NSHostingView<SelectionBar>?
        private var selected = ""

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = textView, let lm = tv.layoutManager, let tc = tv.textContainer else { return }
            let r = tv.selectedRange()
            let text = r.length > 0 ? (tv.string as NSString).substring(with: r).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            selected = text
            guard !text.isEmpty else { bar?.removeFromSuperview(); bar = nil; return }
            let glyphs = lm.glyphRange(forCharacterRange: r, actualCharacterRange: nil)
            let rect = lm.boundingRect(forGlyphRange: glyphs, in: tc)
            let host = bar ?? NSHostingView(rootView: SelectionBar { [weak self] a in self?.fire(a) })
            if bar == nil { tv.addSubview(host); bar = host }
            let size = host.fittingSize
            let x = min(max(0, rect.midX - size.width / 2), max(0, tv.bounds.width - size.width))
            let y = tv.isFlipped ? rect.minY - size.height - 8 : rect.maxY + 8
            host.frame = NSRect(x: x, y: max(0, y), width: size.width, height: size.height)
        }

        func fire(_ a: SelectionAction) {
            let text = selected
            bar?.removeFromSuperview(); bar = nil
            textView?.setSelectedRange(NSRange(location: 0, length: 0))
            onAction(a, text)
        }
    }

    static func attributed(_ blocks: [WebController.Block], quotes: [String]) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for (i, b) in blocks.enumerated() {
            let ps = NSMutableParagraphStyle()
            var font = Theme.NS.serif(17)
            var color = Theme.NS.fg
            var text = b.text
            ps.lineHeightMultiple = 1.32      // ≈ 1.62 line height for 17 px New York
            ps.paragraphSpacing = 14
            switch b.kind {
            case "h1": font = Theme.NS.serif(25, weight: .semibold); ps.paragraphSpacingBefore = 18; ps.lineHeightMultiple = 1.1
            case "h2": font = Theme.NS.serif(22, weight: .semibold); ps.paragraphSpacingBefore = 16; ps.lineHeightMultiple = 1.1
            case "h3", "h4": font = Theme.NS.serif(19, weight: .semibold); ps.paragraphSpacingBefore = 12; ps.lineHeightMultiple = 1.15
            case "li": text = "•  " + text; ps.headIndent = 18; ps.firstLineHeadIndent = 2; ps.paragraphSpacing = 6
            case "blockquote": font = Theme.NS.serif(17, italic: true); color = Theme.NS.mute; ps.headIndent = 18; ps.firstLineHeadIndent = 18
            case "pre": font = .monospacedSystemFont(ofSize: 14, weight: .regular)
            case "figcaption": font = .systemFont(ofSize: 13); color = Theme.NS.mute
            default: break
            }
            out.append(NSAttributedString(string: text + (i == blocks.count - 1 ? "" : "\n"),
                                          attributes: [.font: font, .foregroundColor: color, .paragraphStyle: ps]))
        }
        // your highlights as amber marks
        let s = out.string as NSString
        for q in quotes where !q.isEmpty {
            var search = NSRange(location: 0, length: s.length)
            while true {
                let r = s.range(of: q, options: [.caseInsensitive], range: search)
                guard r.location != NSNotFound else { break }
                out.addAttribute(.backgroundColor, value: Theme.NS.amberSoft, range: r)
                let next = r.location + r.length
                search = NSRange(location: next, length: s.length - next)
            }
        }
        return out
    }

    /// Plain text exactly as shown (used to verify quotes)
    static func plain(_ blocks: [WebController.Block]) -> String {
        blocks.map { ($0.kind == "li" ? "•  " : "") + $0.text }.joined(separator: "\n")
    }
}

// MARK: reader page

/// Editorial reader in the centre column: the page is loaded hidden with your logins, Readability extracts the
/// text, SmartAF shows it in its own typography. Paywalled pages work only if you are logged in.
struct ReaderPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL
    let target: OpenTarget
    @State private var web = WebController()
    @State private var blocks: [WebController.Block] = []
    @State private var title = ""
    @State private var byline: String?
    /// The article's lead photo (from the page, else the feed's picture)
    @State private var photo: URL?
    @State private var failed = false
    @State private var progress: Double = 0
    @State private var request: HighlightRequest?
    @State private var termDraft: GlossaryDraft?
    /// Links to studies / authorities in the article (nil until the text is loaded)
    @State private var primaryLinks: [String]?
    /// PDFs: the document itself, for the page view with selection and zoom
    @State private var pdfDoc: PDFDocument?
    @State private var pdfPages = false

    var item: LearnItem { target.item }

    var body: some View {
        Group {
          if pdfPages, let doc = pdfDoc {
            VStack(alignment: .leading, spacing: 10) {
                crumb.padding(.horizontal, 28).padding(.top, 18)
                PDFPagesView(document: doc, quotes: model.highlights(for: item.id).map(\.quote).filter { !$0.isEmpty }) { action, text in handle(action, text) }
            }
          } else {
          ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                crumb
                Text(title.isEmpty ? item.title : title).font(Theme.serif(30, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                if let byline { Text(byline).font(Theme.sans(12.5)).foregroundStyle(Theme.mute) }
                if let photo {
                    AsyncImage(url: photo) { phase in
                        if let img = phase.image {
                            img.resizable().aspectRatio(contentMode: .fill)
                                .frame(maxWidth: ArticleTextView.width).frame(height: 300).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                if blocks.isEmpty {
                    if failed { failure } else {
                        HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Lade den Text der Seite …").foregroundStyle(Theme.mute) }
                            .padding(.top, 20)
                    }
                } else {
                    ArticleTextView(blocks: blocks, quotes: model.highlights(for: item.id).map(\.quote).filter { !$0.isEmpty }) { action, text in
                        handle(action, text)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    EndOfItem(item: item, paragraphs: blocks.filter { $0.kind == "p" }.map(\.text))
                        .padding(.top, 24)
                    if model.isNewsItem(item) && model.status(item.id) == .done {
                        NewsBackground(item: item).padding(.top, 8)
                    }
                }
            }
            .padding(.vertical, 28)
            .frame(maxWidth: ArticleTextView.width, alignment: .leading)
            .frame(maxWidth: .infinity)
            .background(GeometryReader { g in
                Color.clear.preference(key: ScrollFraction.self, value: [g.frame(in: .named("reader")).minY, g.size.height])
            })
          }
          }
        }
        .coordinateSpace(name: "reader")
        .background(GeometryReader { outer in
            Color.clear.onPreferenceChange(ScrollFraction.self) { v in
                guard v.count == 2 else { return }
                let scrollable = max(1, v[1] - outer.size.height)
                progress = min(1, max(0, -v[0] / scrollable))
            }
        })
        .onDisappear { web.detachOffscreen() }
        .highlightSheet($request)
        .sheet(item: $termDraft) { GlossarySheet(draft: $0) }
        .task(id: item.id) { await load() }
        .onChange(of: Int(progress * 20)) { if progress > 0.02 { model.setProgress(item.id, progress) } }
    }

    var crumb: some View {
        HStack(spacing: 8) {
            Button { model.closeOpen() } label: { Text("← Zurück").font(Theme.sans(12)) }.buttonStyle(.plain).foregroundStyle(Theme.mute)
            Text(crumbText).font(Theme.sans(12)).foregroundStyle(Theme.mute)
            TrustBadge(item: item, feed: target.feed, primaryLinks: primaryLinks)
            Spacer()
            Button { model.contrastQuery = nil; model.openContrast() } label: { Text("Kontrast ⌘⇧K").font(Theme.sans(12)) }
                .buttonStyle(.plain).foregroundStyle(Theme.amber)
            if PDFText.isPDF(item.url) {
                Button { Task { await togglePages() } } label: { Text(pdfPages ? "Als Text lesen" : "Seiten ansehen").font(Theme.sans(12)) }
                    .buttonStyle(.plain).foregroundStyle(Theme.accent)
            }
            Button { openWindow(id: "browser", value: BrowserTarget(url: URL(string: item.url)!, title: item.title, doneID: item.id)) } label: {
                Text("Original öffnen").font(Theme.sans(12))
            }
            .buttonStyle(.plain).foregroundStyle(Theme.mute)
        }
    }

    var crumbText: String {
        let words = ReadingTime.words(blocks.map(\.text).joined(separator: " "))
        let total = words > 0 ? ReadingTime.minutes(words: words) : (item.durationMinutes ?? 0)
        let left = max(0, Int((Double(total) * (1 - progress)).rounded()))
        var parts = [item.source.components(separatedBy: " – ").first ?? item.source]
        if total > 0 { parts.append("\(total) Min"); parts.append(left == 0 ? "fast fertig" : "noch \(left) Min") }
        return parts.joined(separator: " · ")
    }

    var failure: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Hier wurde kein Artikeltext gefunden.").font(Theme.serif(17))
            Text(item.paid ? "Bei Abo-Quellen: einmal im Browser-Fenster einloggen, dann klappt der Lesemodus hier." : "Manche Seiten sind keine Artikel (Galerien, Videos, Live-Ticker).")
                .font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
            HStack {
                Button("Im SmartAF-Browser öffnen") { openWindow(id: "browser", value: BrowserTarget(url: URL(string: item.url)!, title: item.title, doneID: item.id)) }
                Button("Nochmal versuchen") { failed = false; Task { await load(force: true) } }
            }
        }
        .padding(.top, 10)
    }

    func load(force: Bool = false) async {
        model.selected = item
        if let f = target.feed { model.selectedFeed = f }
        if !force, let cached = TextCache.loadBlocks(item.id), !cached.isEmpty {
            blocks = cached; title = TextCache.load(item.id, kind: "title") ?? item.title
            photo = (TextCache.load(item.id, kind: "image") ?? target.feed?.imageURL).flatMap(URL.init(string:))
            primaryLinks = TextCache.load(item.id, kind: "primary").map { $0.split(separator: "\n").map(String.init) }
            return
        }
        guard let url = URL(string: item.url) else { failed = true; return }
        // PDFs (Wiener Börse, Berkshire, FMA …): their own text via PDFKit, so reading, highlights and cards work as for articles
        if PDFText.isPDF(item.url) {
            if let (data, _) = try? await URLSession.shared.data(from: url), let doc = PDFDocument(data: data), let raw = doc.string {
                pdfDoc = doc
                TextCache.save(raw, id: item.id, kind: "pdfraw")
                let pdfBlocks = PDFText.paragraphs(raw).map { WebController.Block(kind: "p", text: $0) }
                if !pdfBlocks.isEmpty {
                    blocks = pdfBlocks
                    title = (doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? item.title
                    TextCache.saveBlocks(pdfBlocks, id: item.id)
                    TextCache.save(title, id: item.id, kind: "title")
                    model.saveText(ArticleTextView.plain(pdfBlocks), for: item.id)
                    return
                }
            }
            failed = true
            return
        }
        web.attachOffscreen()
        web.load(url)
        defer { web.detachOffscreen() }
        // pages with endless background requests never finish "loading" – just try every 2 s for ~20 s
        for _ in 0..<10 {
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
            if let a = await web.readArticle(), !a.blocks.isEmpty, a.text.count > 600 || !web.isLoading {
                blocks = a.blocks; title = a.title; byline = a.byline
                if let img = a.image ?? target.feed?.imageURL {
                    photo = URL(string: img)
                    TextCache.save(img, id: item.id, kind: "image")
                }
                let hrefs = PrimarySource.hrefs(inHTML: a.html)
                primaryLinks = PrimarySource.links(in: hrefs)
                TextCache.save(primaryLinks!.joined(separator: "\n"), id: item.id, kind: "primary")
                TextCache.saveBlocks(a.blocks, id: item.id)
                TextCache.save(a.title, id: item.id, kind: "title")
                model.saveText(ArticleTextView.plain(a.blocks), for: item.id)
                return
            }
        }
        failed = true
    }

    /// PDFs: switch between the reading text and the pages themselves (selectable, zoomable)
    func togglePages() async {
        if pdfPages { pdfPages = false; return }
        if pdfDoc == nil, let url = URL(string: item.url), let (data, _) = try? await URLSession.shared.data(from: url), let doc = PDFDocument(data: data) {
            pdfDoc = doc
            if let raw = doc.string { TextCache.save(raw, id: item.id, kind: "pdfraw") }
        }
        pdfPages = pdfDoc != nil
    }

    func handle(_ action: SelectionAction, _ text: String) {
        switch action {
        case .highlight, .note:
            request = HighlightRequest(itemId: item.id, itemTitle: item.title, source: item.source, url: item.url,
                                       format: item.format, quote: text, timestamp: nil)
        case .glossary:
            let sentence = ArticleTextView.plain(blocks).components(separatedBy: CharacterSet(charactersIn: ".!?\n")).first { $0.contains(text) } ?? ""
            termDraft = GlossaryDraft(term: text.count < 60 ? text : String(text.prefix(60)), context: sentence.trimmingCharacters(in: .whitespaces),
                                      sourceTitle: item.title, sourceURL: Highlights.link(url: item.url, quote: text, timestamp: nil, format: .article))
        case .counter:
            model.contrastQuery = text
            model.openContrast()
        }
    }
}

// MARK: PDF pages

/// The pages of a PDF (PDFKit): select text with the mouse, zoom with a pinch, ⌘+ / ⌘− or the buttons;
/// a selection shows the same bar as in the reading text. Saved highlights are tinted amber.
struct PDFPagesView: View {
    let document: PDFDocument
    let quotes: [String]
    let onAction: (SelectionAction, String) -> Void
    @State private var selection = ""
    @State private var command: PDFCommand?

    var body: some View {
        ZStack(alignment: .top) {
            PDFKitView(document: document, quotes: quotes, selection: $selection, command: $command)
            HStack(spacing: 8) {
                if !selection.isEmpty {
                    SelectionBar { a in let t = selection; command = .clearSelection; onAction(a, t) }
                }
                Spacer()
                HStack(spacing: 0) {
                    zoomButton("−", .zoomOut)
                    zoomButton("Breite", .fitWidth)
                    zoomButton("+", .zoomIn)
                }
                .background(.regularMaterial, in: Capsule())
            }
            .padding(10)
        }
    }

    func zoomButton(_ title: String, _ c: PDFCommand) -> some View {
        Button { command = c } label: { Text(title).font(Theme.sans(12, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 5).contentShape(Rectangle()) }
            .buttonStyle(.plain)
    }
}

enum PDFCommand: Equatable { case zoomIn, zoomOut, fitWidth, clearSelection }

struct PDFKitView: NSViewRepresentable {
    let document: PDFDocument
    let quotes: [String]
    @Binding var selection: String
    @Binding var command: PDFCommand?

    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.document = document
        v.displayMode = .singlePageContinuous
        v.displayDirection = .vertical
        v.autoScales = true
        v.minScaleFactor = 0.25
        v.maxScaleFactor = 8
        v.backgroundColor = NSColor(hex: 0xE8E6E1)
        context.coordinator.view = v
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.selectionChanged), name: .PDFViewSelectionChanged, object: v)
        context.coordinator.mark(quotes, in: document)
        return v
    }

    func updateNSView(_ v: PDFView, context: Context) {
        context.coordinator.parent = self
        if v.document !== document { v.document = document }
        context.coordinator.mark(quotes, in: document)
        guard let c = command else { return }
        DispatchQueue.main.async { command = nil }
        switch c {
        case .zoomIn: v.autoScales = false; v.scaleFactor = min(v.maxScaleFactor, v.scaleFactor * 1.25)
        case .zoomOut: v.autoScales = false; v.scaleFactor = max(v.minScaleFactor, v.scaleFactor / 1.25)
        case .fitWidth: v.autoScales = true
        case .clearSelection: v.clearSelection()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject {
        var parent: PDFKitView
        weak var view: PDFView?
        private var marked: [String] = []
        private var annotations: [(PDFPage, PDFAnnotation)] = []
        init(_ p: PDFKitView) { parent = p }

        @objc func selectionChanged() {
            let text = (view?.currentSelection?.string ?? "").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async { self.parent.selection = text }
        }

        /// Amber tint on the saved highlights (only shown here, the PDF file stays unchanged)
        func mark(_ quotes: [String], in doc: PDFDocument) {
            guard quotes != marked else { return }
            marked = quotes
            for (page, a) in annotations { page.removeAnnotation(a) }
            annotations = []
            for q in quotes where q.count >= 4 {
                for sel in doc.findString(q, withOptions: [.caseInsensitive]) {
                    for line in sel.selectionsByLine() {
                        guard let page = line.pages.first else { continue }
                        let a = PDFAnnotation(bounds: line.bounds(for: page), forType: .highlight, withProperties: nil)
                        a.color = NSColor(hex: 0xF0B43C).withAlphaComponent(0.45)
                        page.addAnnotation(a)
                        annotations.append((page, a))
                    }
                }
            }
        }
    }
}

struct ScrollFraction: PreferenceKey {
    static var defaultValue: [CGFloat] = []
    static func reduce(value: inout [CGFloat], nextValue: () -> [CGFloat]) { let n = nextValue(); if !n.isEmpty { value = n } }
}

/// End of an article / video: the Feynman gatekeeper (your summary in ≤ 3 sentences, checked against key points
/// taken from the source) and 1–5 stars for the source. Replaces the plain "Gelernt".
/// News turned into learning: after "Gelesen", one Wikipedia article on the subject (a real source, nothing generated)
struct NewsBackground: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem
    @State private var link: ContrastFinder.WikiLink?

    var body: some View {
        Group {
            // business news: the module of "Börse & Wirtschaft" that explains it (specialist sources, not Wikipedia)
            if let term = Markets.terms(in: item.title, limit: 1).first, let m = Markets.module(term.module) {
                let next = m.readings.first { !model.isReadingDone($0.id) } ?? m.readings[0]
                Button { model.openItem(model.readingItem(next)) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Hintergrund dazu: \(term.name)").font(Theme.sans(11.5, weight: .semibold)).foregroundStyle(Theme.amber)
                            Text(next.title).font(Theme.serif(16, weight: .semibold))
                            Text("\(next.source) · Modul \(m.number) \(m.title)").font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
                        }
                        Spacer()
                        Text("Lernen →").font(Theme.sans(13, weight: .semibold)).foregroundStyle(Theme.accent)
                    }
                    .padding(12)
                    .background(Theme.amberSoft, in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else if let link {
                Button {
                    model.openItem(LearnItem(id: "wiki:\(link.title)", title: link.title, source: "Wikipedia", sourceKind: "wikipedia",
                                             format: .wiki, url: link.url.absoluteString, addedAt: model.today))
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Hintergrund dazu").font(Theme.sans(11.5, weight: .semibold)).foregroundStyle(Theme.amber)
                            Text("\(link.title) · Wikipedia").font(Theme.serif(16, weight: .semibold))
                        }
                        Spacer()
                        Text("Lernen →").font(Theme.sans(13, weight: .semibold)).foregroundStyle(Theme.accent)
                    }
                    .padding(12)
                    .background(Theme.amberSoft, in: RoundedRectangle(cornerRadius: 9))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .task(id: item.id) {
            let german = SemanticIndex.shared.language(of: item.title) == .german
            link = await ContrastFinder.wikipedia(entities: ContrastFinder.entities(item.title), german: german).first
        }
    }
}

struct EndOfItem: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem
    var paragraphs: [String] = []
    var chapters: [Chapter] = []
    @State private var summary = ""
    @State private var result: Feynman.Result?
    @FocusState private var focused: Bool

    var points: [KeyPoint] {
        Feynman.keyPoints(paragraphs: paragraphs, highlights: model.highlights(for: item.id).map(\.quote).filter { !$0.isEmpty }, chapters: chapters)
    }

    var body: some View {
        let count = Feynman.sentences(summary).count
        let done = model.status(item.id) == .done
        VStack(alignment: .leading, spacing: 12) {
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(alignment: .firstTextBaseline) {
                Text("Kernaussage in höchstens 3 Sätzen, ohne Fachbegriffe").font(Theme.sans(13, weight: .semibold))
                Spacer()
                Text("\(count) / \(Feynman.maxSentences) Sätze").font(Theme.mono(11))
                    .foregroundStyle(count > Feynman.maxSentences ? Theme.amber : Theme.mute)
            }
            TextEditor(text: $summary)
                .font(Theme.serif(15))
                .scrollContentBackground(.hidden)
                .frame(minHeight: 84)
                .padding(8)
                .background(Theme.raise, in: RoundedRectangle(cornerRadius: 8))
                .hairline(8)
                .focused($focused)
            HStack {
                Button { check() } label: { HStack(spacing: 6) { Text("Prüfen"); KeyChip(text: "⌘↵") } }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(count == 0 || count > Feynman.maxSentences)
                Button { model.contrastQuery = nil; model.openContrast() } label: { Text("Gegenansicht prüfen").font(Theme.sans(12)) }
                    .buttonStyle(.plain).foregroundStyle(Theme.amber)
                Spacer()
                if !done {
                    Button("Ohne Zusammenfassung abschließen") { model.setStatus(item, .done) }
                        .buttonStyle(.plain).font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
                }
            }

            if let r = result {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(r.covered) { p in
                        row("✓", p.text, p.origin, color: Theme.good, bg: Theme.goodSoft)
                    }
                    ForEach(r.missed) { p in
                        row("!", "Ausgelassen: \(p.text)", p.origin, color: Theme.amber, bg: Theme.amberSoft.opacity(0.5))
                    }
                    if points.isEmpty {
                        Text("Für diesen Inhalt gibt es noch keine Kernpunkte aus der Quelle (keine Einleitung, Kapitel oder Highlights).")
                            .font(Theme.sans(12)).foregroundStyle(Theme.mute)
                    }
                }
                .transition(.opacity)
            }

            if done || result != nil {
                StarRating(item: item)
            }
            HStack { ItemActions(item: item) }.controlSize(.small)
        }
        .animation(Motion.fade, value: result)
    }

    func row(_ mark: String, _ text: String, _ origin: String, color: Color, bg: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(mark).font(Theme.sans(12, weight: .bold)).foregroundStyle(color).frame(width: 14)
            Text(text).font(Theme.serif(13.5)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Text(origin).font(Theme.sans(10.5)).foregroundStyle(Theme.mute)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(bg, in: RoundedRectangle(cornerRadius: 6))
    }

    func check() {
        let s = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, Feynman.sentences(s).count <= Feynman.maxSentences else { return }
        result = model.feynmanCheck(summary: s, points: points)
        TextCache.save(s, id: item.id, kind: "feynman")
        if model.status(item.id) != .done { model.setStatus(item, .done) }
    }
}

/// "Wie viel hat dir die Quelle gebracht?" – 1–5 stars, feeds the signal score of the source
struct StarRating: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem
    @State private var hover = 0

    var body: some View {
        let mine = model.progress.ratings[item.id]?.stars ?? 0
        let avg = Ratings.average(model.progress.ratings, source: item.source)
        VStack(alignment: .leading, spacing: 4) {
            Text("Wie viel hat dir die Quelle gebracht?").font(Theme.sans(12.5, weight: .semibold))
            HStack(spacing: 2) {
                ForEach(1...5, id: \.self) { n in
                    Image(systemName: n <= (hover > 0 ? hover : mine) ? "star.fill" : "star")
                        .foregroundStyle(n <= (hover > 0 ? hover : mine) ? Theme.amber : Theme.faint)
                        .font(.system(size: 16))
                        .onHover { hover = $0 ? n : 0 }
                        .onTapGesture { withAnimation(Motion.fade) { model.rate(item, stars: n) } }
                }
                if let avg {
                    Text("\(item.source) · bisher Ø \(Signal.label(avg.average)) aus \(avg.count) Bewertung\(avg.count == 1 ? "" : "en")")
                        .font(Theme.sans(11.5)).foregroundStyle(Theme.mute).padding(.leading, 8)
                }
            }
        }
    }
}

// MARK: glossary

struct GlossaryDraft: Identifiable {
    let id = UUID()
    var term: String
    var context: String
    var sourceTitle: String
    var sourceURL: String
}

/// "Begriff ins Wiki": the term plus your own definition (required)
struct GlossarySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let draft: GlossaryDraft
    @State private var term = ""
    @State private var definition = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Begriff ins Wiki").font(Theme.serif(22, weight: .semibold))
            TextField("Begriff", text: $term).textFieldStyle(.roundedBorder)
            if !draft.context.isEmpty {
                Text("„\(draft.context)“").font(Theme.serif(13.5)).foregroundStyle(Theme.mute)
            }
            if let existing = Glossary.existing(term, in: model.progress.glossary) {
                Text("Schon im Glossar: \(existing.definition)").font(Theme.sans(12)).foregroundStyle(Theme.mute)
            }
            Text("In eigenen Worten").font(Theme.sans(12.5, weight: .semibold))
            TextEditor(text: $definition).font(Theme.serif(14)).frame(minHeight: 90).hairline(6)
            Text("Quelle: \(draft.sourceTitle)").font(Theme.sans(11)).foregroundStyle(Theme.faint).lineLimit(1)
            HStack {
                Spacer()
                Button("Abbrechen", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Speichern") {
                    model.addTerm(term, definition: definition, draft: draft)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(term.trimmingCharacters(in: .whitespaces).isEmpty || definition.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
            }
        }
        .padding(20).frame(width: 480)
        .onAppear { term = draft.term; definition = Glossary.existing(draft.term, in: model.progress.glossary)?.definition ?? "" }
    }
}

struct GlossaryPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var search = ""
    @State private var editing: GlossaryTerm?

    var body: some View {
        let terms = Glossary.visible(model.progress.glossary, search: search)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Glossar").font(Theme.serif(26, weight: .semibold))
                    Spacer()
                    TextField("Suchen", text: $search).textFieldStyle(.roundedBorder).frame(width: 200)
                }
                Text("\(terms.count) Begriffe in deinen eigenen Worten").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                if terms.isEmpty {
                    Text("Markiere im Lesemodus ein Wort und wähle „Begriff ins Wiki“.").font(Theme.serif(15)).foregroundStyle(Theme.mute)
                        .frame(maxWidth: .infinity, minHeight: 140)
                }
                ForEach(terms) { t in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(t.term).font(Theme.serif(17, weight: .semibold))
                            if Glossary.isNew(t, today: model.today) { Text("neu").font(Theme.sans(10, weight: .semibold)).foregroundStyle(Theme.accent) }
                            Spacer()
                            Button { editing = t } label: { Image(systemName: "pencil") }.buttonStyle(.borderless).help("Bearbeiten")
                            Button(role: .destructive) { model.deleteTerm(t) } label: { Image(systemName: "trash") }.buttonStyle(.borderless).help("Löschen")
                        }
                        Text(t.definition).font(Theme.serif(14.5))
                        if !t.context.isEmpty { Text("„\(t.context)“").font(Theme.serif(12.5)).foregroundStyle(Theme.mute) }
                        if !t.sourceTitle.isEmpty, let u = URL(string: t.sourceURL) {
                            Button(t.sourceTitle) { openWindow(id: "browser", value: BrowserTarget(url: u, title: t.sourceTitle, doneID: nil)) }
                                .buttonStyle(.link).font(Theme.sans(11.5))
                        }
                    }
                    .padding(14).raisedCard(10)
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 18)
            .frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity)
        }
        .sheet(item: $editing) { t in
            GlossarySheet(draft: GlossaryDraft(term: t.term, context: t.context, sourceTitle: t.sourceTitle, sourceURL: t.sourceURL))
        }
    }
}

enum DebugLog {
    static func write(_ s: String) {
        let url = DiskStore.folder.appendingPathComponent("debug.log")
        let line = "\(Date()) \(s)\n"
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        else { try? line.write(to: url, atomically: true, encoding: .utf8) }
    }
}
