import SwiftUI

/// Konfliktlage aus dem Global Conflict Tracker des Council on Foreign Relations (CFR).
/// Stand und Einstufung stammen vom CFR (data/conflicts.json mit Datum), nicht aus der App.
struct Conflict: Codable, Identifiable, Hashable {
    enum Status: String, Codable {
        case worsening, developing, unchanging, improving
        var title: String {
            switch self {
            case .worsening: "verschärft sich"
            case .developing: "in Entwicklung"
            case .unchanging: "unverändert"
            case .improving: "entspannt sich"
            }
        }
        var color: Color {
            switch self {
            case .worsening: Color(red: 0.93, green: 0.3, blue: 0.26)
            case .developing: Color(red: 0.95, green: 0.58, blue: 0.2)
            case .unchanging: Color(red: 0.88, green: 0.78, blue: 0.3)
            case .improving: Color(red: 0.3, green: 0.75, blue: 0.45)
            }
        }
        var symbol: String {
            switch self {
            case .worsening: "arrow.up.right"
            case .developing: "exclamationmark"
            case .unchanging: "arrow.right"
            case .improving: "arrow.down.right"
            }
        }
    }
    enum Impact: String, Codable {
        case high, medium, low
        var title: String { switch self { case .high: "hoch"; case .medium: "mittel"; case .low: "gering" } }
    }

    let id: String
    let name: String
    let countries: [String]
    let lat: Double
    let lon: Double
    let status: Status
    let impact: Impact
    let types: [String]
}

enum Conflicts {
    struct File: Codable { let source: String; let sourceURL: String; let methodURL: String; let asOf: String; let conflicts: [Conflict] }

    static let file: File = {
        guard let url = Bundle.main.url(forResource: "conflicts", withExtension: "json", subdirectory: "data"),
              let data = try? Data(contentsOf: url), let f = try? JSONDecoder().decode(File.self, from: data) else {
            return File(source: "", sourceURL: "https://www.cfr.org/global-conflict-tracker", methodURL: "", asOf: "", conflicts: [])
        }
        return f
    }()

    static var all: [Conflict] { file.conflicts }

    static func touching(_ country: String, in list: [Conflict] = all) -> [Conflict] {
        list.filter { $0.countries.contains(country) }
    }

    /// „6. Dezember 2026“
    static var asOfText: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        guard let d = f.date(from: file.asOf) else { return file.asOf }
        return d.formatted(.dateTime.day().month(.wide).year().locale(.de))
    }
}

/// Marker auf der Karte: Raute in der Farbe des Status
struct ConflictMarker: View {
    let conflict: Conflict
    let selected: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3).fill(conflict.status.color.opacity(0.3)).frame(width: 26, height: 26).blur(radius: 5)
            RoundedRectangle(cornerRadius: 3).fill(conflict.status.color)
                .frame(width: 15, height: 15)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(selected ? 1 : 0.6), lineWidth: selected ? 2.5 : 1))
            Image(systemName: conflict.status.symbol).font(.system(size: 7.5, weight: .heavy)).foregroundStyle(.black.opacity(0.75)).rotationEffect(.degrees(-45))
        }
        .rotationEffect(.degrees(45))
        .contentShape(Rectangle())
    }
}

/// Kasten in der Seitenleiste: Einstufung, Art, Länder, Quelle
struct ConflictCard: View {
    let conflict: Conflict
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(conflict.name).font(Theme.serif(16, weight: .semibold))
            HStack(spacing: 6) {
                Label(conflict.status.title, systemImage: conflict.status.symbol)
                    .font(Theme.sans(11.5, weight: .semibold)).foregroundStyle(.black.opacity(0.8))
                    .padding(.horizontal, 8).padding(.vertical, 3).background(conflict.status.color, in: Capsule())
                Text("Bedeutung für die USA: \(conflict.impact.title)").font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
            }
            Text(conflict.types.joined(separator: " · ")).font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
            Button {
                if let u = URL(string: Conflicts.file.sourceURL) { model.read(ReaderTarget(url: u, title: "Global Conflict Tracker", source: "CFR")) }
            } label: {
                Text("Einstufung: CFR Global Conflict Tracker, Stand \(Conflicts.asOfText)").font(Theme.sans(10.5)).foregroundStyle(Theme.accent).multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(conflict.status.color.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(conflict.status.color.opacity(0.5)))
    }
}
