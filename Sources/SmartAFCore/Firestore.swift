import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Converts between Firestore REST "Value" JSON and plain JSON objects (dictionaries, arrays, strings, numbers).
public enum FirestoreValue {
    public static func decode(_ value: [String: Any]) -> Any {
        if let s = value["stringValue"] as? String { return s }
        if let i = value["integerValue"] as? String { return Int(i) ?? 0 }
        if let i = value["integerValue"] as? Int { return i }
        if let d = value["doubleValue"] as? Double { return d }
        if let d = value["doubleValue"] as? String { return Double(d) ?? 0 }
        if let b = value["booleanValue"] as? Bool { return b }
        if value["nullValue"] != nil { return NSNull() }
        if let t = value["timestampValue"] as? String { return t }
        if let m = value["mapValue"] as? [String: Any] { return decodeFields(m["fields"] as? [String: Any] ?? [:]) }
        if let a = value["arrayValue"] as? [String: Any] {
            return (a["values"] as? [[String: Any]] ?? []).map(decode)
        }
        if let r = value["referenceValue"] as? String { return r }
        return NSNull()
    }

    public static func decodeFields(_ fields: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in fields { if let v = v as? [String: Any] { out[k] = decode(v) } }
        return out
    }

    public static func encode(_ any: Any?) -> [String: Any] {
        switch any {
        case nil, is NSNull: return ["nullValue": NSNull()]
        case let b as Bool: return ["booleanValue": b]
        case let i as Int: return ["integerValue": String(i)]
        case let d as Double:
            if d == d.rounded(), abs(d) < 1e15 { return ["integerValue": String(Int(d))] }
            return ["doubleValue": d]
        case let n as NSNumber:
            #if canImport(Darwin)
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return ["booleanValue": n.boolValue] }
            #endif
            return encode(n.doubleValue)
        case let s as String: return ["stringValue": s]
        case let a as [Any]: return ["arrayValue": ["values": a.map(encode)]]
        case let m as [String: Any]: return ["mapValue": ["fields": encodeFields(m)]]
        default: return ["nullValue": NSNull()]
        }
    }

    public static func encodeFields(_ m: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in m { out[k] = encode(v) }
        return out
    }

    /// Encodable → plain JSON object (drops nil values)
    public static func plain<T: Encodable>(_ value: T) -> Any {
        guard let data = try? JSONEncoder().encode(value),
              let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return NSNull() }
        return obj
    }

    /// Plain JSON object → Decodable
    public static func typed<T: Decodable>(_ type: T.Type, from obj: Any) -> T? {
        guard JSONSerialization.isValidJSONObject(obj) || obj is String,
              let data = try? JSONSerialization.data(withJSONObject: obj, options: [.fragmentsAllowed]) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    /// Field path with quoting for segments like "2026-11-27" or "c:Name"
    public static func fieldPath(_ segments: [String]) -> String {
        segments.map { s in
            let simple = s.range(of: "^[A-Za-z_][A-Za-z_0-9]*$", options: .regularExpression) != nil
            return simple ? s : "`" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "`", with: "\\`") + "`"
        }.joined(separator: ".")
    }
}

public struct FirebaseConfig: Sendable {
    public var apiKey: String
    public var projectId: String
    public var authDomain: String
    /// The Schicht Habits Firebase project (public web config, same as in its static/app.js)
    public static let schichtHabits = FirebaseConfig(apiKey: "AIzaSyDBdakB1PQU0cyO8q1MYficltzoi-kKBdQ",
                                                     projectId: "habit-tracker-17e23",
                                                     authDomain: "habit-tracker-17e23.firebaseapp.com")
}

public enum FirestoreError: LocalizedError {
    case notConnected
    case auth(String)
    case http(Int, String)

    public var errorDescription: String? {
        switch self {
        case .notConnected: "Nicht mit Schicht Habits verbunden."
        case .auth(let m): "Anmeldung abgelaufen oder ungültig (\(m)). Bitte in Schicht Habits einen neuen Code holen."
        case .http(let code, let m): "Server-Fehler \(code): \(m)"
        }
    }
}

/// A write for `commit`: either set some fields of a document (update mask) or increment counters.
public enum FirestoreWrite {
    case update(path: String, fields: [String: Any], mask: [String])
    case set(path: String, fields: [String: Any])
    case increment(path: String, counters: [[String]: Int])
}

