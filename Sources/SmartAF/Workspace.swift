import SwiftUI
import AppKit
import SmartAFCore

/// Quick filters in the left nav ("< 5 Min", "Deep Dive", "★ 4+")
enum QuickFilter: String, CaseIterable, Codable {
    case short, deep, highSignal
    var label: String {
        switch self { case .short: "< 5 Min"; case .deep: "Deep Dive"; case .highSignal: "★ 4+" }
    }
    var help: String {
        switch self {
        case .short: "Nur, was unter 5 Minuten dauert"
        case .deep: "Nur Längeres ab 15 Minuten"
        case .highSignal: "Nur hohes Signal (★ 4 und mehr)"
        }
    }
}

/// The main window: left nav (220) · centre · right inspector (320); `[` and `]` collapse the outer columns.
struct Workspace: View {
    @Environment(AppModel.self) private var model
    @AppStorage("navCollapsed") private var navCollapsed = false
    @AppStorage("inspectorCollapsed") private var inspectorCollapsed = false

    @State private var width: CGFloat = 1400

    /// Too narrow for three columns: the inspector folds away first, then the nav (your [ ] choice is kept)
    var showNav: Bool { !navCollapsed && width >= 820 }
    var showInspector: Bool { !inspectorCollapsed && width >= 1180 }

    var body: some View {
        HStack(spacing: 0) {
            if showNav {
                LeftNav()
                    .frame(width: Theme.navWidth)
                    .background(Theme.side)
                    .transition(.move(edge: .leading).combined(with: .opacity))
                Rectangle().fill(Theme.line).frame(width: 1)
            }
            CenterColumn()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.bg)
                .overlay(alignment: .top) { collapsedHints }
            if showInspector {
                Rectangle().fill(Theme.line).frame(width: 1)
                Inspector()
                    .frame(width: Theme.inspectorWidth)
                    .background(Theme.bg)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .foregroundStyle(Theme.fg)
        .background(GeometryReader { g in Color.clear.onAppear { width = g.size.width }.onChange(of: g.size.width) { width = g.size.width } })
        .background(KeyMonitor { key in
            switch key {
            case "[": withAnimation(Motion.spring) { navCollapsed.toggle() }; return true
            case "]": withAnimation(Motion.spring) { inspectorCollapsed.toggle() }; return true
            default: return false
            }
        })
        .ignoresSafeArea(edges: .top)
    }

    @ViewBuilder var collapsedHints: some View {
        HStack {
            if !showNav {
                Button("[ Navigation") { withAnimation(Motion.spring) { navCollapsed = false } }
                    .padding(.leading, 78)
            }
            Spacer()
            if !showInspector {
                Button("Co-Pilot ]") { withAnimation(Motion.spring) { inspectorCollapsed = false } }
                    .padding(.trailing, 14)
            }
        }
        .buttonStyle(.plain)
        .font(Theme.mono(11))
        .foregroundStyle(Theme.faint)
        .padding(.top, 10)
    }
}

/// Plain-key shortcuts (`[`, `]`) that never fire while you type in a text field
struct KeyMonitor: NSViewRepresentable {
    let handler: (String) -> Bool

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        context.coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window == v.window,
                  event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
                  !(event.window?.firstResponder is NSText),
                  let chars = event.charactersIgnoringModifiers, context.coordinator.handler(chars) else { return event }
            return nil
        }
        context.coordinator.handler = handler
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) { context.coordinator.handler = handler }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator {
        var monitor: Any?
        var handler: (String) -> Bool = { _ in false }
        deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}

struct CenterColumn: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Group {
            switch model.page {
            case .today: TodayView()
            case .inbox: QueuePage(kind: .inbox)
            case .news: NewsPage()
            case .review: ReviewView(categories: nil, title: "Alle fälligen Karten")
            case .topic(let id): if let t = Topics.byID(id) { TopicView(topic: t).id(t.id) }
            case .allCards: AllCardsView()
            case .myList: MyListView()
            case .highlights: HighlightsPage()
            case .glossary: GlossaryPage()
            case .settings: SettingsView()
            case .briefing: BriefingPage()
            case .graph: GraphPage()
            case .recap: RecapPage()
            case .contrast: if let it = model.contrastItem { ContrastPage(item: it).id(it.id) }
            case .reader: if let o = model.open { ReaderPage(target: o).id(o.item.id) }
            case .video: if let o = model.open { VideoPage(target: o).id(o.item.id) }
            }
        }
        .padding(.top, 28)   // room for the window buttons (hidden title bar)
        .scrollContentBackground(.hidden)
        .buttonStyle(QuietButtonStyle())
        .safeAreaInset(edge: .bottom, spacing: 0) { NowPlayingBar() }
    }
}

