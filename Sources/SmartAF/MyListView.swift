import SwiftUI
import SmartAFCore

/// Später / Gelernt ✓ / Archivieren / Verwerfen for any item
struct ItemActions: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem

    var body: some View {
        let status = model.status(item.id)
        let label = model.doneLabel(item)
        Button(status == .done ? label : "\(label) ✓", systemImage: status == .done ? "checkmark.circle.fill" : "checkmark.circle") {
            model.setStatus(item, .done)
        }
        .disabled(status == .done)
        if status == .new {
            Button("Später", systemImage: "bookmark") { model.setStatus(item, .queued) }
                .help("Auf „Meine Liste“ setzen")
        }
        Menu {
            if status != .archived { Button("Archivieren", systemImage: "archivebox") { model.setStatus(item, .archived) } }
            if status != .dropped { Button("Verwerfen – nicht mehr zeigen", systemImage: "hand.thumbsdown") { model.setStatus(item, .dropped) } }
            if status != .new && status != .queued { Button("Wieder auf die Liste", systemImage: "bookmark") { model.setStatus(item, .queued) } }
        } label: { Image(systemName: "ellipsis.circle") }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }
}

struct MyListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow
    @State private var filter = Filter.queue
    @State private var topic: String? = nil

    enum Filter: String, CaseIterable {
        case queue = "Queue", working = "In Arbeit", done = "Erledigt", archive = "Archiv"
        var states: Set<ItemStatus> {
            switch self {
            case .queue: [.queued]
            case .working: [.inProgress]
            case .done: [.done]
            case .archive: [.archived, .dropped]
            }
        }
    }

    var body: some View {
        let items = model.listItems(filter.states).filter {
            (topic == nil || $0.topicId == topic) && model.settings.timeBudget.fits($0.durationMinutes)
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Meine Liste").font(Theme.serif(32, weight: .semibold))
                HStack(spacing: 2) {
                    ForEach(Filter.allCases, id: \.self) { f in
                        let on = filter == f
                        Button { withAnimation(Motion.fade) { filter = f } } label: {
                            HStack(spacing: 4) {
                                Text(f.rawValue)
                                Text("\(model.listItems(f.states).count)").font(Theme.mono(10.5)).foregroundStyle(on ? Theme.accent : Theme.faint)
                            }
                            .font(Theme.sans(12.5, weight: on ? .semibold : .regular))
                            .foregroundStyle(on ? Theme.accent : Theme.mute)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(on ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    PillMenu(title: "Thema", options: ["Alle"] + Topics.all.map(\.name),
                             selection: Binding(get: { topic.flatMap(Topics.byID)?.name ?? "Alle" },
                                                set: { n in topic = Topics.all.first { $0.name == n }?.id }))
                }
                .padding(.top, 14).padding(.bottom, 18)

                if items.isEmpty {
                    Text(emptyText).font(Theme.serif(15)).foregroundStyle(Theme.mute).padding(.vertical, 20)
                } else {
                    ForEach(items) { it in
                        Divider().overlay(Theme.line)
                        ListRow(item: it)
                    }
                    Divider().overlay(Theme.line)
                }
            }
            .padding(.top, 18).padding(.bottom, 40)
            .frame(width: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    var emptyText: String {
        switch filter {
        case .queue: "Noch nichts vorgemerkt. Mit „Später“ landet etwas hier."
        case .working: "Nichts angefangen. Was du öffnest, landet hier."
        case .done: "Noch nichts erledigt."
        case .archive: "Archiv ist leer."
        }
    }

    func open(_ item: LearnItem) { Jump(model: model, openWindow: openWindow, openURL: openURL).item(item) }

    static func icon(_ f: ItemFormat) -> String {
        switch f {
        case .article: "doc.text"
        case .video: "play.rectangle"
        case .podcast: "mic"
        case .wiki: "book"
        case .pdf: "doc.richtext"
        }
    }
}

/// Hairline row of Meine Liste: title (serif) + meta; actions on hover / context menu
struct ListRow: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem
    @State private var hover = false

    var body: some View {
        let status = model.status(item.id)
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(Theme.serif(16, weight: .semibold)).lineLimit(2)
                Text(meta).font(Theme.sans(12)).foregroundStyle(Theme.mute).lineLimit(1)
            }
            Spacer(minLength: 12)
            if hover {
                HStack(spacing: 2) {
                    Button("Öffnen") { model.openItem(item) }
                    if status != .done { Button(model.doneLabel(item)) { model.setStatus(item, .done) } }
                    if status != .archived { Button("Archivieren") { model.setStatus(item, .archived) } }
                    if status != .queued && status != .new { Button("Wieder auf die Liste") { model.setStatus(item, .queued) } }
                }
                .buttonStyle(QuietButtonStyle())
            } else if item.paid { AboBadge() }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { model.openItem(item) }
        .contextMenu { ItemMenu(item: item) }
    }

    var meta: String {
        var parts = [item.source.components(separatedBy: " – ").first ?? item.source]
        switch item.format {
        case .video: parts.append("Video")
        case .podcast: parts.append("Podcast")
        case .wiki: parts.append("Wikipedia")
        default: break
        }
        if let m = item.durationMinutes { parts.append("\(m) Min") }
        if let t = item.topicId.flatMap(Topics.byID) { parts.append(t.name) }
        if model.status(item.id) == .done, let d = model.progress.done[item.id] { parts.append("\(model.doneLabel(item)) am \(d)") }
        if model.status(item.id) == .dropped { parts.append("verworfen") }
        return parts.joined(separator: " · ")
    }
}
