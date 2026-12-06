import SwiftUI
import AppKit

/// Design-Tokens: ruhiger Zeitungs-Look. Hell/Dunkel folgt dem System.
enum Theme {
    static func dynamic(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1, darkAlpha: CGFloat? = nil) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? (darkAlpha ?? alpha) : alpha)
        })
    }

    /// Papier
    static let bg = dynamic(0xFAF9F6, 0x131312)
    /// Leisten und Seitenleiste
    static let bar = dynamic(0xF4F2EE, 0x181817)
    static let line = dynamic(0xE6E2DA, 0x2A2927)
    /// Tinte
    static let fg = dynamic(0x1D1C1A, 0xE8E5DF)
    static let mute = dynamic(0x77726A, 0x8F8A82)
    static let faint = dynamic(0xA9A49B, 0x5C5953)
    static let accent = dynamic(0x2E56C9, 0x86A2FF)
    static let accentSoft = dynamic(0x2E56C9, 0x86A2FF, alpha: 0.08, darkAlpha: 0.14)
    /// Nur für Markierungen und Eilmeldungen
    static let amber = dynamic(0xC98A0E, 0xEBB24A)
    static let amberSoft = dynamic(0xE8AA28, 0xEBB24A, alpha: 0.26, darkAlpha: 0.24)
    static let good = dynamic(0x2D8A57, 0x5CC08A)
    /// Karten
    static let raise = dynamic(0xFFFFFF, 0x1A1A19)
    static let scrim = Color.black.opacity(0.22)

    /// Lesetext (New York, die System-Serifenschrift)
    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .serif) }
    static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
    /// Uhrzeiten und Tastenkürzel
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .monospaced) }

    static let contentWidth: CGFloat = 1040
    static let readingWidth: CGFloat = 660
    static let barHeight: CGFloat = 52
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension View {
    /// 1-px-Rahmen statt Schatten
    func hairline(_ radius: CGFloat = 8) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.line, lineWidth: 1))
    }

    func raisedCard(_ radius: CGFloat = 10) -> some View {
        background(Theme.raise, in: RoundedRectangle(cornerRadius: radius)).hairline(radius)
    }
}

/// Kleines Tastenkürzel-Kästchen („⌘K“)
struct KeyChip: View {
    let text: String
    var body: some View {
        Text(text).font(Theme.mono(10.5)).foregroundStyle(Theme.mute)
            .padding(.horizontal, 5).padding(.vertical, 1.5)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
    }
}

/// Kleine Überschrift in Großbuchstaben („TOP-MELDUNGEN“)
struct Kicker: View {
    let text: String
    var color: Color = Theme.mute
    var body: some View {
        Text(text.uppercased()).font(Theme.sans(11, weight: .semibold)).tracking(0.8).foregroundStyle(color)
    }
}

/// Animationen, die „Bewegung reduzieren“ respektieren
enum Motion {
    static var reduce: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    static var fade: Animation? { reduce ? nil : .easeOut(duration: 0.16) }
}

extension Locale {
    static let de = Locale(identifier: "de_AT")
}

extension Date {
    /// „14:05“
    var hm: String { formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(.de)) }
    /// „6. Dez., 14:05“
    var dayHM: String { formatted(.dateTime.day().month(.abbreviated).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(.de)) }
}

/// Einheitlicher Zurück-Knopf: ganze Fläche klickbar, geht über AppModel.goBack() genau einen Schritt zurück.
struct BackButton: View {
    let title: String
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.goBack() } label: {
            Label(title, systemImage: "chevron.left")
                .padding(.vertical, 6).padding(.trailing, 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).font(Theme.sans(13)).foregroundStyle(Theme.mute)
        .help("Zurück (⌘[)")
        .accessibilityIdentifier("zurueck")
    }
}
