import SwiftUI

/// ⌘K: Suchen, Befehl oder (später) URL einfügen.
struct CommandPaletteView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var selection = 0
    @FocusState private var focused: Bool

    private var results: [PaletteCommand] { PaletteCommand.filter(PaletteCommand.all, query: query) }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.scrim.ignoresSafeArea()
                .onTapGesture { model.showPalette = false }

            VStack(spacing: 0) {
                TextField("Suchen, Befehl oder URL einfügen", text: $query)
                    .textFieldStyle(.plain)
                    .font(Theme.sans(20))
                    .padding(.horizontal, 20).padding(.vertical, 16)
                    .focused($focused)
                    .onSubmit(runSelected)
                    .onKeyPress(.downArrow) { move(1); return .handled }
                    .onKeyPress(.upArrow) { move(-1); return .handled }
                    .onKeyPress(.escape) { model.showPalette = false; return .handled }
                Divider().overlay(Theme.line)

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            Kicker(text: "Befehle").padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 6)
                            if results.isEmpty {
                                Text("Nichts gefunden.").font(Theme.sans(14)).foregroundStyle(Theme.mute)
                                    .padding(.horizontal, 20).padding(.vertical, 10)
                            }
                            ForEach(Array(results.enumerated()), id: \.element.id) { i, c in
                                row(c, selected: i == selection)
                                    .id(i)
                                    .onTapGesture { model.run(c) }
                                    .onHover { if $0 { selection = i } }
                            }
                        }
                        .padding(.bottom, 8)
                    }
                    .frame(maxHeight: 420)
                    .onChange(of: selection) { _, s in proxy.scrollTo(s) }
                }

                Divider().overlay(Theme.line)
                Text("↵ öffnen · ↑↓ auswählen · esc schließen")
                    .font(Theme.mono(11)).foregroundStyle(Theme.mute)
                    .padding(.vertical, 9)
            }
            .frame(width: 620)
            .fixedSize(horizontal: false, vertical: true)
            .background(Theme.raise, in: RoundedRectangle(cornerRadius: 14))
            .hairline(14)
            .shadow(color: .black.opacity(0.18), radius: 30, y: 12)
            .padding(.top, 110)
        }
        .onAppear { focused = true }
        .onChange(of: query) { selection = 0 }
        .onExitCommand { model.showPalette = false }
    }

    private func row(_ c: PaletteCommand, selected: Bool) -> some View {
        HStack {
            Text(c.title).font(Theme.sans(15))
            Spacer()
            if let s = c.shortcut { Text(s).font(Theme.mono(12)).foregroundStyle(Theme.mute) }
            Text(c.hint).font(Theme.sans(13)).foregroundStyle(Theme.mute)
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(selected ? Theme.accentSoft : .clear)
        .contentShape(Rectangle())
    }

    private func move(_ d: Int) {
        guard !results.isEmpty else { return }
        selection = (selection + d + results.count) % results.count
    }

    private func runSelected() {
        guard results.indices.contains(selection) else { return }
        model.run(results[selection])
    }
}
