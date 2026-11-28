import SwiftUI
import SmartAFCore

/// "Ich habe 10 Minuten": all chrome hidden, 5 segments and a countdown; esc ends.
struct SessionView: View {
    @Environment(AppModel.self) private var model
    let steps: [TenMinutes.Step]
    @State private var index = 0
    @State private var revealed = false
    @State private var left = TenMinutes.seconds
    @State private var reflection = ""
    @State private var finished = false
    @FocusState private var focus: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.line).frame(height: 1)
            Group {
                if finished || index >= steps.count { done } else { content(steps[index]) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if !finished && index < steps.count { upcoming }
        }
        .background(Theme.bg)
        .foregroundStyle(Theme.fg)
        .focusable()
        .focused($focus)
        .focusEffectDisabled()
        .onAppear { focus = true }
        .onKeyPress(.escape) { model.endSession(); return .handled }
        .onKeyPress(.space) { if case .card = current, !revealed { withAnimation(Motion.fade) { revealed = true }; return .handled }; return .ignored }
        .onKeyPress(characters: CharacterSet(charactersIn: "1234")) { press in
            guard revealed, case .card(let id) = current, let card = model.card(id), let n = Int(press.characters), let g = Grade(rawValue: n - 1) else { return .ignored }
            grade(card, g); return .handled
        }
        .task {
            while !Task.isCancelled && left > 0 {
                try? await Task.sleep(for: .seconds(1))
                left -= 1
            }
        }
    }

    var current: TenMinutes.Step? { steps.indices.contains(index) ? steps[index] : nil }

    var header: some View {
        HStack(spacing: 16) {
            Button { model.endSession() } label: { HStack(spacing: 4) { KeyChip(text: "esc"); Text("Beenden").font(Theme.sans(12)) } }
                .buttonStyle(.plain).foregroundStyle(Theme.mute)
            HStack(spacing: 4) {
                ForEach(steps.indices, id: \.self) { i in
                    Capsule().fill(i < index || finished ? Theme.accent : (i == index ? Theme.fg : Theme.line)).frame(height: 4)
                }
            }
            .frame(maxWidth: 420)
            if let c = current, !finished {
                Text("Karte \(index + 1) von \(steps.count) · \(c.label)").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
            }
            Spacer()
            Text(TenMinutes.countdown(left)).font(Theme.mono(13)).foregroundStyle(left < 60 ? Theme.amber : Theme.mute)
        }
        .padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 14)
    }

    @ViewBuilder func content(_ step: TenMinutes.Step) -> some View {
        switch step {
        case .card(let id):
            if let card = model.card(id) { cardView(card) } else { skip }
        case .reflection(let id):
            if let h = model.progress.highlights[id], !h.deleted { reflectionView(h) } else { skip }
        case .read(let id):
            if let f = model.feedItems.values.joined().first(where: { $0.id == id }) {
                VStack(spacing: 0) {
                    ReaderPage(target: OpenTarget(item: model.learnItem(f), feed: f)).id(f.id)
                    nextBar("Gelesen – weiter")
                }
            } else { skip }
        case .clip(let id, let start, _):
            if let f = model.feedItems.values.joined().first(where: { $0.id == id }) {
                VStack(spacing: 0) {
                    VideoPage(target: OpenTarget(item: model.learnItem(f), feed: f, chapters: f.chapters ?? [], start: start)).id(f.id)
                    nextBar("Clip gesehen – weiter")
                }
            } else { skip }
        }
    }

    var skip: some View {
        Button("Weiter") { next() }.onAppear { next() }
    }

    func cardView(_ c: Card) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("\(CardCategories.of(c.categoryKey).emoji) \(CardCategories.of(c.categoryKey).label)").font(Theme.sans(12)).foregroundStyle(Theme.mute)
            Text(c.type == .cloze && (c.title.isEmpty || c.autoTitle == true) ? "Füll die Lücken" : (c.title.isEmpty ? String(c.text.prefix(80)) : c.title))
                .font(Theme.serif(28, weight: .semibold))
            if c.type == .cloze {
                Text(Cloze.parse(c.text).segments.map { seg -> String in
                    switch seg { case .text(let t): t; case .gap: "_____" }
                }.joined()).font(Theme.serif(18))
            }
            if revealed {
                Text(c.answerText).font(Theme.serif(18)).textSelection(.enabled)
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).raisedCard(10)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                HStack(spacing: 10) {
                    ForEach(Grade.allCases, id: \.self) { g in
                        Button { grade(c, g) } label: {
                            VStack(spacing: 2) {
                                Text("\(g.rawValue + 1)  \(g.label)").font(Theme.sans(13, weight: .semibold))
                                Text(Self.days(model.preview(c, g))).font(Theme.mono(10.5)).foregroundStyle(Theme.mute)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 8).raisedCard(8)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Button { withAnimation(Motion.fade) { revealed = true } } label: {
                    HStack(spacing: 6) { Text("Antwort zeigen"); KeyChip(text: "Space") }
                }
            }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .padding(40)
    }

    func reflectionView(_ h: Highlight) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(TenMinutes.reflectionPrompt).font(Theme.serif(24, weight: .semibold))
            if !h.quote.isEmpty {
                Text("„\(h.quote)“").font(Theme.serif(17)).padding(.horizontal, 4).background(Theme.amberSoft)
            }
            Text(h.note).font(Theme.serif(15)).foregroundStyle(Theme.mute)
            Text("\(h.itemTitle) · \(h.source) · markiert am \(h.created)").font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
            TextEditor(text: $reflection).font(Theme.serif(15)).scrollContentBackground(.hidden)
                .frame(minHeight: 90).padding(8).background(Theme.raise, in: RoundedRectangle(cornerRadius: 8)).hairline(8)
            Text("Optional – wird an deine Notiz angehängt.").font(Theme.sans(11)).foregroundStyle(Theme.faint)
            HStack {
                Spacer()
                Button("Weiter") {
                    let r = reflection.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !r.isEmpty { model.updateHighlightNote(h, h.note + "\n\nNachgedacht am \(model.today): " + r) }
                    reflection = ""
                    next()
                }
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .padding(40)
    }

    func nextBar(_ title: String) -> some View {
        HStack { Spacer(); Button(title) { next() }.buttonStyle(.borderedProminent).tint(Theme.accent) }
            .padding(14).background(Theme.side)
    }

    var upcoming: some View {
        HStack(spacing: 8) {
            Text("Danach:").font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
            ForEach(Array(steps.enumerated()).filter { $0.offset > index }, id: \.offset) { _, s in
                Text(s.label).font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
                    .padding(.horizontal, 8).padding(.vertical, 2).overlay(Capsule().strokeBorder(Theme.line))
            }
            Spacer()
        }
        .padding(.horizontal, 24).padding(.vertical, 10)
    }

    var done: some View {
        VStack(spacing: 14) {
            Text("Geschafft").font(Theme.serif(30, weight: .semibold))
            Text("\(steps.filter { if case .card = $0 { return true }; return false }.count) Karten wiederholt · \(TenMinutes.countdown(left).replacingOccurrences(of: "noch ", with: "")) übrig")
                .font(Theme.sans(13)).foregroundStyle(Theme.mute)
            Button("Zurück") { model.endSession() }.keyboardShortcut(.defaultAction)
        }
    }

    func grade(_ c: Card, _ g: Grade) {
        model.grade(c, g)
        next()
    }

    func next() {
        withAnimation(Motion.spring) {
            revealed = false
            if index + 1 >= steps.count { finished = true } else { index += 1 }
        }
    }

    static func days(_ n: Int) -> String { n <= 1 ? "1 Tag" : "\(n) Tage" }
}
