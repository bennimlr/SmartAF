import SwiftUI
import AppKit
import SmartAFCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        @Bindable var model = model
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
        .onChange(of: model.settings) { model.saveSettings() }
        .onChange(of: model.settings.useAI) { if model.settings.useAI { model.curateInBackground() } }
    }
}
