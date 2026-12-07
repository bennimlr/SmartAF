import SwiftUI
import SwiftData

@main
struct SmartAFApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()
    @State private var news = NewsStore()
    @State private var learn = LearnStore()
    @State private var packs = PackStore()

    init() {
        // Bilder und Seiten großzügig zwischenspeichern, damit nichts doppelt geladen wird
        URLCache.shared = URLCache(memoryCapacity: 64 << 20, diskCapacity: 512 << 20)
    }

    var body: some Scene {
        WindowGroup("SmartAF") {
            RootView()
                .environment(model)
                .environment(news)
                .environment(learn)
                .environment(packs)
                .task {
                    let packs = packs
                    news.extraFeeds = { packs.newsFeeds }
                    await news.start()
                }
                .environment(\.locale, .de)
                .frame(minWidth: 960, minHeight: 620)
        }
        .modelContainer(for: [SavedItem.self, Highlight.self, Note.self])
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 860)
        .commands {
            CommandGroup(replacing: .help) {}
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Gehe zu") {
                ForEach(Tab.allCases) { t in
                    Button(t.title) { UsageLog.shared.action("Tastenkürzel ⌘1–5"); model.tab = t; model.readerStack = [] }.keyboardShortcut(t.shortcut, modifiers: .command)
                }
                Divider()
                Button("Zurück") { model.goBack() }.keyboardShortcut("[", modifiers: .command)
                Button("Schnellnotiz") { model.quickNote.toggle() }.keyboardShortcut("n", modifiers: [.command, .shift])
                Divider()
                Button("Suchen …") { model.showPalette.toggle() }.keyboardShortcut("k", modifiers: .command)
                Button("Neu laden") { UsageLog.shared.action("Neu laden ⌘R"); Task { await news.refresh() } }.keyboardShortcut("r", modifiers: .command)
            }
        }

        Settings {
            SettingsView().environment(news)
        }
    }
}

/// Setzt das Logo beim Start direkt ins Dock. So erscheint es auch dann,
/// wenn macOS noch ein altes, leeres Symbol der App im Zwischenspeicher hat.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icon = NSImage(named: "AppIcon") { NSApp.applicationIconImage = icon }
    }
}
