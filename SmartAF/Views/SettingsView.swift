import SwiftUI

/// Einstellungen (⌘,)
struct SettingsView: View {
    @Environment(NewsStore.self) private var news
    @State private var useAI = true
    @State private var available: Bool?
    @State private var confirmClear = false
    @State private var cleared = false

    var body: some View {
        TabView {
            general
            SourcesSettingsForm()
                .tabItem { Label("Quellen", systemImage: "newspaper") }
            UsageSettingsForm()
                .tabItem { Label("Nutzung", systemImage: "chart.bar") }
        }
        .frame(width: 560, height: 620)
    }

    private var general: some View {
        Form {
            Section("Apple Intelligence") {
                Toggle("Meldungen ohne Rubrik im Hintergrund einsortieren", isOn: $useAI)
                    .onChange(of: useAI) { _, v in news.sorter.enabled = v }
                Text("Apple Intelligence wählt auf diesem Mac nur eine Rubrik (Politik, Wirtschaft, …) für Meldungen, deren Feed keine angibt. Es schreibt und verändert keine Texte. Alle Inhalte stammen von den Medien selbst.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("Status", value: status)
                LabeledContent("Einsortiert", value: "\(news.sortedCount) Meldungen")
            }
            Section("Anmeldungen") {
                Text("Logins, Cookies und Cookie-Einwilligungen bleiben wie in Safari gespeichert, auch nach einem Neustart. Bei YouTube angemeldet zu sein gilt auch für Videos in der App.")
                    .font(.caption).foregroundStyle(.secondary)
                Button(cleared ? "Gelöscht" : "Alle Website-Daten löschen …", role: .destructive) { confirmClear = true }
                    .disabled(cleared)
                    .confirmationDialog("Alle Logins und Cookies löschen?", isPresented: $confirmClear) {
                        Button("Löschen", role: .destructive) { Task { await WebSession.clearAll(); cleared = true } }
                    }
            }
            Section("Feeds") {
                LabeledContent("Feeds", value: "\(news.activeFeeds.count) von \(news.allFeeds.count) aktiv")
                if !news.failedFeeds.isEmpty {
                    LabeledContent("Zuletzt nicht erreichbar", value: news.failedFeeds.joined(separator: ", "))
                }
            }
        }
        .formStyle(.grouped)
        .tabItem { Label("Allgemein", systemImage: "gearshape") }
        .task {
            useAI = news.sorter.enabled
            available = await AppleTopicClassifier().isAvailable
        }
    }

    private var status: String {
        switch available {
        case .none: "wird geprüft …"
        case .some(true): useAI ? "aktiv" : "ausgeschaltet"
        case .some(false): "auf diesem Mac nicht verfügbar (braucht macOS 26 und eingeschaltete Apple Intelligence)"
        }
    }
}
