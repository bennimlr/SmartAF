import SwiftUI

/// Wahlkalender: anstehende nationale Wahlen laut IFES ElectionGuide (Stand in data/wahlen.json),
/// mit Hintergrund zum Nachschlagen bei bpb und Britannica. Keine Prognosen.
struct Election: Codable, Identifiable, Hashable {
    let date: String
    let tentative: Bool
    let country: String
    let bodies: [String]

    var id: String { "\(country)-\(date)" }
    var day: Date? { Elections.parse(date) }
    var countryName: String { Elections.name(country) }
    var title: String { bodies.joined(separator: ", ") }
}

enum Elections {
    struct File: Codable { let source: String; let sourceURL: String; let asOf: String; let elections: [Election] }

    static let file: File = {
        guard let url = Bundle.main.url(forResource: "wahlen", withExtension: "json", subdirectory: "data"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else {
            return File(source: "IFES ElectionGuide", sourceURL: "https://www.electionguide.org/elections/type/upcoming/", asOf: "", elections: [])
        }
        return f
    }()

    static func parse(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = .current; f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }

    static func name(_ iso: String) -> String {
        Geo.byID[iso]?.name ?? Locale(identifier: "de_AT").localizedString(forRegionCode: iso) ?? iso
    }

    /// Ab heute, chronologisch
    static func upcoming(_ list: [Election] = file.elections, now: Date = .now) -> [Election] {
        let today = Calendar.current.startOfDay(for: now)
        return list.filter { ($0.day ?? .distantPast) >= today }.sorted { $0.date < $1.date }
    }

    static func next(for iso: String, now: Date = .now) -> Election? { upcoming(now: now).first { $0.country == iso } }

    static var asOfText: String {
        guard let d = parse(file.asOf) else { return file.asOf }
        return d.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "de_AT")))
    }

    static func dayText(_ e: Election) -> String {
        guard let d = e.day else { return e.date }
        let s = d.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "de_AT")))
        return e.tentative ? "ca. " + s : s
    }

    /// Nachschlagen: bpb auf Deutsch („Wahl in Frankreich“), Britannica mit englischem Ländernamen
    static func lookups(_ e: Election) -> [(name: String, url: URL)] {
        let en = Locale(identifier: "en_US").localizedString(forRegionCode: e.country) ?? e.countryName
        return LearningCatalog.shared.lookup.compactMap { l in
            let q = l.name == "Britannica" ? en : "Wahl \(e.countryName)"
            return l.url(for: q).map { (l.name, $0) }
        }
    }
}

struct ElectionRow: View {
    let election: Election
    var showCountry = true
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(Elections.dayText(election)).font(Theme.mono(11)).foregroundStyle(election.tentative ? Theme.faint : Theme.accent)
                if election.tentative {
                    Text("Termin offen").font(Theme.sans(10, weight: .medium)).foregroundStyle(Theme.mute)
                        .padding(.horizontal, 5).padding(.vertical, 1).overlay(Capsule().strokeBorder(Theme.line))
                }
            }
            if showCountry { Text(election.countryName).font(Theme.sans(13.5, weight: .semibold)) }
            Text(election.title).font(Theme.serif(14)).foregroundStyle(showCountry ? Theme.mute : Theme.fg)
            HStack(spacing: 6) {
                ForEach(Elections.lookups(election), id: \.name) { l in
                    Button(l.name) { model.read(ReaderTarget(url: l.url, title: "\(l.name): Wahl \(election.countryName)", source: l.name)) }
                        .buttonStyle(.plain).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.accent)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(Theme.accentSoft, in: Capsule())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Monitor-Übersicht: die nächsten Wahlen
struct ElectionsSection: View {
    var limit = 6
    var onSelect: (String) -> Void = { _ in }

    var body: some View {
        let list = Elections.upcoming()
        VStack(alignment: .leading, spacing: 10) {
            Kicker(text: "Wahlkalender").usageSection("Wahlkalender")
            if list.isEmpty {
                Text("Keine anstehenden Wahlen im gespeicherten Kalender.").font(Theme.sans(12)).foregroundStyle(Theme.faint)
            }
            ForEach(list.prefix(limit)) { e in
                ElectionRow(election: e)
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect(e.country) }
            }
            Text("Nationale Wahlen laut \(Elections.file.source), Stand \(Elections.asOfText)")
                .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
        }
        .accessibilityIdentifier("wahlkalender")
    }
}
