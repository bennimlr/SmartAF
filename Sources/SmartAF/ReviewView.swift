import SwiftUI
import AppKit
import SmartAFCore

/// Review session with the same card types and grades as Schicht Habits.
struct ReviewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow
    let categories: Set<String>?
    let title: String
    var onClose: (() -> Void)? = nil

    @State private var queue: [String] = []
    @State private var index = 0
    @State private var revealed = false
    @State private var done = 0
    @State private var again = 0
    @State private var started = false
    // per card type
    @State private var typed = ""
    @State private var gapInputs: [String] = []
    @State private var clozeResult: (results: [Bool], grade: Grade)?
    @State private var order: [Int] = []
    @State private var seqResult: (positions: [Bool], grade: Grade)?

    var body: some View {
        VStack(spacing: 0) {
            if !started {
                start
            } else if index < queue.count, let card = model.card(queue[index]) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        progressBar
                        cardHead(card)
                        cardBody(for: card)
                    }
                    .padding(28)
                    .frame(maxWidth: 720, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            } else {
                finished
            }
        }
        .navigationTitle(title)
        .onAppear { if onClose != nil { begin() } }
    }

    // MARK: start / end

    private var start: some View {
        let q = model.queue(categories: categories)
        return VStack(spacing: 14) {
            Text("🧠").font(.system(size: 54))
            Text("\(q.ids.count) Karte\(q.ids.count == 1 ? "" : "n") heute dran").font(.title.bold())
            if q.fresh > 0 || q.heldBack > 0 {
                Text("davon \(q.fresh) neu\(q.heldBack > 0 ? " · \(q.heldBack) neue warten auf morgen" : "")").foregroundStyle(.secondary)
            }
            if model.cards.isEmpty { ConnectHint().frame(maxWidth: 460) }
            Button("Los geht's", action: begin).buttonStyle(.borderedProminent).controlSize(.large)
                .disabled(q.ids.isEmpty).keyboardShortcut(.defaultAction)
            let fc = SRS.forecast(model.cards, today: model.today, newLimit: model.settings.newPerDay)
            if !model.cards.isEmpty {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(fc.enumerated()), id: \.offset) { i, n in
                        VStack(spacing: 3) {
                            Text("\(n)").font(.caption2).foregroundStyle(.secondary)
                            RoundedRectangle(cornerRadius: 3).fill(i == 0 ? Color.accentColor : .secondary.opacity(0.4))
                                .frame(width: 26, height: CGFloat(6 + min(90, n * 3)))
                            Text(i == 0 ? "heute" : DayKey.addDays(model.today, i).suffix(2) + ".").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.top, 20)
                Text("Vorschau: Wiederholungen der nächsten 7 Tage").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var finished: some View {
        VStack(spacing: 12) {
            Text("🎉").font(.system(size: 54))
            Text("Geschafft!").font(.title.bold())
            Text("\(done) Karten wiederholt\(again > 0 ? ", \(again)× nochmal" : "") · +\(done * SRS.reviewXP) XP in Schicht Habits")
                .foregroundStyle(.secondary)
            HStack {
                if !model.queue(categories: categories).ids.isEmpty { Button("Weitere Karten", action: begin) }
                if let onClose { Button("Zurück", action: onClose).keyboardShortcut(.defaultAction) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var progressBar: some View {
        HStack {
            ProgressView(value: Double(index), total: Double(max(queue.count, 1)))
            Text("\(index + 1)/\(queue.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            if let onClose { Button("Beenden", action: onClose).controlSize(.small) }
        }
    }

    private func begin() {
        queue = model.queue(categories: categories).ids
        index = 0; done = 0; again = 0
        started = true
        resetCard()
    }

    private func resetCard() {
        revealed = false; typed = ""; clozeResult = nil; seqResult = nil
        if index < queue.count, let c = model.card(queue[index]) {
            gapInputs = Array(repeating: "", count: Cloze.parse(c.text).answers.count)
            order = Answers.shuffledOrder(c.items?.count ?? 0)
        }
    }

    private func grade(_ card: Card, _ g: Grade) {
        model.grade(card, g)
        done += 1
        if g == .again { again += 1 }
        index += 1
        resetCard()
    }

    // MARK: card

    @ViewBuilder private func cardHead(_ c: Card) -> some View {
        let cat = CardCategories.of(c.category)
        VStack(alignment: .leading, spacing: 6) {
            Text("\(cat.emoji) \(cat.label) · \(c.type.icon) \(c.type.label)").font(.caption).foregroundStyle(.secondary)
            Text(c.type == .cloze && c.autoTitle == true ? "Füll die Lücken" : c.title).font(.title.bold())
                .fixedSize(horizontal: false, vertical: true)
            if let u = URL(string: c.url), !c.url.isEmpty {
                Button("\(u.host ?? c.url) ↗") {
                    LinkOpener(model: model, openWindow: openWindow, openURL: openURL).open(c.url, title: c.title, paid: false, doneID: nil)
                }.buttonStyle(.link).font(.callout)
            }
        }
    }

    @ViewBuilder private func cardBody(for c: Card) -> some View {
        switch c.type {
        case .why: why(c)
        case .cloze: cloze(c)
        case .sequence: sequence(c)
        case .image: image(c)
        default: classic(c)
        }
    }

    private func classic(_ c: Card) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if !revealed {
                Text("Erinnere dich erst selbst: Was weißt du noch darüber?").foregroundStyle(.secondary)
                Button("Aufdecken") { revealed = true }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.space, modifiers: [])
            } else {
                AnswerBox(text: c.answerText.isEmpty ? "(Keine Notiz auf der Karte)" : c.answerText)
                GradeButtons(card: c, grades: Grade.allCases) { grade(c, $0) }
            }
        }
    }

    private func why(_ c: Card) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if !revealed {
                TextEditor(text: $typed).font(.body).frame(minHeight: 120)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.secondary.opacity(0.3)))
                Text("Erst selbst formulieren – Stichworte und Pfeile reichen (A → B → C).").font(.caption).foregroundStyle(.secondary)
                Button("Musterantwort zeigen") { revealed = true }.buttonStyle(.borderedProminent)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading) { Text("Deine Antwort").font(.caption).foregroundStyle(.secondary); AnswerBox(text: typed.isEmpty ? "(nichts geschrieben)" : typed, highlight: false) }
                    VStack(alignment: .leading) { Text("Musterantwort").font(.caption).foregroundStyle(.secondary); AnswerBox(text: c.text) }
                }
                Text("Vergleiche ehrlich: Hattest du die wichtigsten Ursachen und Folgen?").font(.callout).foregroundStyle(.secondary)
                GradeButtons(card: c, grades: [.again, .hard, .good], labels: ["Nicht gewusst", "Teilweise", "Gewusst"]) { grade(c, $0) }
            }
        }
    }

    private func cloze(_ c: Card) -> some View {
        let cz = Cloze.parse(c.text)
        return VStack(alignment: .leading, spacing: 14) {
            FlowText(segments: cz.segments, answers: cz.answers, inputs: $gapInputs, results: clozeResult?.results)
            if let r = clozeResult {
                Text(r.grade == .good ? "✅ Komplett richtig" : r.grade == .hard ? "🟡 Teilweise richtig" : "❌ Noch nicht").font(.headline)
                Button("Weiter · nächste in \(model.preview(c, r.grade)) T") { grade(c, r.grade) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            } else {
                Button("Prüfen") { clozeResult = cz.check(gapInputs) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
    }

    private func sequence(_ c: Card) -> some View {
        let items = c.items ?? []
        return VStack(alignment: .leading, spacing: 10) {
            Text("Bring in die richtige Reihenfolge:").foregroundStyle(.secondary)
            ForEach(Array(order.enumerated()), id: \.element) { pos, orig in
                HStack {
                    if let r = seqResult { Image(systemName: r.positions[pos] ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(r.positions[pos] ? .green : .red) }
                    Text(orig < items.count ? items[orig] : "")
                    Spacer()
                    if seqResult == nil {
                        Button { move(pos, -1) } label: { Image(systemName: "chevron.up") }.disabled(pos == 0)
                        Button { move(pos, 1) } label: { Image(systemName: "chevron.down") }.disabled(pos == order.count - 1)
                    }
                }
                .padding(10)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
            }
            if let r = seqResult {
                AnswerBox(text: c.answerText)
                Button("Weiter · nächste in \(model.preview(c, r.grade)) T") { grade(c, r.grade) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            } else {
                Button("Prüfen") { seqResult = Answers.checkSequence(order) }.buttonStyle(.borderedProminent)
            }
        }
    }

    private func move(_ pos: Int, _ by: Int) {
        let to = pos + by
        guard order.indices.contains(to) else { return }
        order.swapAt(pos, to)
    }

    private func image(_ c: Card) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            OccludedImage(source: c.image ?? "", masks: c.masks ?? [], open: revealed)
            if !revealed {
                Text("Was ist unter den Feldern? Erst selbst überlegen.").foregroundStyle(.secondary)
                Button("Aufdecken") { revealed = true }.buttonStyle(.borderedProminent).keyboardShortcut(.space, modifiers: [])
            } else {
                AnswerBox(text: c.answerText)
                GradeButtons(card: c, grades: Grade.allCases) { grade(c, $0) }
            }
        }
    }
}

struct AnswerBox: View {
    let text: String
    var highlight = true
    var body: some View {
        Text(text)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(highlight ? Color.accentColor.opacity(0.1) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct GradeButtons: View {
    @Environment(AppModel.self) private var model
    let card: Card
    let grades: [Grade]
    var labels: [String]? = nil
    let action: (Grade) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Wie gut wusstest du es?").font(.callout).foregroundStyle(.secondary)
            HStack {
                ForEach(Array(grades.enumerated()), id: \.offset) { i, g in
                    Button { action(g) } label: {
                        VStack(spacing: 2) {
                            Text(g.emoji).font(.title2)
                            Text(labels?[i] ?? g.label).font(.callout.bold())
                            Text("\(model.preview(card, g)) T").font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                    }
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: [])
                    .help("Taste \(i + 1)")
                }
            }
        }
    }
}

/// Cloze text with text fields in the gaps
struct FlowText: View {
    let segments: [Cloze.Segment]
    let answers: [String]
    @Binding var inputs: [String]
    let results: [Bool]?

    var body: some View {
        WrapLayout(spacing: 4) {
            ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                switch seg {
                case .text(let t):
                    ForEach(Array(t.split(separator: " ", omittingEmptySubsequences: true).enumerated()), id: \.offset) { _, w in
                        Text(String(w)).font(.title3)
                    }
                case .gap(let i):
                    if let results {
                        Text(results[i] ? answers[i] : "\(inputs[safe: i] ?? "") → \(answers[i])")
                            .font(.title3.bold())
                            .padding(.horizontal, 6)
                            .background((results[i] ? Color.green : .red).opacity(0.18), in: RoundedRectangle(cornerRadius: 5))
                    } else if i < inputs.count {
                        TextField("…", text: $inputs[i]).textFieldStyle(.roundedBorder).frame(width: 140).font(.title3)
                    }
                }
            }
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// Simple flow layout for the cloze sentence
struct WrapLayout: Layout {
    var spacing: CGFloat = 4
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        var x: CGFloat = 0, y: CGFloat = 0, lineH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > width, x > 0 { x = 0; y += lineH + spacing; lineH = 0 }
            x += sz.width + spacing
            lineH = max(lineH, sz.height)
        }
        return CGSize(width: width, height: y + lineH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += lineH + spacing; lineH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            lineH = max(lineH, sz.height)
        }
    }
}

/// Image card: data URL or web URL, with numbered covered spots
struct OccludedImage: View {
    let source: String
    let masks: [Mask]
    let open: Bool

    var body: some View {
        Group {
            if let img = nsImage {
                Image(nsImage: img).resizable().scaledToFit()
                    .overlay {
                        GeometryReader { geo in
                            ForEach(Array(masks.enumerated()), id: \.offset) { i, m in
                                let rect = CGRect(x: m.x * geo.size.width, y: m.y * geo.size.height, width: m.w * geo.size.width, height: m.h * geo.size.height)
                                ZStack {
                                    RoundedRectangle(cornerRadius: 4).fill(open ? Color.green.opacity(0.25) : Color.orange)
                                    Text(open ? (m.label ?? "\(i + 1)") : "\(i + 1)").font(.caption.bold()).foregroundStyle(open ? .primary : Color.white)
                                }
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)
                            }
                        }
                    }
            } else if let url = URL(string: source), source.hasPrefix("http") {
                AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { ProgressView() }
            } else {
                Text("(Bild nicht verfügbar)").foregroundStyle(.secondary)
            }
        }
        .frame(maxHeight: 420)
    }

    private var nsImage: NSImage? {
        guard source.hasPrefix("data:"), let comma = source.firstIndex(of: ","),
              let data = Data(base64Encoded: String(source[source.index(after: comma)...])) else { return nil }
        return NSImage(data: data)
    }
}
