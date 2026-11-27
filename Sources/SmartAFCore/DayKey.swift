import Foundation

/// Days are stored as "yyyy-MM-dd" strings, exactly like Schicht Habits does, so dates compare as text.
public enum DayKey {
    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private static func formatter(_ tz: TimeZone) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    public static func key(_ date: Date, timeZone: TimeZone = .current) -> String {
        formatter(timeZone).string(from: date)
    }

    public static func date(_ key: String) -> Date? {
        formatter(TimeZone(identifier: "UTC")!).date(from: String(key.prefix(10)))
    }

    public static func addDays(_ key: String, _ n: Int) -> String {
        guard let d = date(key), let r = utc.date(byAdding: .day, value: n, to: d) else { return key }
        return formatter(TimeZone(identifier: "UTC")!).string(from: r)
    }

    /// a - b in days
    public static func diffDays(_ a: String, _ b: String) -> Int {
        guard let da = date(a), let db = date(b) else { return 0 }
        return Int((da.timeIntervalSince(db) / 86400).rounded())
    }

    /// Same as Schicht Habits' logicalToday: before `dayStart` (hour) the previous day still counts (night shifts).
    public static func logicalToday(now: Date = Date(), dayStart: Int = 4, timeZone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let hour = cal.component(.hour, from: now)
        let today = key(now, timeZone: timeZone)
        return hour < dayStart ? addDays(today, -1) : today
    }
}
