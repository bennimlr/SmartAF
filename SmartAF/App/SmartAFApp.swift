import SwiftUI

@main
struct SmartAFApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("SmartAF") {
            RootView()
                .environment(model)
                .environment(\.locale, .de)
                .frame(minWidth: 960, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Gehe zu") {
                ForEach(Tab.allCases) { t in
                    Button(t.title) { model.tab = t }.keyboardShortcut(t.shortcut, modifiers: .command)
                }
                Divider()
                Button("Suchen …") { model.showPalette.toggle() }.keyboardShortcut("k", modifiers: .command)
            }
        }
    }
}
