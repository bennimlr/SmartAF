import SwiftUI
import AVFoundation
import NaturalLanguage
import SmartAFCore

/// Reads your recent highlights and notes aloud (AVSpeechSynthesizer, German voice; English quotes in English)
@MainActor
@Observable
final class BriefingPlayer: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private(set) var parts: [Briefing.Part] = []
    private(set) var current: Int?
    var isSpeaking: Bool { current != nil }

    override init() {
        super.init()
        synth.delegate = self
    }

    func start(_ parts: [Briefing.Part]) {
        stop()
        self.parts = parts
        guard !parts.isEmpty else { return }
        for p in parts {
            let u = AVSpeechUtterance(string: p.text)
            let r = NLLanguageRecognizer(); r.processString(p.text)
            u.voice = AVSpeechSynthesisVoice(language: r.dominantLanguage == .english ? "en-GB" : "de-DE")
            u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
            u.postUtteranceDelay = 0.6
            synth.speak(u)
        }
        current = 0
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
        current = nil
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let text = utterance.speechString
        MainActor.assumeIsolated { current = parts.firstIndex { $0.text == text } ?? current }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let text = utterance.speechString
        MainActor.assumeIsolated { if parts.last?.text == text { current = nil } }
    }
}

struct BriefingPage: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let parts = Briefing.parts(Array(model.progress.highlights.values), today: model.today)
        let b = model.briefing
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Audio-Briefing").font(Theme.serif(26, weight: .semibold))
                        Text("Deine Highlights und Notizen der letzten 14 Tage · ca. \(Briefing.minutes(parts)) Min")
                            .font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                    }
                    Spacer()
                    Button { b.isSpeaking ? b.stop() : b.start(parts) } label: {
                        HStack(spacing: 6) { Image(systemName: b.isSpeaking ? "stop.fill" : "play.fill"); Text(b.isSpeaking ? "Stopp" : "Vorlesen"); KeyChip(text: "⌘⇧A") }
                    }
                    .disabled(parts.isEmpty)
                }
                if parts.isEmpty {
                    Text("Noch keine Highlights in den letzten 14 Tagen.").font(Theme.serif(15)).foregroundStyle(Theme.mute)
                        .frame(maxWidth: .infinity, minHeight: 140)
                }
                ForEach(Array(parts.enumerated()), id: \.offset) { i, p in
                    Text(p.text).font(Theme.serif(15))
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(b.current == i ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 8))
                        .hairline(8)
                }
                Text("Vorgelesen wird nur, was du markiert und selbst geschrieben hast – mit der Systemstimme des Macs.")
                    .font(Theme.sans(11)).foregroundStyle(Theme.faint)
            }
            .padding(.horizontal, 32).padding(.vertical, 18)
            .frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity)
        }
    }
}

/// Wissens-Graph: items (blue), highlights (amber), glossary terms (grey); click a node to open it
struct GraphPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL
    @State private var graph: (nodes: [KnowledgeGraph.Node], edges: [KnowledgeGraph.Edge]) = ([], [])
    @State private var pos: [String: (x: Double, y: Double)] = [:]
    @State private var hover: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Wissens-Graph").font(Theme.serif(26, weight: .semibold))
                Spacer()
                legend
            }
            Text("\(graph.nodes.filter { $0.kind == .item }.count) Inhalte · \(graph.nodes.filter { $0.kind == .highlight }.count) Highlights · \(graph.nodes.filter { $0.kind == .term }.count) Begriffe – verbunden über gemeinsame Begriffe")
                .font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
            GeometryReader { g in
                let size = g.size
                ZStack {
                    Canvas { ctx, sz in
                        for e in graph.edges {
                            guard let a = pos[e.a], let b = pos[e.b] else { continue }
                            var path = Path()
                            path.move(to: CGPoint(x: a.x * sz.width, y: a.y * sz.height))
                            path.addLine(to: CGPoint(x: b.x * sz.width, y: b.y * sz.height))
                            ctx.stroke(path, with: .color(Theme.line), lineWidth: 1)
                        }
                        for n in graph.nodes {
                            guard let p = pos[n.id] else { continue }
                            let r: CGFloat = n.kind == .item ? 7 : (n.kind == .term ? 5 : 4)
                            let rect = CGRect(x: p.x * sz.width - r, y: p.y * sz.height - r, width: 2 * r, height: 2 * r)
                            ctx.fill(Path(ellipseIn: rect), with: .color(color(n)))
                            if n.kind != .highlight || hover == n.id {
                                let label = n.label.count > 34 ? String(n.label.prefix(32)) + "…" : n.label
                                ctx.draw(Text(label).font(n.kind == .term ? Theme.sans(10.5, weight: .semibold) : Theme.serif(11)).foregroundColor(Theme.mute),
                                         at: CGPoint(x: p.x * sz.width, y: p.y * sz.height + r + 8))
                            }
                        }
                    }
                    Color.clear.contentShape(Rectangle())
                        .onContinuousHover { phase in
                            if case .active(let loc) = phase { hover = nearest(loc, size)?.id } else { hover = nil }
                        }
                        .onTapGesture { loc in if let n = nearest(loc, size) { open(n) } }
                }
            }
            .background(Theme.raise, in: RoundedRectangle(cornerRadius: 10))
            .hairline(10)
        }
        .padding(.horizontal, 32).padding(.vertical, 18)
        .task { rebuild() }
    }

    var legend: some View {
        HStack(spacing: 12) {
            ForEach([("Inhalt", Theme.accent), ("Highlight", Theme.amber), ("Begriff", Theme.mute)], id: \.0) { l, c in
                HStack(spacing: 4) { Circle().fill(c).frame(width: 8, height: 8); Text(l).font(Theme.sans(11)).foregroundStyle(Theme.mute) }
            }
        }
    }

    func color(_ n: KnowledgeGraph.Node) -> Color {
        switch n.kind { case .item: Theme.accent; case .highlight: Theme.amber; case .term: Theme.mute }
    }

    func rebuild() {
        let g = KnowledgeGraph.build(items: Array(model.progress.items.values), highlights: Array(model.progress.highlights.values),
                                     terms: Array(model.progress.glossary.values)) { TextCache.load($0).map { String($0.prefix(4000)) } ?? "" }
        graph = g
        pos = KnowledgeGraph.layout(g.nodes, g.edges)
    }

    func nearest(_ loc: CGPoint, _ size: CGSize) -> KnowledgeGraph.Node? {
        graph.nodes.min { a, b in dist(a, loc, size) < dist(b, loc, size) }.flatMap { dist($0, loc, size) < 14 ? $0 : nil }
    }

    func dist(_ n: KnowledgeGraph.Node, _ loc: CGPoint, _ size: CGSize) -> CGFloat {
        guard let p = pos[n.id] else { return .infinity }
        return hypot(p.x * size.width - loc.x, p.y * size.height - loc.y)
    }

    func open(_ n: KnowledgeGraph.Node) {
        let jump = Jump(model: model, openWindow: openWindow, openURL: openURL)
        switch n.kind {
        case .item: if let it = model.progress.items[String(n.id.dropFirst(2))] { jump.item(it) }
        case .highlight: if let h = model.progress.highlights[String(n.id.dropFirst(2))] { jump.highlight(h) }
        case .term: model.page = .glossary
        }
    }
}
