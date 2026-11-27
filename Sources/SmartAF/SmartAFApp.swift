import SwiftUI
import AppKit
import SmartAFCore

@main
struct SmartAFApp: App {
    @State private var model = AppModel()

    init() {
        // needed when started as a bare executable (swift run); harmless inside the .app bundle
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("SmartAF") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
                .task { await model.sync() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    Task { await model.sync() }
                }
        }
        .commands {
            CommandMenu("Lernen") {
                Button("Heute") { model.page = .today }.keyboardShortcut("1")
                Button("Wiederholen") { model.page = .review }.keyboardShortcut("2")
                Button("Synchronisieren") { Task { await model.sync() } }.keyboardShortcut("r")
            }
        }

        WindowGroup("Browser", id: "browser", for: BrowserTarget.self) { $target in
            if let target {
                BrowserView(target: target).environment(model)
            }
        }
        .defaultSize(width: 1100, height: 800)

        WindowGroup("Video", id: "video", for: VideoTarget.self) { $target in
            if let target {
                VideoView(target: target).environment(model)
            }
        }
        .defaultSize(width: 1250, height: 720)

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: Binding(get: { model.page }, set: { if let p = $0 { model.page = p } })) {
                Label("Heute", systemImage: "sun.max").tag(Page.today)
                Label("Wiederholen", systemImage: "rectangle.stack")
                    .badge(model.queue().ids.count)
                    .tag(Page.review)
                Section("Themen") {
                    ForEach(Topics.all) { topic in
                        Text("\(topic.emoji)  \(topic.name)")
                            .badge(model.queue(categories: topic.cardCategories).ids.count)
                            .tag(Page.topic(topic.id))
                    }
                }
                Section("Lernen") {
                    Label("Meine Liste", systemImage: "list.bullet.rectangle")
                        .badge(model.listItems([.queued, .inProgress]).count)
                        .tag(Page.myList)
                    Label("Highlights", systemImage: "highlighter")
                        .badge(Highlights.visible(model.progress.highlights).count)
                        .tag(Page.highlights)
                    Button { SourcesLink.open(topic: nil, openSettings) } label: {
                        Label("Quellen verwalten", systemImage: "slider.horizontal.3")
                    }
                    .buttonStyle(.plain)
                }
                Section("Karten") {
                    Label("Alle Karten", systemImage: "square.grid.2x2").tag(Page.allCards)
                }
            }
            .navigationSplitViewColumnWidth(min: 230, ideal: 260)
            .safeAreaInset(edge: .bottom) { SyncBadge().padding(10) }
        } detail: {
            Group {
                switch model.page {
                case .today: TodayView()
                case .review: ReviewView(categories: nil, title: "Alle fälligen Karten")
                case .topic(let id): if let t = Topics.byID(id) { TopicView(topic: t).id(t.id) }
                case .allCards: AllCardsView()
                case .myList: MyListView()
                case .highlights: HighlightsPage()
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { MiniPlayer() }
        }
    }
}

struct SyncBadge: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            switch model.syncState {
            case .offline:
                Image(systemName: "icloud.slash")
                if model.isConnected { Text("Offline") } else {
                    SettingsLink { Text("Mit Schicht Habits verbinden") }.buttonStyle(.link)
                }
            case .syncing:
                ProgressView().controlSize(.small)
                Text("Synchronisiere …")
            case .synced(let d):
                Image(systemName: "checkmark.icloud")
                Text("Synchron · \(d.formatted(date: .omitted, time: .shortened))")
            case .error(let m):
                Image(systemName: "exclamationmark.icloud").foregroundStyle(.orange)
                Text(m).lineLimit(2)
            }
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .help(model.pending.isEmpty ? "" : "\(model.pending.count) Antworten warten auf Übertragung")
    }
}
