import Foundation

/// Sync in small documents (users/{uid}/smartaf/{kind}-{0…f}).
///
/// Items ("Meine Liste", progress, pins) and highlights are spread over 16 shard documents each, by a hash of their id,
/// so no single Firestore document grows towards the 1 MiB limit. Each shard holds `data`: a JSON object id → entry,
/// exactly the same entry JSON as in tracker/smartaf. Shards only ever gain or update entries (nothing is removed),
/// so an entry pruned from the big block stays in the cloud. tracker/smartaf is still written as before, so older
/// app versions keep working; the first sync of a new version fills the shards from it (migration).
/// The Android app (Progress.kt, SyncShards) uses the same layout and hash.
public enum SyncShards {
    public static let collection = "smartaf"
    public static let count = 16
    public static let kinds = ["items", "highlights"]

    /// FNV-1a (32 bit) over the UTF-8 bytes, the same on Android
    public static func shard(_ id: String) -> Int {
        var h: UInt32 = 0x811C9DC5
        for b in id.utf8 { h ^= UInt32(b); h = h &* 0x0100_0193 }
        return Int(h % UInt32(count))
    }

    public static func docID(_ kind: String, _ n: Int) -> String { "\(kind)-\(String(n, radix: 16))" }

    public static func isShard(_ id: String) -> Bool {
        kinds.contains { kind in (0..<count).contains { docID(kind, $0) == id } }
    }

    /// Entries of a shard document's `data` string
    public static func entries(_ json: String?) -> [String: Any] {
        guard let json, let obj = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { return [:] }
        return obj
    }

    /// Adds the entries of the shards to a copy read from tracker/smartaf (newer entry wins)
    public static func apply(_ shards: [String: String], to p: LearnProgress) -> LearnProgress {
        var p = p
        for (id, json) in shards where isShard(id) {
            guard let data = json.data(using: .utf8) else { continue }
            if id.hasPrefix("items-"), let m = try? JSONDecoder().decode([String: LossyEntry<LearnItem>].self, from: data) {
                for (k, e) in m { if let v = e.value, v.updatedAt > (p.items[k]?.updatedAt ?? -1) { p.items[k] = v } }
            } else if id.hasPrefix("highlights-"), let m = try? JSONDecoder().decode([String: LossyEntry<Highlight>].self, from: data) {
                for (k, e) in m { if let v = e.value, v.updatedAt > (p.highlights[k]?.updatedAt ?? -1) { p.highlights[k] = v } }
            }
        }
        return p
    }

    /// The shard documents that have to be written: doc id → new `data` string.
    /// Each shard keeps what is already in the cloud, with this copy's entries on top (fields this app does not know survive).
    public static func changes(_ p: LearnProgress, remote shards: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        for kind in kinds {
            var mine: [Int: [String: Any]] = [:]
            if kind == "items" {
                for (k, v) in p.items { mine[shard(k), default: [:]][k] = jsonObject(v) }
            } else {
                for (k, v) in p.highlights { mine[shard(k), default: [:]][k] = jsonObject(v) }
            }
            for n in 0..<count {
                let id = docID(kind, n)
                let old = entries(shards[id])
                var new = old
                for (k, v) in mine[n] ?? [:] {
                    guard var entry = v as? [String: Any] else { continue }
                    if let prev = old[k] as? [String: Any] {
                        // keep the cloud copy if it is newer, and fields this app does not know
                        if number(prev["updatedAt"]) > number(entry["updatedAt"]) { continue }
                        for (f, x) in prev where entry[f] == nil { entry[f] = x }
                    }
                    new[k] = entry
                }
                guard !new.isEmpty, !(new as NSDictionary).isEqual(to: old) else { continue }
                if let data = try? JSONSerialization.data(withJSONObject: new, options: [.sortedKeys]),
                   let s = String(data: data, encoding: .utf8) { out[id] = s }
            }
        }
        return out
    }

    /// tracker/smartaf as written by this app, plus everything from the cloud copy this app does not know:
    /// unknown top-level fields, and unknown fields inside entries that both copies have.
    public static func preservingUnknown(_ encoded: Data, remote: String?) -> Data {
        guard let remote, var new = try? JSONSerialization.jsonObject(with: encoded) as? [String: Any],
              let old = try? JSONSerialization.jsonObject(with: Data(remote.utf8)) as? [String: Any] else { return encoded }
        for (k, v) in old {
            guard let mine = new[k] else { new[k] = v; continue }
            guard var map = mine as? [String: Any], let oldMap = v as? [String: Any] else { continue }
            for (id, entry) in map {
                guard var e = entry as? [String: Any], let o = oldMap[id] as? [String: Any] else { continue }
                var changed = false
                for (f, x) in o where e[f] == nil { e[f] = x; changed = true }
                if changed { map[id] = e }
            }
            new[k] = map
        }
        return (try? JSONSerialization.data(withJSONObject: new, options: [.sortedKeys])) ?? encoded
    }

    static func jsonObject<T: Encodable>(_ v: T) -> Any? {
        guard let d = try? JSONEncoder().encode(v) else { return nil }
        return try? JSONSerialization.jsonObject(with: d)
    }

    static func number(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
}

/// Decodes one entry, or nil if it is broken (one bad entry must not drop the whole shard)
struct LossyEntry<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}
