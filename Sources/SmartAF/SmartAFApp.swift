import SwiftUI
import AppKit
import SmartAFCore

@main
struct SmartAFApp: App {
    @State private var model = AppModel()
    @AppStorage("showMenuBar") private var showMenuBar = true

    init() {
        // needed when started as a bare executable (swift run); harmless inside the .app bundle
        NSApplication.shared.setActivationPolicy(.regular)
        // screenshots: -appearance light|dark
        switch UserDefaults.standard.string(forKey: "appearance") {   // screenshots: -appearance light|dark
        case "light": NSApplication.shared.appearance = NSAppearance(named: .aqua)
        case "dark": NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        default: Appearance.apply(UserDefaults.standard.string(forKey: "appearanceMode") ?? "system")
        }
        Snapshot.scheduleIfRequested()
    }

    var body: some Scene {
        WindowGroup("SmartAF") {
            ContentView()
                .environment(model)
                .frame(minWidth: 1000, minHeight: 640)
                .environment(\.locale, Locale(identifier: "de_DE"))
                .task { await model.sync() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    Task { await model.sync() }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1380, height: 860)
        .commands { SmartAFCommands(model: model) }

        MenuBarExtra("SmartAF", systemImage: "brain", isInserted: $showMenuBar) {
            MenuBarContent().environment(model)
        }
        .menuBarExtraStyle(.window)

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

    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Workspace()
            .overlay {
                if let steps = model.session {
                    SessionView(steps: steps).transition(.opacity)
                }
            }
            .animation(Motion.fade, value: model.session == nil)
            .sheet(isPresented: $model.showPalette) { CommandPalette() }
            .onAppear {
                // for screenshots: open -a SmartAF --args -page inbox
                if let p = UserDefaults.standard.string(forKey: "page").flatMap(Page.init(launchArgument:)) { model.page = p }
                if UserDefaults.standard.bool(forKey: "contrast") { model.showContrast = true }
                if UserDefaults.standard.bool(forKey: "session") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { model.startTenMinutes() }
                }
                for key in ["openReader", "openVideo"] {
                    guard let link = UserDefaults.standard.string(forKey: key) else { continue }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        let feed = model.feedItems.values.joined().first { $0.link == link }
                        let item = feed.map { model.learnItem($0) } ?? LearnItem(id: link, title: link, source: HiddenElements.site(URL(string: link)?.host),
                                                                                 sourceKind: key == "openVideo" ? "youtube" : "feed",
                                                                                 format: key == "openVideo" ? .video : .article, url: link, addedAt: model.today)
                        if key == "openVideo" { model.openVideo(item, feed: feed) } else { model.openReader(item, feed: feed) }
                    }
                }
                if UserDefaults.standard.bool(forKey: "selectFirst") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        let list = model.page == .news ? model.newsItems() : model.inboxItems()
                        let want = UserDefaults.standard.string(forKey: "selectTitle")
                        if let f = model.bySignal(list).first(where: { want == nil || $0.title.localizedCaseInsensitiveContains(want!) }) { model.select(f) }
                        if UserDefaults.standard.bool(forKey: "contrastPage") { model.openContrast() }
                    }
                }
                if UserDefaults.standard.bool(forKey: "noInspector") == false, UserDefaults.standard.string(forKey: "snapshot") != nil {
                    UserDefaults.standard.set(false, forKey: "inspectorCollapsed")
                }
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
                    Button("Mit Schicht Habits verbinden") { model.openSettings(tab: "habits") }.buttonStyle(.link)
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

/// For docs/screenshots: `-snapshot /path.png [-snapshotDelay 8]` saves the main window as PNG and quits
enum Snapshot {
    @MainActor static func scheduleIfRequested() {
        guard let path = UserDefaults.standard.string(forKey: "snapshot") else { return }
        let delay = UserDefaults.standard.double(forKey: "snapshotDelay")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            NSApp.windows.first { $0.frame.width >= 900 }?.setFrame(NSRect(x: 60, y: 60, width: 1440, height: 900), display: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (delay > 0 ? delay : 8)) {
            guard let window = NSApp.windows.first(where: { $0.contentView != nil && $0.frame.width > 900 }),
                  let view = window.contentView?.superview ?? window.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { NSApp.terminate(nil); return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            NSApp.terminate(nil)
        }
    }
}

/// Menu commands (kept in their own type: one big inline closure made the scene type too deep)
struct SmartAFCommands: Commands {
    let model: AppModel
    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Einstellungen …") { model.openSettings() }.keyboardShortcut(",")
        }
        CommandGroup(after: .toolbar) {
            Menu("Darstellung") {
                ForEach(Appearance.allCases, id: \.self) { a in
                    Button(a.label) { UserDefaults.standard.set(a.rawValue, forKey: "appearanceMode"); Appearance.apply(a.rawValue) }
                }
            }
            Button("Darstellung wechseln") {
                let next = (Appearance(rawValue: UserDefaults.standard.string(forKey: "appearanceMode") ?? "system") ?? .system).next
                UserDefaults.standard.set(next.rawValue, forKey: "appearanceMode")
                Appearance.apply(next.rawValue)
            }
            .keyboardShortcut("l", modifiers: [.command, .shift])
        }
        CommandMenu("Lernen") {
            Button("Suchen / Befehl …") { model.showPalette = true }.keyboardShortcut("k")
            Button("Kontrast-Modus") { model.contrastQuery = nil; model.openContrast() }.keyboardShortcut("k", modifiers: [.command, .shift])
            Button("Audio-Briefing") { model.startBriefing() }.keyboardShortcut("a", modifiers: [.command, .shift])
            Button("Heute") { model.page = .today }.keyboardShortcut("1")
            Button("News") { model.page = .news }.keyboardShortcut("2")
            Button("Bibliothek") { model.page = .library }.keyboardShortcut("3")
            Button("Wiederholen") { model.page = .review }.keyboardShortcut("4")
            Button("Synchronisieren") { Task { await model.sync() } }.keyboardShortcut("r")
        }
    }
}
