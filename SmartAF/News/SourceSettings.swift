import Foundation
import Observation

/// Welche Medien in den News erscheinen: einzelne Medien aus- und einschalten, dazu ein Filter nach Zugang (Gratis/Premium).
/// Gilt für die festen Quellen; Feeds aus Lernpaketen (ohne bekanntes Medium) bleiben immer an.
@MainActor @Observable
final class SourceSettings {
    enum AccessFilter: String, CaseIterable, Identifiable {
        case alle, ohnePremium, nurGratis
        var id: String { rawValue }
        var label: String {
            switch self {
            case .alle: "Alle"
            case .ohnePremium: "Ohne Premium"
            case .nurGratis: "Nur gratis"
            }
        }
        /// Höchste erlaubte Stufe
        var maxLevel: AccessLevel {
            switch self {
            case .alle: .abo
            case .ohnePremium: .teilweise
            case .nurGratis: .frei
            }
        }
    }

    static let shared = SourceSettings()

    private let defaults: UserDefaults
    private(set) var disabled: Set<String>
    var accessFilter: AccessFilter { didSet { defaults.set(accessFilter.rawValue, forKey: "sources.access"); UsageLog.shared.action("Quellen: Gratis/Premium") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        disabled = Set(defaults.stringArray(forKey: "sources.disabled") ?? [])
        accessFilter = defaults.string(forKey: "sources.access").flatMap(AccessFilter.init(rawValue:)) ?? .alle
    }

    /// Vom Nutzer selbst ein- oder ausgeschaltet (unabhängig vom Zugangsfilter)
    func isOn(_ id: String) -> Bool { !disabled.contains(id) }

    func set(_ id: String, on: Bool) {
        UsageLog.shared.action("Quellen: einzeln an/aus")
        if on { disabled.remove(id) } else { disabled.insert(id) }
        save()
    }

    func setAll(_ ids: [String], on: Bool) {
        UsageLog.shared.action("Quellen: alle an/aus")
        if on { disabled.subtract(ids) } else { disabled.formUnion(ids) }
        save()
    }

    /// Erscheint das Medium in den News? Unbekannte Medien (Paket-Feeds) immer.
    func shows(_ outletID: String, catalog: Catalog) -> Bool {
        guard let o = catalog.outlet(outletID) else { return true }
        return isOn(outletID) && o.accessLevel <= accessFilter.maxLevel
    }

    /// Medien, die überhaupt Feeds haben (für die Liste in den Einstellungen), nach Land und Name
    static func outletsWithFeeds(_ catalog: Catalog) -> [Outlet] {
        let ids = Set(catalog.feeds.map(\.outlet))
        return catalog.outlets.values.filter { ids.contains($0.id) }.sorted { ($0.country, $0.name) < ($1.country, $1.name) }
    }

    private func save() { defaults.set(Array(disabled).sorted(), forKey: "sources.disabled") }
}