// MARK: left nav

struct LeftNav: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("SmartAF").font(Theme.serif(17, weight: .semibold))
                Spacer()
                KeyChip(text: "⌘K")
            }
            .padding(.top, 38).padding(.horizontal, 14).padding(.bottom, 10)

            Button { model.showPalette = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.faint)
                    Text("Suchen oder URL einfügen").foregroundStyle(Theme.faint).lineLimit(1).minimumScaleFactor(0.85)
                    Spacer()
                    Text("⌘K").font(Theme.mono(10.5)).foregroundStyle(Theme.faint)
                }
                .font(Theme.sans(12.5))
                .padding(.horizontal, 9).padding(.vertical, 6)
                .background(Theme.raise, in: RoundedRectangle(cornerRadius: 7))
                .hairline(7)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)

            Button { model.startTenMinutes() } label: {
                HStack { Text("◷"); Text("Ich habe 10 Minuten") }
                    .font(Theme.sans(12.5, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 7)
                    .background(Theme.fg, in: RoundedRectangle(cornerRadius: 7))
                    .foregroundStyle(Theme.bg)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    NavRow(icon: "sun.max", title: "Heute", page: .today)
                    NavRow(icon: "rectangle.stack", title: "Wiederholen", page: .review, count: model.queue().ids.count)

                    NavGroup("Smart-Views")
                    NavRow(icon: "tray", title: "Inbox", page: .inbox, count: model.inboxItems().count)
                    NavRow(icon: "newspaper", title: "News", page: .news, count: model.newTopStories)
                    NavRow(icon: "waveform", title: "Audio-Briefing", page: .briefing,
                           badge: model.briefing.isSpeaking ? "läuft" : nil)
                    NavRow(icon: "point.3.connected.trianglepath.dotted", title: "Wissens-Graph", page: .graph)
                    NavRow(icon: "character.book.closed", title: "Glossar", page: .glossary, count: Glossary.visible(model.progress.glossary).count)

                    if model.page == .video, let o = model.open, !o.chapters.isEmpty {
                        NavGroup("Kapitel")
                        ForEach(o.chapters, id: \.self) { ch in
                            Button { model.seekRequest = Double(ch.seconds) } label: {
                                HStack(spacing: 8) {
                                    Text(Transcript.clock(Double(ch.seconds))).font(Theme.mono(10.5)).foregroundStyle(Theme.faint).frame(width: 40, alignment: .trailing)
                                    Text(ch.title).font(Theme.sans(12)).lineLimit(2)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 14).padding(.vertical, 3).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    NavGroup("Themen")
                    ForEach(Topics.all) { t in
                        NavRow(emoji: t.emoji, title: t.name, page: .topic(t.id), count: model.queue(categories: t.cardCategories).ids.count)
                    }

                    NavGroup("Lernen")
                    NavRow(icon: "list.bullet.rectangle", title: "Meine Liste", page: .myList, count: model.listItems([.queued, .inProgress]).count)
                    NavRow(icon: "highlighter", title: "Highlights", page: .highlights, count: Highlights.visible(model.progress.highlights).count)
                    NavRow(icon: "calendar", title: "Rückblick", page: .recap)
                    NavRow(icon: "square.grid.2x2", title: "Karten", page: .allCards, count: model.cards.count)
                    Button { model.openSettings(tab: "sources", topic: "") } label: {
                        NavLabel(icon: "slider.horizontal.3", title: "Quellen verwalten", selected: false)
                    }
                    .buttonStyle(.plain)
                    NavRow(icon: "gearshape", title: "Einstellungen", page: .settings)

                    NavGroup("Filter")
                    FlowLayout(spacing: 5) {
                        ForEach(QuickFilter.allCases, id: \.self) { f in FilterPill(filter: f) }
                    }
                    .padding(.horizontal, 12)
                }
                .padding(.bottom, 12)
            }

            VStack(spacing: 0) {
                Rectangle().fill(Theme.line).frame(height: 1)
                SyncBadge().padding(.horizontal, 12).padding(.vertical, 7)
            }
        }
    }
}