/// Minimal Firestore + Firebase Auth REST client. Signs in with the refresh token of the user's
/// Schicht Habits login, so Firestore security rules apply exactly as in the web app.
public actor FirestoreClient {
    public let config: FirebaseConfig
    private var refreshToken: String
    private var idToken: String?
    private var expiry = Date.distantPast
    public private(set) var uid: String?
    private let session: URLSession
    /// Called when Firebase hands out a new refresh token (store it in the keychain)
    private let onNewRefreshToken: @Sendable (String) -> Void

    public init(config: FirebaseConfig = .schichtHabits, refreshToken: String, uid: String? = nil,
                session: URLSession = .shared, onNewRefreshToken: @escaping @Sendable (String) -> Void = { _ in }) {
        self.config = config
        self.refreshToken = refreshToken
        self.uid = uid
        self.session = session
        self.onNewRefreshToken = onNewRefreshToken
    }

    private var base: String { "https://firestore.googleapis.com/v1/projects/\(config.projectId)/databases/(default)/documents" }
    private var dbName: String { "projects/\(config.projectId)/databases/(default)/documents" }

    @discardableResult
    public func signIn() async throws -> String {
        if let idToken, Date() < expiry, let uid { _ = uid; return idToken }
        var req = URLRequest(url: URL(string: "https://securetoken.googleapis.com/v1/token?key=\(config.apiKey)")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        // web API keys are often limited to the app's web origin
        req.setValue("https://\(config.authDomain)/", forHTTPHeaderField: "Referer")
        let body = "grant_type=refresh_token&refresh_token=" + (refreshToken.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? refreshToken)
        req.httpBody = body.data(using: .utf8)
        let (data, resp) = try await session.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let token = json["id_token"] as? String else {
            let msg = ((json["error"] as? [String: Any])?["message"] as? String) ?? String(data: data, encoding: .utf8) ?? "?"
            throw FirestoreError.auth(msg)
        }
        idToken = token
        uid = json["user_id"] as? String ?? uid
        let seconds = Double(json["expires_in"] as? String ?? "3600") ?? 3600
        expiry = Date().addingTimeInterval(seconds - 120)
        if let newRefresh = json["refresh_token"] as? String, newRefresh != refreshToken {
            refreshToken = newRefresh
            onNewRefreshToken(newRefresh)
        }
        return token
    }

    private func request(_ url: URL, method: String = "GET", body: [String: Any]? = nil) async throws -> [String: Any] {
        let token = try await signIn()
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("https://\(config.authDomain)/", forHTTPHeaderField: "Referer")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(code) else {
            if code == 404 { return [:] }
            let msg = ((json["error"] as? [String: Any])?["message"] as? String) ?? ""
            throw FirestoreError.http(code, msg)
        }
        return json
    }

    private func userPath(_ rest: String) throws -> String {
        guard let uid else { throw FirestoreError.notConnected }
        return "users/\(uid)/\(rest)"
    }

    /// All documents of a collection under users/{uid}/ as plain dictionaries (with "id").
    public func list(_ collection: String) async throws -> [[String: Any]] {
        try await signIn()
        let path = try userPath(collection)
        var out: [[String: Any]] = []
        var pageToken: String?
        repeat {
            var comps = URLComponents(string: "\(base)/\(path)")!
            comps.queryItems = [URLQueryItem(name: "pageSize", value: "300")] + (pageToken.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            let json = try await request(comps.url!)
            for doc in json["documents"] as? [[String: Any]] ?? [] {
                var fields = FirestoreValue.decodeFields(doc["fields"] as? [String: Any] ?? [:])
                if let name = doc["name"] as? String { fields["id"] = name.split(separator: "/").last.map(String.init) }
                out.append(fields)
            }
            pageToken = json["nextPageToken"] as? String
        } while pageToken != nil
        return out
    }

    /// One document under users/{uid}/, optionally only some fields
    public func get(_ docPath: String, fields mask: [String] = []) async throws -> [String: Any]? {
        try await signIn()
        var comps = URLComponents(string: "\(base)/\(try userPath(docPath))")!
        if !mask.isEmpty { comps.queryItems = mask.map { URLQueryItem(name: "mask.fieldPaths", value: $0) } }
        let json = try await request(comps.url!)
        guard json["name"] != nil else { return nil }
        return FirestoreValue.decodeFields(json["fields"] as? [String: Any] ?? [:])
    }

    /// Several writes in one atomic request. Paths are relative to users/{uid}/.
    public func commit(_ writes: [FirestoreWrite]) async throws {
        try await signIn()
        var list: [[String: Any]] = []
        for w in writes {
            switch w {
            case let .update(path, fields, mask):
                list.append(["update": ["name": "\(dbName)/\(try userPath(path))", "fields": FirestoreValue.encodeFields(fields)],
                             "updateMask": ["fieldPaths": mask]])
            case let .set(path, fields):
                list.append(["update": ["name": "\(dbName)/\(try userPath(path))", "fields": FirestoreValue.encodeFields(fields)]])
            case let .increment(path, counters):
                let transforms = counters.map { segs, n in ["fieldPath": FirestoreValue.fieldPath(segs), "increment": ["integerValue": String(n)]] as [String: Any] }
                list.append(["transform": ["document": "\(dbName)/\(try userPath(path))", "fieldTransforms": transforms]])
            }
        }
        _ = try await request(URL(string: "\(base):commit")!, method: "POST", body: ["writes": list])
    }
}
