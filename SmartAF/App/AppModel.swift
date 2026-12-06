import SwiftUI
import Observation

/// Die vier Bereiche oben in der Leiste.
enum Tab: String, CaseIterable, Identifiable {
    case heute, news, lernen, bibliothek
    var id: String { rawValue }

    var title: String {
        switch self {
        case .heute: "Heute"
        case .news: "News"
        case .lernen: "Lernen"
        case .bibliothek: "Bibliothek"
        }
    }

    var symbol: String {
        switch self {
        case .heute: "sun.max"
        case .news: "newspaper"
        case .lernen: "graduationcap"
        case .bibliothek: "books.vertical"
        }
    }

    /// ⌘1 … ⌘4
    var shortcut: KeyEquivalent { KeyEquivalent(Character(String(Tab.allCases.firstIndex(of: self)! + 1))) }
}

@Observable
final class AppModel {
    var tab: Tab = .heute
    var showPalette = false

    init() {
        // Für Screenshots und Tests: SmartAF -tab news -palette YES
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: "tab"), let t = Tab(rawValue: raw) { tab = t }
        if defaults.bool(forKey: "palette") { showPalette = true }
    }

    func run(_ command: PaletteCommand) {
        showPalette = false
        switch command.action {
        case .open(let t): tab = t
        }
    }
}