struct NavGroup: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title.uppercased()).font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.faint)
            .kerning(0.6)
            .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 4)
    }
}

struct NavLabel: View {
    var icon: String? = nil
    var emoji: String? = nil
    let title: String
    let selected: Bool
    var count: Int? = nil
    var badge: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            if let emoji { Text(emoji).font(.system(size: 12)).frame(width: 16) }
            else if let icon { Image(systemName: icon).font(.system(size: 12)).frame(width: 16).foregroundStyle(selected ? Theme.accent : Theme.mute) }
            Text(title).lineLimit(1)
            Spacer(minLength: 4)
            if let badge {
                Text(badge).font(Theme.sans(10, weight: .semibold)).foregroundStyle(Theme.amber)
                    .padding(.horizontal, 5).padding(.vertical, 1).background(Theme.amberSoft, in: Capsule())
            } else if let count, count > 0 {
                Text("\(count)").font(Theme.mono(10.5)).foregroundStyle(Theme.faint)
            }
        }
        .font(Theme.sans(12.5, weight: selected ? .semibold : .regular))
        .foregroundStyle(selected ? Theme.fg : Theme.fg.opacity(0.85))
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(selected ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .padding(.horizontal, 6)
    }
}

struct NavRow: View {
    @Environment(AppModel.self) private var model
    var icon: String? = nil
    var emoji: String? = nil
    let title: String
    let page: Page
    var count: Int? = nil
    var badge: String? = nil

    var body: some View {
        Button { withAnimation(Motion.fade) { model.page = page } } label: {
            NavLabel(icon: icon, emoji: emoji, title: title, selected: model.page == page, count: count, badge: badge)
        }
        .buttonStyle(.plain)
    }
}

struct FilterPill: View {
    @Environment(AppModel.self) private var model
    let filter: QuickFilter
    var body: some View {
        let on = model.quickFilters.contains(filter)
        Button { withAnimation(Motion.fade) { model.toggle(filter) } } label: {
            Text(filter.label).font(Theme.sans(11.5, weight: on ? .semibold : .regular))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(on ? Theme.accentSoft : .clear, in: Capsule())
                .overlay(Capsule().strokeBorder(on ? Theme.accent.opacity(0.5) : Theme.line))
                .foregroundStyle(on ? Theme.accent : Theme.mute)
        }
        .buttonStyle(.plain)
        .help(filter.help)
    }
}

/// Mini player docked at the bottom of the nav
struct NavMiniPlayer: View {
    @Environment(AppModel.self) private var model
    @State private var request: HighlightRequest?

    var body: some View {
        let p = model.player
        if let ep = p.episode {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Button { p.toggle() } label: {
                        Image(systemName: p.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 11))
                            .frame(width: 24, height: 24).background(Theme.fg, in: Circle()).foregroundStyle(Theme.bg)
                    }
                    .buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ep.title).font(Theme.sans(11.5, weight: .semibold)).lineLimit(1)
                        Text("\(model.highlights(for: ep.id).count) Highlights · \(PodcastPlayer.clock(p.position)) / \(PodcastPlayer.clock(p.length))")
                            .font(Theme.mono(10)).foregroundStyle(Theme.mute)
                    }
                    Spacer(minLength: 0)
                    Menu {
                        Button("15 s zurück") { p.skip(-15) }
                        Button("15 s vor") { p.skip(15) }
                        Button("Stelle markieren …") {
                            request = HighlightRequest(itemId: ep.id, itemTitle: ep.title, source: ep.sourceName, url: ep.link,
                                                       format: .podcast, quote: "", timestamp: p.position)
                        }
                        if !p.chapters.isEmpty {
                            Divider()
                            ForEach(p.chapters, id: \.self) { ch in
                                Button("\(PodcastPlayer.clock(Double(ch.seconds)))  \(ch.title)") { p.seek(to: Double(ch.seconds)) }
                            }
                        }
                        Divider()
                        Button("Beenden") { p.stop() }
                    } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).fixedSize()
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.line)
                        Capsule().fill(Theme.fg).frame(width: p.length > 0 ? g.size.width * min(1, p.position / p.length) : 0)
                    }
                }
                .frame(height: 3)
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .highlightSheet($request)
        }
    }
}

