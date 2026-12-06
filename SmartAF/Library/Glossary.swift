import Foundation
import SwiftUI
import Observation

/// Eigenes Glossar: Begriffe, die du beim Lesen markierst. Erklärt wird nicht von der App,
/// sondern über Links zu Nachschlagewerken (Britannica, bpb). Liegt als JSON im App-Ordner.
@MainActor @Observable
final class Glossary {
    static let shared = Glossary()

    struct Term: Codable, Identifiable, Hashable {
        var id: UUID = UUID()
        var term: String
        var added: Date
        /// Seite, auf der der Begriff vorkam
        var url: String?
        var itemTitle: String?
        /// Eigene Notiz (z. B. Merksatz)
        var note: String = ""
    }

    private(set) var terms: [Term] = []
    @ObservationIgnored private let file: URL?

    init(file: URL? = Glossary.defaultFile) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let t = try? JSONDecoder().decode([Term].self, from: data) {
            terms = t
        }
    }

    nonisolated static var defaultFile: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("SmartAF") else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("glossar.json")
    }

    /// Begriff aus einer Auswahl: getrimmt, ohne Satzzeichen am Rand, höchstens 6 Wörter
    nonisolated static func clean(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters).union(.symbols))
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        guard !t.isEmpty, t.count <= 80, t.split(separator: " ").count <= 6 else { return nil }
        return t
    }

    /// Fügt hinzu (ohne Doppelte, Groß/Kleinschreibung egal). Gibt den Eintrag zurück.
    @discardableResult
    func add(_ raw: String, url: URL? = nil, itemTitle: String? = nil) -> Term? {
        guard let t = Self.clean(raw) else { return nil }
        if let existing = terms.first(where: { $0.term.compare(t, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            return existing
        }
        let term = Term(term: t, added: .now, url: url?.absoluteString, itemTitle: itemTitle)
        terms.append(term)
        save()
        return term
    }

    func contains(_ raw: String) -> Bool {
        guard let t = Self.clean(raw) else { return false }
        return terms.contains { $0.term.compare(t, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    func setNote(_ id: UUID, _ note: String) {
        guard let i = terms.firstIndex(where: { $0.id == id }) else { return }
        terms[i].note = note
        save()
    }

    func remove(_ id: UUID) {
        terms.removeAll { $0.id == id }
        save()
    }

    /// Alphabetisch, nach Anfangsbuchstaben gruppiert (Umlaute bei ihrem Grundbuchstaben)
    func grouped(query: String = "") -> [(letter: String, terms: [Term])] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let list = terms.filter { q.isEmpty || [$0.term, $0.note, $0.itemTitle ?? ""].contains { $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil } }
            .sorted { $0.term.localizedCompare($1.term) == .orderedAscending }
        let groups = Dictionary(grouping: list) { t in
            String(t.term.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "de")).prefix(1)).uppercased()
        }
        return groups.keys.sorted().map { ($0, groups[$0]!) }
    }

    private func save() {
        guard let file, let data = try? JSONEncoder().encode(terms) else { return }
        try? data.write(to: file, options: .atomic)
    }
}

struct GlossaryView: View {
    let query: String
    @State private var glossary = Glossary.shared
    @State private var newTerm = ""
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle").foregroundStyle(Theme.accent)
                    TextField("Begriff hinzufügen, z. B. „Leitzins“", text: $newTerm).textFieldStyle(.plain)
                        .onSubmit { glossary.add(newTerm); newTerm = "" }
                }
                .padding(8).hairline(8).padding(.bottom, 6)
                Text("Beim Lesen: Begriff auswählen, Rechtsklick → „Ins Glossar“. Erklärungen kommen aus Britannica und bpb, nicht aus der App.")
                    .font(Theme.sans(11.5)).foregroundStyle(Theme.faint).padding(.bottom, 10)
                let groups = glossary.grouped(query: query)
                if groups.isEmpty {
                    EmptyHint(text: glossary.terms.isEmpty ? "Noch keine Begriffe." : "Keine Treffer.")
                }
                ForEach(groups, id: \.letter) { g in
                    Text(g.letter).font(Theme.serif(22, weight: .bold)).foregroundStyle(Theme.accent).padding(.top, 16).padding(.bottom, 4)
                    ForEach(g.terms) { t in
                        GlossaryRow(term: t, glossary: glossary)
                        Divider().overlay(Theme.line)
                    }
                }
            }
            .frame(maxWidth: Theme.readingWidth + 80, alignment: .leading)
            .padding(.horizontal, 40).padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
    }
}

struct GlossaryRow: View {
    let term: Glossary.Term
    let glossary: Glossary
    @State private var note = ""
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(term.term).font(Theme.serif(19, weight: .semibold))
                Spacer()
                ForEach(LearningCatalog.shared.lookup, id: \.self) { l in
                    if let u = l.url(for: term.term) {
                        Button(l.name) { model.read(ReaderTarget(url: u, title: "\(l.name): \(term.term)", source: l.name)) }
                            .buttonStyle(.plain).font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.accent)
                            .padding(.horizontal, 9).padding(.vertical, 4).background(Theme.accentSoft, in: Capsule())
                            .help("„\(term.term)“ bei \(l.name) nachschlagen")
                    }
                }
            }
            TextField("Eigene Notiz …", text: $note, axis: .vertical).textFieldStyle(.plain).font(Theme.serif(15)).foregroundStyle(Theme.fg)
                .onSubmit { glossary.setNote(term.id, note) }
                .onChange(of: note) { _, v in if v != term.note { glossary.setNote(term.id, v) } }
            if let t = term.itemTitle, let u = term.url.flatMap(URL.init(string:)) {
                Button { model.read(ReaderTarget(url: u, title: t)) } label: {
                    Label("aus: \(t)", systemImage: "link").font(Theme.sans(11.5)).foregroundStyle(Theme.mute).lineLimit(1)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
        .onAppear { note = term.note }
        .contextMenu { Button("Aus dem Glossar entfernen", role: .destructive) { glossary.remove(term.id) } }
    }
}
