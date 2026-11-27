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
                Text("Der Tageswechsel (\(model.settings.dayStart):00 Uhr) kommt aus Schicht Habits.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
        .onChange(of: model.settings) { model.saveSettings() }
    }
}
