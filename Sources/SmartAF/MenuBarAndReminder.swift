import SwiftUI
import AppKit
import UserNotifications
import SmartAFCore

/// Menu bar: due cards, today's discovery, quick "Später" for a link, open SmartAF / start 10 minutes
struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var link = ""
    @State private var saved = false

    var body: some View {
        let due = model.queue().ids.count
        let topic = Topics.ofDay(model.today)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SmartAF").font(Theme.serif(15, weight: .semibold))
                Spacer()
                Text("\(due) Karte\(due == 1 ? "" : "n") fällig").font(Theme.sans(12)).foregroundStyle(due > 0 ? Theme.accent : Theme.mute)
            }
            if let a = model.discoveries[topic.id] {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(topic.emoji) Entdeckung des Tages").font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
                    Text(a.displayTitle).font(Theme.serif(13.5, weight: .semibold))
                    if let d = a.description { Text(d).font(Theme.sans(11.5)).foregroundStyle(Theme.mute).lineLimit(2) }
                }
            }
            HStack {
                TextField("Link für später einfügen", text: $link).textFieldStyle(.roundedBorder).onSubmit(save)
                Button(saved ? "✓" : "Später", action: save).disabled(URL(string: link)?.host == nil)
            }
            Divider()
            HStack {
                Button("SmartAF öffnen") { activate() }
                Spacer()
                Button("◷ 10 Minuten") { activate(); model.startTenMinutes() }.disabled(due == 0 && model.progress.highlights.isEmpty)
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    func save() {
        guard let u = URL(string: link.trimmingCharacters(in: .whitespaces)), u.host != nil else { return }
        model.saveURL(u)
        link = ""
        saved = true
        Task { try? await Task.sleep(for: .seconds(2)); saved = false }
    }

    func activate() {
        NSApp.activate(ignoringOtherApps: true)
        if let w = NSApp.windows.first(where: { $0.frame.width >= 900 }) { w.makeKeyAndOrderFront(nil) }
    }
}

/// One gentle daily reminder at your time – only when cards are due or "Dein Tag" has something. Off by default.
enum Reminder {
    static let id = "smartaf.daily"

    /// Asks for permission (once) and schedules the next reminder, or removes it
    @MainActor static func update(_ model: AppModel) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard model.settings.reminderOn else { return }
        let hour = model.settings.reminderHour
        // what will be waiting at that time (cards due by then, plus new items)
        let next = nextDate(hour: hour)
        let dayKey = DayKey.key(next)
        let due = model.cards.filter { $0.due <= dayKey }.count
        let picks = model.dailyPicks().count
        guard due > 0 || picks > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = "SmartAF"
        content.body = [due > 0 ? "\(due) Karte\(due == 1 ? "" : "n") fällig" : nil, picks > 0 ? "Dein Tag ist bereit" : nil]
            .compactMap { $0 }.joined(separator: " · ")
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: next)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
        center.requestAuthorization(options: [.alert]) { ok, _ in
            if ok { center.add(request) }
        }
    }

    static func nextDate(hour: Int, now: Date = Date()) -> Date {
        var c = Calendar.current.dateComponents([.year, .month, .day], from: now)
        c.hour = hour; c.minute = 0
        let today = Calendar.current.date(from: c) ?? now
        return today > now ? today : Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today
    }
}
