import SwiftUI
import Observation

/// Österreich-Fokus: was im Parlament passiert, direkt aus den offenen Daten des Parlaments
/// (Parlamentskorrespondenz und Beschlüsse des Nationalrats), dazu Statistik Austria und das Bundesgesetzblatt (RIS).
enum AustriaFocus {
    struct Item: Identifiable, Hashable {
        let title: String
        let date: Date?
        let url: URL
        var id: String { url.absoluteString }
    }

    static let base = "https://www.parlament.gv.at"
    /// Aktuelle Gesetzgebungsperiode des Nationalrats (seit Oktober 2024)
    static let period = "XXVIII"

    static func request(dataset: Int, body: [String: [String]]) -> URLRequest? {
        guard let url = URL(string: "\(base)/Filter/api/filter/data/\(dataset)?js=eval&showAll=true") else { return nil }
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("SmartAF/1.0 (private Lern-App fuer macOS)", forHTTPHeaderField: "User-Agent")
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return r
    }

    /// Zeilen der Antwort als Texte (Zahlen und leere Felder werden zu Text bzw. "")
    static func rows(_ data: Data) -> [[String]] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let rows = obj["rows"] as? [[Any]] else { return [] }
        return rows.map { $0.map { v in
            if let s = v as? String { return s }
            if let n = v as? NSNumber { return n.stringValue }
            return ""
        } }
    }

    static func parseDate(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_AT"); f.timeZone = TimeZone(identifier: "Europe/Vienna")
        for fmt in ["dd.MM.yyyy", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] {
            f.dateFormat = fmt
            if let d = f.date(from: String(s.prefix(fmt.replacingOccurrences(of: "'", with: "").count))) { return d }
        }
        return nil
    }

    static func link(_ path: String) -> URL? {
        let p = path.trimmingCharacters(in: .whitespaces)
        guard !p.isEmpty else { return nil }
        return URL(string: p.hasPrefix("http") ? p : base + (p.hasPrefix("/") ? p : "/" + p))
    }

    /// Parlamentskorrespondenz: [0] Datum, [3] Link, [6] Titel
    static func pressItems(_ rows: [[String]], limit: Int = 6) -> [Item] {
        rows.compactMap { r -> Item? in
            guard r.count > 6, let u = link(r[3]) else { return nil }
            let title = r[6].isEmpty ? r[1] : r[6]
            return title.isEmpty ? nil : Item(title: Plain.plain(title, limit: 200), date: parseDate(r[0]), url: u)
        }
        .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        .prefix(limit).map { $0 }
    }

    /// Beschlüsse: [4] Datum der letzten Verfahrensstufe, [6] Kurztitel, [14] Link
    static func decisionItems(_ rows: [[String]], limit: Int = 6) -> [Item] {
        rows.compactMap { r -> Item? in
            guard r.count > 14, let u = link(r[14]), !r[6].isEmpty else { return nil }
            return Item(title: Plain.plain(r[6], limit: 200), date: parseDate(r[4]), url: u)
        }
        .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        .uniqued(by: \.title)
        .prefix(limit).map { $0 }
    }

    static func load(_ req: URLRequest?) async -> [[String]] {
        guard let req, let (data, _) = try? await URLSession.shared.data(for: req) else { return [] }
        return rows(data)
    }
}

@MainActor @Observable
final class AustriaFocusStore {
    static let shared = AustriaFocusStore()
    private(set) var press: [AustriaFocus.Item] = []
    private(set) var decisions: [AustriaFocus.Item] = []
    private(set) var loaded = false
    private var loadedAt: Date?

    func load(now: Date = .now) async {
        if let t = loadedAt, now.timeIntervalSince(t) < 1800 { return }
        loadedAt = now
        let year = Calendar.current.component(.year, from: now)
        async let p = AustriaFocus.load(AustriaFocus.request(dataset: 110, body: ["JAHR": [String(year)]]))
        async let d = AustriaFocus.load(AustriaFocus.request(dataset: 101, body: ["NRBR": ["NR"], "GP_CODE": [AustriaFocus.period], "VHG": ["BNR"]]))
        press = AustriaFocus.pressItems(await p)
        decisions = AustriaFocus.decisionItems(await d)
        loaded = true
    }
}

struct AustriaFocusSection: View {
    @Environment(AppModel.self) private var model
    @State private var store = AustriaFocusStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Österreich", detail: "Parlament, Gesetze, Statistik")
            HStack(alignment: .top, spacing: 24) {
                column("Parlamentskorrespondenz", store.press, source: "Parlament Österreich")
                column("Beschlüsse des Nationalrats", store.decisions, source: "Parlament Österreich")
            }
            HStack(spacing: 8) {
                link("Statistik Austria: Pressemitteilungen", "https://www.statistik.at/medien/pressemitteilungen")
                link("Bundesgesetzblatt (RIS)", "https://www.ris.bka.gv.at/Bgbl-Auth/")
                link("Parlament: Wer ist wer", "https://www.parlament.gv.at/recherchieren/personen/")
            }
            Text("Direkt aus den offenen Daten des Parlaments (Parlamentskorrespondenz, Beschlüsse), ohne eigenen Text.")
                .font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
        }
        .task { await store.load() }
    }

    private func column(_ title: String, _ items: [AustriaFocus.Item], source: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.mute)
            if !store.loaded {
                ProgressView().controlSize(.small)
            } else if items.isEmpty {
                Text("Konnte nicht geladen werden.").font(Theme.sans(12)).foregroundStyle(Theme.faint)
            }
            ForEach(items) { i in
                Button { model.read(ReaderTarget(url: i.url, title: i.title, source: source)) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        if let d = i.date { Text(d.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "de_AT")))).font(Theme.mono(10.5)).foregroundStyle(Theme.faint) }
                        Text(i.title).font(Theme.serif(14.5, weight: .semibold)).multilineTextAlignment(.leading).lineLimit(3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func link(_ title: String, _ url: String) -> some View {
        Button(title) { if let u = URL(string: url) { model.read(ReaderTarget(url: u, title: title, source: title)) } }
            .buttonStyle(.plain).font(Theme.sans(12, weight: .semibold)).foregroundStyle(Theme.accent)
            .padding(.horizontal, 10).padding(.vertical, 5).background(Theme.accentSoft, in: Capsule())
    }
}

private extension Array {
    /// Erstes Vorkommen je Schlüssel, Reihenfolge bleibt
    func uniqued<K: Hashable>(by key: (Element) -> K) -> [Element] {
        var seen = Set<K>()
        return filter { seen.insert(key($0)).inserted }
    }
}
