import SwiftUI

/// Archivfund: Wie die Zeitungen heute vor 25, 50 und 100 Jahren berichtet haben.
/// Verlinkt die Tagesübersicht der New York Times, die Ausgabe der ZEIT aus derselben Woche und für 100 Jahre
/// die Neue Freie Presse im Zeitungsarchiv ANNO der Österreichischen Nationalbibliothek. Nur Links, kein eigener Text.
enum ArchiveFind {
    struct Link: Identifiable, Hashable {
        let years: Int
        let paper: String
        let label: String
        let url: URL
        var id: String { url.absoluteString }
    }

    static func links(for date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> [Link] {
        var out: [Link] = []
        let de = Locale(identifier: "de_AT")
        for years in [25, 50, 100] {
            guard let d = calendar.date(byAdding: .year, value: -years, to: date) else { continue }
            let c = calendar.dateComponents([.year, .month, .day], from: d)
            guard let y = c.year, let m = c.month, let day = c.day else { continue }
            let dayText = d.formatted(.dateTime.day().month(.wide).year().locale(de))
            if years <= 50 {
                if let u = URL(string: String(format: "https://www.nytimes.com/sitemap/%04d/%02d/%02d/", y, m, day)) {
                    out.append(Link(years: years, paper: "The New York Times", label: "Alle Artikel vom \(dayText)", url: u))
                }
                // DIE ZEIT: eine Ausgabe pro Woche, nummeriert wie die Kalenderwoche
                var iso = Calendar(identifier: .iso8601); iso.timeZone = calendar.timeZone
                let week = iso.component(.weekOfYear, from: d), wy = iso.component(.yearForWeekOfYear, from: d)
                if let u = URL(string: "https://www.zeit.de/\(wy)/\(String(format: "%02d", week))/index") {
                    out.append(Link(years: years, paper: "DIE ZEIT", label: "Ausgabe \(week)/\(wy)", url: u))
                }
            } else if let u = URL(string: String(format: "https://anno.onb.ac.at/cgi-content/anno?aid=nfp&datum=%04d%02d%02d", y, m, day)) {
                out.append(Link(years: years, paper: "Neue Freie Presse (ANNO, ÖNB)", label: "Ausgabe vom \(dayText)", url: u))
            }
        }
        return out
    }
}

struct ArchiveFindSection: View {
    let date: Date
    @Environment(AppModel.self) private var model

    var body: some View {
        let links = ArchiveFind.links(for: date)
        VStack(alignment: .leading, spacing: 10) {
            Text("ARCHIVFUND · SO BERICHTETEN DIE ZEITUNGEN").font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.amber)
            ForEach([25, 50, 100], id: \.self) { years in
                let group = links.filter { $0.years == years }
                if !group.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("vor \(years) Jahren").font(Theme.serif(15, weight: .semibold)).frame(width: 110, alignment: .leading)
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(group) { l in
                                Button { model.read(ReaderTarget(url: l.url, title: "\(l.paper): \(l.label)", source: l.paper)) } label: {
                                    HStack(spacing: 6) {
                                        Text(l.paper).font(Theme.sans(12.5, weight: .semibold))
                                        Text(l.label).font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                                    }
                                }
                                .buttonStyle(.plain).foregroundStyle(Theme.accent)
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.raise.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
    }
}
