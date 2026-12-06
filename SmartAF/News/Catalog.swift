import Foundation

/// Die feste Quellenliste aus `data/`: Medien mit Bewertung und ihre Feeds.
struct Catalog {
    let outlets: [String: Outlet]
    let basis: [String: Basis]
    let feeds: [Feed]

    func outlet(_ id: String) -> Outlet? { outlets[id] }

    static func load(bundle: Bundle = .main) throws -> Catalog {
        struct OutletFile: Decodable { let basis: [String: Basis]; let outlets: [Outlet] }
        struct FeedFile: Decodable { let feeds: [Feed] }
        func data(_ name: String) throws -> Data {
            guard let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "data")
                ?? bundle.url(forResource: name, withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "data/\(name).json"])
            }
            return try Data(contentsOf: url)
        }
        let o = try JSONDecoder().decode(OutletFile.self, from: data("outlets"))
        let f = try JSONDecoder().decode(FeedFile.self, from: data("feeds"))
        return Catalog(outlets: Dictionary(uniqueKeysWithValues: o.outlets.map { ($0.id, $0) }), basis: o.basis, feeds: f.feeds)
    }

    static let shared: Catalog = {
        do { return try load() } catch {
            assertionFailure("Quellenliste fehlt: \(error)")
            return Catalog(outlets: [:], basis: [:], feeds: [])
        }
    }()
}
