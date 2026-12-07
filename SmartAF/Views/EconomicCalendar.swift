import SwiftUI

/// Wirtschaftskalender: Zinsentscheide der Notenbanken und wichtige Daten (Inflation, Arbeitsmarkt) aus den
/// offiziellen Kalendern von EZB, Fed, Bank of England, SNB, Eurostat, Statistik Austria und BLS.
/// Stand in data/wirtschaftskalender.json. Keine Prognosen, keine Erwartungswerte.
struct EconEvent: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case zinsen, inflation, arbeit }

    let date: String
    let kind: Kind
    let title: String
    let region: String
    let source: String
    let url: String
    /// Uhrzeit in der Zeitzone der Quelle (z. B. 14:00 in New York)
    var time: String?
    var tz: String?
    /// Berichtsmonat bei Daten („Nov. 2026“)
    var ref: String?

    var id: String { "\(date)-\(title)" }
}

enum EconCalendar {
    struct File: Codable { let asOf: String; let events: [EconEvent] }

    static let file: File = {
        guard let url = Bundle.main.url(forResource: "wirtschaftskalender", withExtension: "json", subdirectory: "data"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return File(asOf: "", events: []) }
        return f
    }()

    /// Zeitpunkt des Termins. Mit Uhrzeit in der Zeitzone der Quelle, sonst Tagesbeginn hier.
    static func moment(_ e: EconEvent) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        if let t = e.time, let z = e.tz.flatMap(TimeZone.init(identifier:)) {
            f.timeZone = z; f.dateFormat = "yyyy-MM-dd HH:mm"
            return f.date(from: e.date + " " + t)
        }
        f.timeZone = .current; f.dateFormat = "yyyy-MM-dd"
        return f.date(from: e.date)
    }

    /// Ab heute, chronologisch (Termine von heute bleiben den ganzen Tag stehen)
    static func upcoming(_ list: [EconEvent] = file.events, now: Date = .now, calendar: Calendar = .current) -> [EconEvent] {
        let today = calendar.startOfDay(for: now)
        return list.compactMap { e in moment(e).map { (e, $0) } }
            .filter { calendar.startOfDay(for: $0.1) >= today }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
    }

    /// Termine nach Tag gruppiert (Ortszeit)
    static func byDay(_ list: [EconEvent], calendar: Calendar = .current) -> [(day: Date, events: [EconEvent])] {
        var out: [(day: Date, events: [EconEvent])] = []
        for e in list {
            guard let m = moment(e) else { continue }
            let d = calendar.startOfDay(for: m)
            if out.last?.day == d { out[out.count - 1].events.append(e) } else { out.append((d, [e])) }
        }
        return out
    }

    /// Uhrzeit hier („20:00“), nur wenn die Quelle eine nennt
    static func localTime(_ e: EconEvent, zone: TimeZone = .current) -> String? {
        guard e.time != nil, let m = moment(e) else { return nil }
        let f = DateFormatter()
        f.timeZone = zone; f.dateFormat = "HH:mm"
        return f.string(from: m)
    }

    static func dayText(_ d: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(d, inSameDayAs: now) { return "Heute" }
        if let t = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(d, inSameDayAs: t) { return "Morgen" }
        return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "de_AT")))
    }

    static var asOfText: String {
        guard let d = Elections.parse(file.asOf) else { return file.asOf }
        return d.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "de_AT")))
    }

    /// Was steckt dahinter: eine Erklärquelle aus dem Lernkatalog
    static func explainer(_ kind: EconEvent.Kind) -> Resource? {
        let term = switch kind {
        case .zinsen: "Leitzins der Zentralbank"
        case .inflation: "Inflation"
        case .arbeit: "Arbeitsmarkt"
        }
        return Background.matches(title: term, topic: .wirtschaft, limit: 1).first?.resource
    }
}

extension EconEvent.Kind {
    var symbol: String {
        switch self {
        case .zinsen: "building.columns"
        case .inflation: "cart"
        case .arbeit: "person.2"
        }
    }
    var color: Color {
        switch self {
        case .zinsen: Theme.accent
        case .inflation: Theme.amber
        case .arbeit: Theme.good
        }
    }
}

struct EconEventRow: View {
    let event: EconEvent
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: event.kind.symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(event.kind.color)
                .frame(width: 16).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if let t = EconCalendar.localTime(event) { Text(t).font(Theme.mono(11)).foregroundStyle(Theme.accent) }
                    Text(event.title).font(Theme.sans(12.5, weight: .semibold)).lineLimit(1)
                }
                HStack(spacing: 4) {
                    if let r = event.ref { Text(r + " ·").font(Theme.sans(11)).foregroundStyle(Theme.mute) }
                    Button(event.source) {
                        if let u = URL(string: event.url) { model.read(ReaderTarget(url: u, title: event.title, source: event.source)) }
                    }
                    .buttonStyle(.plain).font(Theme.sans(11)).foregroundStyle(Theme.mute).underline()
                    if let r = EconCalendar.explainer(event.kind) {
                        Text("·").font(Theme.sans(11)).foregroundStyle(Theme.faint)
                        Button("Erklärt") { model.read(r.target) }
                            .buttonStyle(.plain).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.accent)
                            .help(r.title + " – " + r.source)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Monitor-Übersicht: die nächsten Termine
struct EconCalendarSection: View {
    var limit = 7

    var body: some View {
        let groups = EconCalendar.byDay(Array(EconCalendar.upcoming().prefix(limit)))
        VStack(alignment: .leading, spacing: 10) {
            Kicker(text: "Wirtschaftskalender").usageSection("Wirtschaftskalender")
            if groups.isEmpty {
                Text("Keine anstehenden Termine im gespeicherten Kalender.").font(Theme.sans(12)).foregroundStyle(Theme.faint)
            }
            ForEach(groups, id: \.day) { g in
                VStack(alignment: .leading, spacing: 6) {
                    Text(EconCalendar.dayText(g.day)).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.faint).textCase(.uppercase)
                    ForEach(g.events) { EconEventRow(event: $0) }
                }
            }
            Text("Offizielle Termine von EZB, Fed, Bank of England, SNB, Eurostat, Statistik Austria und BLS, Stand \(EconCalendar.asOfText). Uhrzeiten in deiner Zeitzone.")
                .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
        }
        .accessibilityIdentifier("wirtschaftskalender")
    }
}