/// Right column: context of the selected or open item (filled in UI-2)
struct Inspector: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Co-Pilot").font(Theme.sans(11, weight: .semibold)).foregroundStyle(Theme.faint).kerning(0.6)
                    .padding(.top, 38)
                if let item = model.selected {
                    InspectorContent(item: item)
                } else {
                    Text("Wähle links einen Eintrag – hier erscheinen Zusammenhänge aus deinem Archiv, deine Highlights und andere Quellen zum selben Thema.")
                        .font(Theme.serif(13.5)).foregroundStyle(Theme.mute)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct InspectorSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Theme.sans(12, weight: .semibold))
            content
        }
    }
}

/// Slim "now playing" bar at the bottom of the centre column (stays when the nav is collapsed)
struct NowPlayingBar: View {
    @Environment(AppModel.self) private var model
    @State private var request: HighlightRequest?

    var body: some View {
        let p = model.player
        if let ep = p.episode {
            VStack(spacing: 6) {
                ScrubLine(position: p.position, length: p.length) { p.seek(to: $0) }
                HStack(spacing: 14) {
                    if let img = ep.imageURL, let url = URL(string: img) {
                        AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Theme.line }
                            .frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            if p.isPlaying { Equalizer() }
                            Text(ep.title).font(Theme.sans(12.5, weight: .semibold)).lineLimit(1)
                        }
                        Text("\(ep.sourceName) · \(PodcastPlayer.clock(p.position)) / \(PodcastPlayer.clock(p.length))")
                            .font(Theme.mono(10.5)).foregroundStyle(Theme.mute)
                    }
                    Spacer(minLength: 8)
                    Button { p.skip(-15) } label: { Image(systemName: "gobackward.15") }.help("15 s zurück")
                    Button { p.toggle() } label: {
                        Image(systemName: p.isPlaying ? "pause.fill" : "play.fill").frame(width: 30, height: 30)
                            .background(Theme.fg, in: Circle()).foregroundStyle(Theme.bg)
                    }
                    .keyboardShortcut(.space, modifiers: [.option])
                    Button { p.skip(15) } label: { Image(systemName: "goforward.15") }.help("15 s vor")
                    Menu {
                        ForEach([0.8, 1.0, 1.25, 1.5, 1.75, 2.0], id: \.self) { r in
                            Button(String(format: "%.2g×", r)) { p.rate = Float(r) }
                        }
                    } label: { Text(String(format: "%.2g×", p.rate)).font(Theme.mono(11)) }
                    .menuStyle(.borderlessButton).fixedSize().help("Geschwindigkeit")
                    if !p.chapters.isEmpty {
                        Menu {
                            ForEach(p.chapters, id: \.self) { ch in
                                Button("\(PodcastPlayer.clock(Double(ch.seconds)))  \(ch.title)") { p.seek(to: Double(ch.seconds)) }
                            }
                        } label: { Image(systemName: "list.bullet") }
                        .menuStyle(.borderlessButton).fixedSize().help("Kapitel")
                    }
                    Button {
                        request = HighlightRequest(itemId: ep.id, itemTitle: ep.title, source: ep.sourceName, url: ep.link,
                                                   format: .podcast, quote: "", timestamp: p.position)
                    } label: { Label("Stelle markieren", systemImage: "highlighter").font(Theme.sans(12)) }
                    Button { p.stop() } label: { Image(systemName: "xmark") }.help("Beenden")
                }
                .buttonStyle(.plain)
                .font(.system(size: 14))
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 10)
            .background(Theme.side)
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
            .highlightSheet($request)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// Seekable progress line
struct ScrubLine: View {
    let position: Double
    let length: Double
    let onSeek: (Double) -> Void
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line).frame(height: 3)
                Capsule().fill(Theme.accent).frame(width: length > 0 ? g.size.width * min(1, position / length) : 0, height: 3)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { p in if length > 0 { onSeek(length * Double(p.x / g.size.width)) } }
        }
        .frame(height: 10)
    }
}

/// Small animated equalizer for "Läuft" (still when Reduce Motion is on)
struct Equalizer: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.15, paused: Motion.reduce)) { t in
            let s = t.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(0..<3) { i in
                    Capsule().fill(Theme.accent)
                        .frame(width: 2.5, height: Motion.reduce ? 6 : 3 + 7 * abs(sin(s * 4 + Double(i) * 1.3)))
                }
            }
            .frame(width: 12, height: 11, alignment: .bottom)
        }
    }
}
