import Foundation

/// Wortlisten aus `data/`, die Mac- und Android-App gemeinsam nutzen:
/// Länder mit Suchwörtern (`geo.json`) und Begriffe, Monitor-Ebenen, Stoppwörter (`themen.json`).
/// Keine KI: Die App vergleicht nur Wörter mit diesen Listen.
enum SharedData {
    struct GeoFile: Decodable, Sendable {
        let countries: [Country]
    }

    struct ThemenFile: Decodable, Sendable {
        let concepts: [Background.Concept]
        let countryTags: [String: [String]]
        let monitorLayers: [String: [String]]
        let stopwords: [String]
    }

    static func load<T: Decodable>(_ name: String, as type: T.Type, bundle: Bundle = .main) throws -> T {
        guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "data")
            ?? bundle.url(forResource: name, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "data/\(name).json"])
        }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    static let geo: GeoFile = {
        do { return try load("geo", as: GeoFile.self) } catch {
            assertionFailure("data/geo.json fehlt oder ist kaputt: \(error)")
            return GeoFile(countries: [])
        }
    }()

    static let themen: ThemenFile = {
        do { return try load("themen", as: ThemenFile.self) } catch {
            assertionFailure("data/themen.json fehlt oder ist kaputt: \(error)")
            return ThemenFile(concepts: [], countryTags: [:], monitorLayers: [:], stopwords: [])
        }
    }()
}
