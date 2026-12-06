import SwiftUI
import SwiftData

/// Ein Eintrag der Zeitleiste: was du wann gespeichert, markiert oder notiert hast.
struct TimelineEvent: Identifiable, Hashable {
    enum Kind: String { case saved, highlight, note }
    let id: String
    let date: Date
    let kind: Kind
    /// Hauptzeile: Titel, Zitat oder Notiztext
    let text: String
    /// Seite, zu der der Eintrag gehört
    let itemTitle: String?
    let source: String?
    let url: String?
    let readerKind: String?

    var target: ReaderTarget? {
        guard let url, let u = URL(string: url) else { return nil }
        return ReaderTarget(url: u, title: itemTitle ?? text, source: source, kind: readerKind.flatMap(ReaderTarget.Kind.init(rawValue:)))
    }
}

/// Zeitleiste aus der eigenen Bibliothek. Mit Suchbegriff wird daraus die Chronik eines Themas
/// („Ukraine“ zeigt alles, was du dazu gesammelt hast, in zeitlicher Reihenfolge).
enum Timeline {
    static func events(saved: [SavedItem], highlights: [Highlight], notes: [Note], query: String = "") -> [TimelineEvent] {
        var out: [TimelineEvent] = []
        out += saved.map { TimelineEvent(id: "s" + $0.url, date: $0.savedAt, kind: .saved, text: $0.title, itemTitle: $0.title, source: $0.source, url: $0.url, readerKind: $0.kind) }
        out += highlights.map { TimelineEvent(id: "h" + $0.id.uuidString, date: $0.createdAt, kind: .highlight, text: $0.quote, itemTitle: $0.itemTitle, source: $0.source, url: $0.url, readerKind: $0.kind) }
        out += notes.map { TimelineEvent(id: "n" + $0.id.uuidString, date: $0.createdAt, kind: .note, text: $0.body.isEmpty ? $0.displayTitle : $0.body, itemTitle: $0.itemTitle, source: nil, url: $0.url, readerKind: nil) }
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            out = out.filter { e in
                [e.text, e.itemTitle ?? "", e.source ?? ""].contains { $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            }
        }
        return out.sorted { $0.date > $1.date }
    }

    /// Nach Tagen gruppiert, neuester Tag zuerst
    static func byDay(_ events: [TimelineEvent], calendar: Calendar = .current) -> [(day: Date, events: [TimelineEvent])] {
        let groups = Dictionary(grouping: events) { calendar.startOfDay(for: $0.date) }
        return groups.keys.sorted(by: >).map { ($0, groups[$0]!.sorted { $0.date > $1.date }) }
    }
}

struct LibraryTimeline: View {
    let query: String
    @Query private var saved: [SavedItem]
    @Query private var highlights: [Highlight]
    @Query private var notes: [Note]
    @Environment(AppModel.self) private var model

    var body: some View {
        let events = Timeline.events(saved: saved, highlights: highlights, notes: notes, query: query)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !query.trimmingCharacters(in: .whitespaces).isEmpty, !events.isEmpty {
                    Text("Deine Chronik zu „\(query)“: \(events.count) Einträge vom \(events.last!.date.formatted(.dateTime.day().month(.abbreviated).year().locale(.de))) bis heute")
                        .font(Theme.sans(12.5)).foregroundStyle(Theme.mute).padding(.bottom, 14)
                }
                if events.isEmpty {
                    EmptyHint(text: query.isEmpty ? "Noch leer. Alles, was du speicherst, markierst oder notierst, erscheint hier in zeitlicher Reihenfolge." : "Keine Treffer.")
                }
                ForEach(Timeline.byDay(events), id: \.day) { group in
                    Text(dayTitle(group.day)).font(Theme.serif(20, weight: .semibold)).padding(.top, 18).padding(.bottom, 8)
                    ForEach(group.events) { e in row(e) }
                }
            }
            .frame(maxWidth: Theme.readingWidth + 80, alignment: .leading)
            .padding(.horizontal, 40).padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
    }

    private func row(_ e: TimelineEvent) -> some View {
        Button { if let t = e.target { model.read(t) } } label: {
            HStack(alignment: .top, spacing: 14) {
                Text(e.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))).font(Theme.mono(11.5)).foregroundStyle(Theme.faint)
                    .frame(width: 44, alignment: .trailing).padding(.top, 3)
                VStack(spacing: 0) {
                    Circle().fill(color(e.kind)).frame(width: 10, height: 10).padding(.top, 5)
                    Rectangle().fill(Theme.line).frame(width: 1.5).frame(maxHeight: .infinity)
                }
                .frame(width: 12)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: icon(e.kind)).font(.system(size: 10.5))
                        Text(label(e.kind)).font(Theme.sans(10.5, weight: .semibold)).textCase(.uppercase)
                        if let s = e.source { Text("· " + s).font(Theme.sans(10.5)).foregroundStyle(Theme.faint) }
                    }
                    .foregroundStyle(color(e.kind))
                    Group {
                        switch e.kind {
                        case .highlight: Text("„\(e.text)“").font(Theme.serif(16)).italic()
                        case .note: Text(e.text).font(Theme.serif(16))
                        case .saved: Text(e.text).font(Theme.serif(17, weight: .semibold))
                        }
                    }
                    .lineLimit(4).multilineTextAlignment(.leading).foregroundStyle(Theme.fg)
                    if e.kind != .saved, let t = e.itemTitle, !t.isEmpty {
                        Label(t, systemImage: "link").font(Theme.sans(11.5)).foregroundStyle(Theme.mute).lineLimit(1)
                    }
                }
                .padding(.bottom, 16)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(e.target == nil)
    }

    private func dayTitle(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Heute" }
        if cal.isDateInYesterday(d) { return "Gestern" }
        return d.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.de))
    }

    private func label(_ k: TimelineEvent.Kind) -> String {
        switch k { case .saved: "Gespeichert"; case .highlight: "Markiert"; case .note: "Notiz" }
    }
    private func icon(_ k: TimelineEvent.Kind) -> String {
        switch k { case .saved: "bookmark.fill"; case .highlight: "highlighter"; case .note: "note.text" }
    }
    private func color(_ k: TimelineEvent.Kind) -> Color {
        switch k { case .saved: Theme.accent; case .highlight: Theme.amber; case .note: Theme.good }
    }
}
