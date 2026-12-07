import SwiftUI

/// Primärquellen: Reden, Fotos und Dokumente aus Archiven und Bibliotheken. Die App zeigt nur einen kurzen
/// wörtlichen Auszug und verlinkt das Original; die Einordnung kommt von bpb und Britannica (Nachschlagen).
/// Das CI prüft, dass jeder Auszug wörtlich auf der Originalseite steht.
struct PrimarySource: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case rede, foto, plakat, dokument }

    let id: String
    let date: String
    let kind: Kind
    let title: String
    let excerpt: String
    let lang: String
    let source: String
    let url: String
    let keywords: [String]
    /// Stichwort zum Nachschlagen bei bpb und Britannica
    let lookup: String
    var image: String?
    var credit: String?

    var day: Date? { PrimarySources.parse(date) }
}

extension PrimarySource.Kind {
    var title: String {
        switch self {
        case .rede: "Rede"
        case .foto: "Foto"
        case .plakat: "Plakat"
        case .dokument: "Dokument"
        }
    }
    var symbol: String {
        switch self {
        case .rede: "quote.bubble"
        case .foto: "photo"
        case .plakat: "rectangle.portrait"
        case .dokument: "doc.text"
        }
    }
}

enum PrimarySources {
    struct File: Codable { let sources: [PrimarySource] }

    static let all: [PrimarySource] = {
        guard let url = Bundle.main.url(forResource: "primaerquellen", withExtension: "json", subdirectory: "data"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return f.sources
    }()

    static func parse(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = .current; f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }

    /// Jahrestage: heute, sonst in den nächsten Tagen (höchstens `days` voraus). Nächster Jahrestag zuerst.
    static func anniversaries(_ list: [PrimarySource] = all, on date: Date, days: Int = 3, calendar: Calendar = .current) -> [PrimarySource] {
        let today = calendar.startOfDay(for: date)
        func ahead(_ s: PrimarySource) -> Int? {
            guard let d = s.day else { return nil }
            let c = calendar.dateComponents([.month, .day], from: d)
            for i in 0...days {
                guard let t = calendar.date(byAdding: .day, value: i, to: today) else { continue }
                let tc = calendar.dateComponents([.month, .day], from: t)
                if tc.month == c.month && tc.day == c.day { return i }
            }
            return nil
        }
        return list.compactMap { s in ahead(s).map { (s, $0) } }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// Passende Quellen zu einem Lernpaket: Stichwörter der Quelle im Titel (zählt doppelt) oder in den Schritten
    static func matches(_ list: [PrimarySource] = all, title: String, text: String, limit: Int = 4) -> [PrimarySource] {
        let t = " " + Geo.tokens(title).joined(separator: " ") + " "
        let x = " " + Geo.tokens(text).joined(separator: " ") + " "
        return list.compactMap { s -> (PrimarySource, Int)? in
            var score = 0
            for k in s.keywords {
                let key = " " + Geo.tokens(k).joined(separator: " ")
                if t.contains(key) { score += 2 } else if x.contains(key) { score += 1 }
            }
            return score > 0 ? (s, score) : nil
        }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.date < $1.0.date }
        .prefix(limit).map(\.0)
    }

    static func matches(pack: Pack, limit: Int = 4) -> [PrimarySource] {
        matches(title: pack.title, text: pack.steps.map(\.title).joined(separator: " · "), limit: limit)
    }

    static func dateText(_ s: PrimarySource) -> String {
        s.day?.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "de_AT"))) ?? s.date
    }

    /// „vor 56 Jahren“, wenn der Jahrestag heute ist
    static func yearsAgo(_ s: PrimarySource, now: Date = .now, calendar: Calendar = .current) -> Int? {
        guard let d = s.day else { return nil }
        return calendar.dateComponents([.year], from: d, to: now).year
    }
}

struct PrimarySourceCard: View {
    let source: PrimarySource
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            if let img = source.image.flatMap(URL.init(string:)) {
                AsyncImage(url: img) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { Theme.raise }
                }
                .frame(width: 150, height: 110).clipShape(RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Label("Primärquelle · \(source.kind.title)", systemImage: source.kind.symbol)
                        .font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.amber).textCase(.uppercase)
                    Text(PrimarySources.dateText(source)).font(Theme.mono(11)).foregroundStyle(Theme.faint)
                }
                Text(source.title).font(Theme.serif(18, weight: .semibold))
                Text("„\(source.excerpt)“").font(Theme.serif(16).italic()).fixedSize(horizontal: false, vertical: true)
                if let c = source.credit { Text(c).font(Theme.sans(10.5)).foregroundStyle(Theme.faint) }
                HStack(spacing: 8) {
                    Button { open(source.url, source.title, source.source) } label: { Label("Original: \(source.source)", systemImage: "building.columns") }
                        .buttonStyle(.plain).font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.accent)
                    ForEach(LearningCatalog.shared.lookup, id: \.self) { l in
                        if let u = l.url(for: source.lookup) {
                            Button("Einordnung: \(l.name)") { model.read(ReaderTarget(url: u, title: "\(l.name): \(source.lookup)", source: l.name)) }
                                .buttonStyle(.plain).font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.accent)
                                .padding(.horizontal, 9).padding(.vertical, 3).background(Theme.accentSoft, in: Capsule())
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.amberSoft.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
    }

    private func open(_ url: String, _ title: String, _ src: String) {
        if let u = URL(string: url) { model.read(ReaderTarget(url: u, title: title, source: src)) }
    }
}
