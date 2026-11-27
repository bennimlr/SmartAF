import SwiftUI
import SmartAFCore

/// Später / Gelernt ✓ / Archivieren / Verwerfen for any item
struct ItemActions: View {
    @Environment(AppModel.self) private var model
    let item: LearnItem

    var body: some View {
        let status = model.status(item.id)
        Button(status == .done ? "Gelernt" : "Gelernt ✓", systemImage: status == .done ? "checkmark.circle.fill" : "checkmark.circle") {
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
            VStack(alignment: .leading, spacing: 14) {
                Text("Meine Liste").font(.largeTitle.bold())
                Picker("", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { f in
                        Text("\(f.rawValue) (\(model.listItems(f.states).count))").tag(f)
                    }
                }
                .pickerStyle(.segmented).labelsHidden()
                HStack {
                    Picker("Thema", selection: $topic) {
                        Text("Alle Themen").tag(String?.none)
                        ForEach(Topics.all) { t in Text("\(t.emoji) \(t.name)").tag(Optional(t.id)) }
                    }
                    .fixedSize()
                    Spacer()
                    TimePicker()
                }
                if items.isEmpty {
                    Text(emptyText).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(items) { row($0) }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Meine Liste")
    }

    var emptyText: String {
        switch filter {
        case .queue: "Noch nichts vorgemerkt. Mit „Später“ landet etwas hier."
        case .working: "Nichts angefangen. Was du öffnest, landet hier."
        case .done: "Noch nichts erledigt."
        case .archive: "Archiv ist leer."
        }
    }

    @ViewBuilder func row(_ item: LearnItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: Self.icon(item.format)).font(.title2).foregroundStyle(.secondary).frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.title).font(.headline).lineLimit(2)
                    if item.paid { AboBadge() }
                }
                HStack(spacing: 6) {
                    Text(item.source)
                    if let m = item.durationMinutes { Text("· \(m) min") }
                    if let t = item.topicId.flatMap(Topics.byID) { Text("· \(t.emoji) \(t.name)") }
                    if item.status == .dropped { Text("· verworfen") }
                }
                .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Öffnen", systemImage: "arrow.up.right.square") { open(item) }
                    ItemActions(item: item)
                }
                .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    func open(_ item: LearnItem) {
        model.started(item)
        if item.format == .podcast, let f = model.feedItems.values.joined().first(where: { $0.id == item.id }), f.isPodcast {
            model.player.play(f)
            return
        }
        LinkOpener(model: model, openWindow: openWindow, openURL: openURL).open(item.url, title: item.title, paid: item.paid, doneID: item.id)
    }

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
