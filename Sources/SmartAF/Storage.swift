import Foundation
import Security
import SmartAFCore

/// The connect code (Firebase refresh token) lives in the macOS keychain, never in a plain file.
enum Keychain {
    static let service = "SmartAF.SchichtHabits"

    static func save(_ value: String, account: String = "refreshToken") {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load(account: String = "refreshToken") -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(account: String = "refreshToken") {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                       kSecAttrAccount as String: account] as CFDictionary)
    }
}

/// JSON files in ~/Library/Application Support/SmartAF – the offline copy of everything.
enum DiskStore {
    static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("SmartAF", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(name + ".json")) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, _ name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: folder.appendingPathComponent(name + ".json"), options: .atomic)
    }

    static func remove(_ name: String) {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(name + ".json"))
    }
}

/// Decodes the code copied from Schicht Habits ("Profil → SmartAF verbinden"):
/// "smartaf:" + base64(JSON { r: refreshToken, u: uid }). A bare refresh token works too.
enum ConnectCode {
    static func parse(_ raw: String) -> (token: String, uid: String?)? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["smartaf:", "neugier:"] where s.hasPrefix(prefix) { s = String(s.dropFirst(prefix.count)) }
        if let data = Data(base64Encoded: s), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let r = json["r"] as? String {
            return (r, json["u"] as? String)
        }
        // plain refresh token
        if s.count > 40, !s.contains(" ") { return (s, nil) }
        return nil
    }
}

/// Full texts (reader mode) and transcripts – local only, never synced
enum TextCache {
    static let folder: URL = {
        let url = DiskStore.folder.appendingPathComponent("texts", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func file(_ id: String, _ kind: String) -> URL {
        let safe = Data(id.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "+", with: "-")
        return folder.appendingPathComponent("\(kind)-\(safe.suffix(120)).txt")
    }

    static func save(_ text: String, id: String, kind: String = "text") { try? text.write(to: file(id, kind), atomically: true, encoding: .utf8) }
    static func load(_ id: String, kind: String = "text") -> String? { try? String(contentsOf: file(id, kind), encoding: .utf8) }

    static func saveBlocks(_ blocks: [WebController.Block], id: String) {
        if let d = try? JSONEncoder().encode(blocks) { try? d.write(to: file(id, "blocks")) }
    }
    static func loadBlocks(_ id: String) -> [WebController.Block]? {
        (try? Data(contentsOf: file(id, "blocks"))).flatMap { try? JSONDecoder().decode([WebController.Block].self, from: $0) }
    }

    static func saveTranscript(_ lines: [TranscriptLine], id: String) {
        if let d = try? JSONEncoder().encode(lines) { try? d.write(to: file(id, "transcript")) }
    }
    static func loadTranscript(_ id: String) -> [TranscriptLine]? {
        (try? Data(contentsOf: file(id, "transcript"))).flatMap { try? JSONDecoder().decode([TranscriptLine].self, from: $0) }
    }
}
