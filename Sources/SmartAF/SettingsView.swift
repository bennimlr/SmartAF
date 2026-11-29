import SwiftUI
import AppKit
import SmartAFCore

/// Settings window: Allgemein / Quellen / Abos & Logins / Schicht Habits
struct SettingsView: View {
    @AppStorage("settingsTab") private var tab = "general"

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings().tabItem { Label("Allgemein", systemImage: "gearshape") }.tag("general")
            SourcesSettings().tabItem { Label("Quellen", systemImage: "dot.radiowaves.up.forward") }.tag("sources")
            SubscriptionSettings().tabItem { Label("Abos & Logins", systemImage: "person.badge.key") }.tag("subscriptions")
            HabitsSettings().tabItem { Label("Schicht Habits", systemImage: "link") }.tag("habits")
        }
    }
}

struct HabitsSettings: View {
    @Environment(AppModel.self) private var model
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        Form {
            Section("Schicht Habits") {
                if model.isConnected {
                    LabeledContent("Status") {
                        HStack { Image(systemName: "checkmark.seal.fill").foregroundStyle(.green); Text("Verbunden · \(model.cards.count) Karten") }
                    }
                    HStack {
                        Button("Jetzt synchronisieren") { Task { await model.sync() } }
                        Button("Trennen", role: .destructive) { model.disconnect() }
                    }
                } else {
                    Text("In Schicht Habits: Profil → Daten → „SmartAF verbinden“. Der Code landet in der Zwischenablage. Er ist wie ein Passwort: nur hier einfügen.")
                        .font(.callout).foregroundStyle(.secondary)
                    SecureField("Code einfügen", text: $code)
                    HStack {
                        Button("Aus Zwischenablage") { code = NSPasteboard.general.string(forType: .string) ?? "" }
                        Spacer()
                        if busy { ProgressView().controlSize(.small) }
                        Button("Verbinden") {
                            busy = true
                            Task {
                                error = await model.connect(code: code)
                                busy = false
                                if error == nil { code = "" }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(code.isEmpty || busy)
                    }
                    if let error { Text(error).foregroundStyle(.red).font(.callout) }
                }
            }

        }
        .formStyle(.grouped)
        .padding()
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage("showMenuBar") private var showMenuBar = true
    @AppStorage("appearanceMode") private var appearanceMode = "system"

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Lernen") {
                Toggle("Wikipedia-Artikel auf Deutsch, wenn vorhanden", isOn: $model.settings.preferGerman)
                Picker("Tiefe der Entdeckungen", selection: $model.settings.depth) {
                    Text("Wichtigste 10.000 Artikel").tag(4)
                    Text("Wichtigste 50.000 Artikel (mehr Neues)").tag(5)
                }
                Stepper("Neue Karten pro Tag: \(model.settings.newPerDay)", value: $model.settings.newPerDay, in: 0...50)
                Stepper(model.settings.dailyCap == 0 ? "Neues pro Tag: kein Limit" : "Neues pro Tag: \(model.settings.dailyCap) – dann „Heute reicht's“",
                        value: $model.settings.dailyCap, in: 0...30)
                Text("Der Tageswechsel (\(model.settings.dayStart):00 Uhr) kommt aus Schicht Habits.").font(.caption).foregroundStyle(.secondary)
            }

            Section("Lesen") {
                Picker("Links in SmartAF öffnen", selection: $model.settings.openInApp) {
                    Text("Nur Abo-Quellen").tag(LocalSettings.OpenInApp.paidOnly)
                    Text("Immer").tag(LocalSettings.OpenInApp.always)
                    Text("Nie (Standardbrowser)").tag(LocalSettings.OpenInApp.never)
                }
                Text("Im SmartAF-Browser meldest du dich einmal ganz normal an (z. B. bei der FT) und bleibst angemeldet. SmartAF sieht deine Passwörter nicht.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Darstellung") {
                Picker("Darstellung", selection: $appearanceMode) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.label).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .onChange(of: appearanceMode) { Appearance.apply(appearanceMode) }
                Text("Auch über Darstellung im Menü „Darstellung“ oder ⌘⇧L.").font(.caption).foregroundStyle(.secondary)
            }

            Section("Erinnerung & Menüleiste") {
                Toggle("Tägliche Erinnerung", isOn: $model.settings.reminderOn)
                if model.settings.reminderOn {
                    Picker("Uhrzeit", selection: $model.settings.reminderHour) {
                        ForEach(6..<23) { Text("\($0):00 Uhr").tag($0) }
                    }
                }
                Text("Höchstens einmal am Tag und nur, wenn Karten fällig sind oder „Dein Tag“ etwas für dich hat.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Symbol in der Menüleiste (fällige Karten, Link für später)", isOn: $showMenuBar)
            }

            Section("Apple Intelligence") {
                Toggle("KI zum Sortieren verwenden", isOn: $model.settings.useAI)
                    .disabled(!Curator.isAvailable)
                Text(Curator.isAvailable
                     ? "Läuft auf diesem Mac, kostenlos und offline. Die KI ordnet nur Vorhandenes (Thema, Lohnt-sich-Wert, Doppelte) – sie schreibt keine Inhalte."
                     : "Apple Intelligence ist auf diesem Mac nicht verfügbar – SmartAF funktioniert ohne sie wie gewohnt.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(maxWidth: 640)
        .onChange(of: model.settings) { model.saveSettings() }
        .onChange(of: model.settings.useAI) { if model.settings.useAI { model.curateInBackground() } }
        .onChange(of: model.settings.reminderOn) { Reminder.update(model) }
        .onChange(of: model.settings.reminderHour) { Reminder.update(model) }
    }
}
