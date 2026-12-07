import SwiftUI
import Observation

/// Die vier Bereiche oben in der Leiste.
enum Tab: String, CaseIterable, Identifiable {
    case heute, news, lernen, bibliothek, monitor
    var id: String { rawValue }

    var title: String {
        switch self {
        case .heute: "Heute"
        case .news: "News"
        case .lernen: "Lernen"
        case .bibliothek: "Bibliothek"
        case .monitor: "Monitor"
        }
    }

    var symbol: String {
        switch self {
        case .heute: "sun.max"
        case .news: "newspaper"
        case .lernen: "graduationcap"
        case .bibliothek: "books.vertical"
        case .monitor: "globe.europe.africa"
        }
    }

    /// ⌘1 … ⌘5
    var shortcut: KeyEquivalent { KeyEquivalent(Character(String(Tab.allCases.firstIndex(of: self)! + 1))) }
}

@Observable
final class AppModel {
    var tab: Tab = .heute
    var showPalette = false
    /// Schnellnotiz-Zettel unten rechts (⇧⌘N)
    var quickNote = false
    /// Geöffnete Meldung im News-Tab
    var openStoryID: String?
    var newsFilter = NewsFilter()
    /// Geöffnete Lernkategorie
    var learnCategoryID: String?
    var learnPackID: String?
    /// Gerade gezeigter Bericht innerhalb einer Meldung (Zeitung umschalten)
    var selectedArticleID: String?

    /// Geöffnete Lesestücke (Artikel, PDF, Video, Podcast); das letzte ist sichtbar
    var readerStack: [ReaderTarget] = []
    var reader: ReaderTarget? { readerStack.last }

    func read(_ target: ReaderTarget, replace: Bool = false) {
        showPalette = false
        if replace, !readerStack.isEmpty { readerStack.removeLast() }
        readerStack.append(target)
    }

    func closeReader() { if !readerStack.isEmpty { readerStack.removeLast() } }

    /// Seiten, die selbst zurückblättern können (Webseite mit Verlauf), nach Lesestück
    @ObservationIgnored var pageBack: [String: @MainActor () -> Bool] = [:]

    /// Ein Schritt zurück, egal von wo: Knopf, ⌘[, Esc oder Maus-Zurücktaste.
    @MainActor func goBack() {
        UsageLog.shared.action("Zurück")
        if let r = reader {
            if pageBack[r.id]?() == true { return }
            closeReader()
        } else if openStoryID != nil, tab == .news {
            leaveStory()
        } else if tab == .lernen, learnPackID != nil {
            learnPackID = nil
        } else if tab == .lernen, learnCategoryID != nil {
            learnCategoryID = nil
        }
    }

    /// Woher eine Meldung geöffnet wurde (Heute, Monitor, News-Liste oder eine andere Meldung),
    /// damit „Zurück“ genau dorthin führt und nicht immer in die News-Liste.
    struct Place: Equatable { var tab: Tab; var storyID: String?; var articleID: String? }
    var storyTrail: [Place] = []

    func open(story: Story) { open(storyID: story.id, articleID: story.lead.id) }

    func open(storyID: String, articleID: String?) {
        let here = Place(tab: tab, storyID: tab == .news ? openStoryID : nil, articleID: tab == .news ? selectedArticleID : nil)
        if here.storyID != storyID { storyTrail.append(here) }
        openStoryID = storyID
        selectedArticleID = articleID
        tab = .news
    }

    private func leaveStory() {
        guard let p = storyTrail.popLast() else { openStoryID = nil; return }
        openStoryID = p.storyID
        selectedArticleID = p.articleID
        tab = p.tab
        if p.storyID == nil { storyTrail = [] }
    }

    init() {
        // Für Screenshots und Tests: SmartAF -tab news -palette YES
        let defaults = UserDefaults.standard
        if !AppSession.launchedWithArguments, let last = AppSession.load(defaults: defaults) { restore(last) }
        if let raw = defaults.string(forKey: "tab"), let t = Tab(rawValue: raw) { tab = t }
        if defaults.bool(forKey: "palette") { showPalette = true }
        if let u = defaults.string(forKey: "openURL").flatMap(URL.init(string:)) { readerStack = [ReaderTarget(url: u)] }
        quickNote = defaults.bool(forKey: "quickNote")
        learnCategoryID = defaults.string(forKey: "learnCategory")
        learnPackID = defaults.string(forKey: "learnPack")
        if let t = defaults.string(forKey: "topic").flatMap(Topic.init(rawValue:)) { newsFilter.topic = t }
        newsFilter.outlet = defaults.string(forKey: "outlet")
        if let l = defaults.string(forKey: "length").flatMap(ReadingTime.Length.init(rawValue:)) { newsFilter.length = l }
    }

    func run(_ command: PaletteCommand) {
        showPalette = false
        switch command.action {
        case .open(let t): tab = t; readerStack = []
        case .openURL(let u): read(ReaderTarget(url: u))
        }
    }
}
