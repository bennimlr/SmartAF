import Foundation

/// "Signal": how much an item is likely worth your time, 1…5 stars.
/// Blends your star ratings of its source with the on-device learning value (0…3).
public enum Signal {
    /// Learning value 0…3 → 1…5 stars
    public static func stars(aiValue: Int) -> Double { 1 + Double(max(0, min(3, aiValue))) * 4 / 3 }

    /// Both known: average; one known: that one; none: nil
    public static func score(sourceStars: Double?, aiValue: Int?) -> Double? {
        let ai = aiValue.map(stars(aiValue:))
        switch (sourceStars, ai) {
        case let (s?, a?): return (s + a) / 2
        case let (s?, nil): return s
        case let (nil, a?): return a
        default: return nil
        }
    }

    /// "4,8" (German decimal comma)
    public static func label(_ score: Double) -> String {
        String(format: "%.1f", score).replacingOccurrences(of: ".", with: ",")
    }
}

/// News drop out after a few days ("läuft in 2 Tagen ab")
public enum Expiry {
    public static let newsDays = 3

    /// Whole days left before the item expires (0 = expires today), nil = already expired
    public static func daysLeft(published: Date?, now: Date = Date(), days: Int = newsDays) -> Int? {
        guard let published else { return days }
        let age = now.timeIntervalSince(published) / 86400
        let left = Double(days) - age
        return left < 0 ? nil : Int(left)
    }

    public static func label(daysLeft: Int) -> String {
        switch daysLeft {
        case 0: "läuft heute ab"
        case 1: "läuft morgen ab"
        default: "läuft in \(daysLeft) Tagen ab"
        }
    }
}
