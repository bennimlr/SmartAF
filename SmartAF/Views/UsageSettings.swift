import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Einstellungen → Nutzung: was die App über die eigene Nutzung zählt, zum Kopieren oder Sichern.
struct UsageSettingsForm: View {
    @State private var log = UsageLog.shared
    @State private var copied = false
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                Text("SmartAF zählt nur auf diesem Mac mit, welche Bereiche, Abschnitte und Funktionen du wie oft und wie lange benutzt. Gespeichert werden keine Artikel, Titel oder Adressen, und nichts wird gesendet. Den Bericht kannst du kopieren oder als Datei sichern und weitergeben.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("Erfasst seit", value: log.data.since.formatted(.dateTime.day().month(.wide).year().hour().minute().locale(.de)))
                LabeledContent("Aktive Tage", value: "\(log.data.activeDays.count)")
            }
            Section("Zeit je Bereich") {
                let areas = UsageLog.areas(log.data)
                let top = max(1, areas.map(\.seconds).max() ?? 1)
                ForEach(areas) { a in
                    HStack(spacing: 10) {
                        Text(a.title).frame(width: 84, alignment: .leading)
                        GeometryReader { g in
                            RoundedRectangle(cornerRadius: 3).fill(Theme.accent.opacity(a.visits == 0 ? 0 : 0.75))
                                .frame(width: max(a.visits == 0 ? 0 : 3, g.size.width * a.seconds / top))
                        }
                        .frame(height: 10)
                        Text(a.visits == 0 ? "nie geöffnet" : "\(Self.duration(a.seconds)) · \(a.share) %")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            .frame(width: 110, alignment: .trailing)
                    }
                }
            }
            Section("Bericht") {
                HStack {
                    Button(copied ? "Kopiert" : "Bericht kopieren") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(log.report(), forType: .string)
                        copied = true
                    }
                    Button("Als Datei sichern …") { saveFile() }
                    Spacer()
                    Button("Zurücksetzen …", role: .destructive) { confirmReset = true }
                        .confirmationDialog("Alle gezählten Nutzungsdaten löschen?", isPresented: $confirmReset) {
                            Button("Zurücksetzen", role: .destructive) { log.reset(); copied = false }
                        }
                }
                Text("Der Bericht ist Markdown mit Tabellen. „Als Datei sichern“ legt daneben die Rohdaten als JSON ab.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { log.flush() }
    }

    static func duration(_ s: Double) -> String {
        let m = Int(s / 60)
        return m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
    }

    private func saveFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue = "SmartAF-Nutzung-\(Date.now.formatted(.iso8601.year().month().day())).md"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? log.report().write(to: url, atomically: true, encoding: .utf8)
        try? log.json().write(to: url.deletingPathExtension().appendingPathExtension("json"), atomically: true, encoding: .utf8)
    }
}
