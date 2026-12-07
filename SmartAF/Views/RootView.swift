import SwiftUI
import AppKit

struct RootView: View {
    @Environment(AppModel.self) private var model
    /// Für Screenshots: Quellenauswahl als Blatt im Hauptfenster (-sourcesSheet YES)
    @State private var sourcesSheet = UserDefaults.standard.bool(forKey: "sourcesSheet")
    /// Für Screenshots: Nutzungsbericht als Blatt (-usageSheet YES)
    @State private var usageSheet = UserDefaults.standard.bool(forKey: "usageSheet")
    @AppStorage("librarySection") private var librarySection = LibraryView.Section.saved.rawValue

    var body: some View {
        VStack(spacing: 0) {
            TopBar()
            Divider().overlay(Theme.line)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .sheet(isPresented: $sourcesSheet) { SourcesSettingsForm().frame(width: 560, height: 640) }
                .sheet(isPresented: $usageSheet) { UsageSettingsForm().frame(width: 560, height: 640) }
        }
        .background(Theme.bg)
        .ignoresSafeArea(.container, edges: .top)
        .overlay(alignment: .bottomTrailing) {
            if model.quickNote { QuickNotePanel().padding(22).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .animation(Motion.fade, value: model.quickNote)
        .overlay {
            if model.showPalette {
                CommandPaletteView().transition(.opacity)
            }
        }
        .animation(Motion.fade, value: model.showPalette)
        .foregroundStyle(Theme.fg)
        .onAppear(perform: installMouseBack)
        // Nutzungs-Analytik (nur lokal): welche Seiten wie lange offen sind und was benutzt wird
        .environment(\.usageScreen, probe.screen)
        .onAppear { UsageLog.shared.observeAppActivity(); UsageLog.shared.observe(nil, probe) }
        .onChange(of: probe) { old, new in UsageLog.shared.observe(old, new) }
        // Zuletzt Offenes merken, damit es nach dem nächsten Start wieder da ist
        .onChange(of: model.session) { _, new in if !AppSession.launchedWithArguments { new.save() } }
        .modifier(ReadLaterReceiver())
        .sheet(item: Binding(get: { PopupCenter.shared.current }, set: { PopupCenter.shared.current = $0 })) { PopupSheet(popup: $0) }
    }

    private var probe: UsageProbe { model.usageProbe(librarySection: librarySection) }

    /// Seitentaste „zurück“ an der Maus (Taste 4) wie überall auf dem Mac
    private func installMouseBack() {
        let m = model
        NSEvent.addLocalMonitorForEvents(matching: .otherMouseDown) { event in
            if event.buttonNumber == 3 { MainActor.assumeIsolated { m.goBack() }; return nil }
            return event
        }
    }

    @ViewBuilder private var content: some View {
        if let target = model.reader {
            ReaderPage(target: target)
        } else {
            tabContent
        }
    }

    @ViewBuilder private var tabContent: some View {
        switch model.tab {
        case .heute: TodayView()
        case .news: NewsView()
        case .lernen: LearnView()
        case .bibliothek: LibraryView()
        case .monitor: MonitorView()
        }
    }
}

/// Leiste ganz oben: Name links (neben den Fensterknöpfen), Tabs in der Mitte, Suche rechts.
struct TopBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                Text("SmartAF").font(Theme.serif(19, weight: .semibold))
                    .padding(.leading, 84)
                Spacer()
                Button { model.showPalette = true } label: {
                    HStack(spacing: 6) {
                        KeyChip(text: "⌘K")
                        Text("Suchen").font(Theme.sans(13)).foregroundStyle(Theme.mute)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .hairline(7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 16)
                .help("Suchen oder Befehl ausführen (⌘K)")
            }
            HStack(spacing: 4) {
                ForEach(Tab.allCases) { t in TabButton(tab: t) }
            }
        }
        .frame(height: Theme.barHeight)
        .background(Theme.bar)
        .gesture(WindowDragGesture())
    }
}

struct TabButton: View {
    let tab: Tab
    @Environment(AppModel.self) private var model
    @State private var hover = false

    var body: some View {
        let selected = model.tab == tab && model.reader == nil
        Button { model.tab = tab; model.readerStack = [] } label: {
            Text(tab.title)
                .font(Theme.sans(14, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Theme.accent : (hover ? Theme.fg : Theme.mute))
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(selected ? Theme.accentSoft : (hover ? Theme.line.opacity(0.5) : .clear),
                            in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
