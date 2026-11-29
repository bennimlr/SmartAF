import SwiftUI
import AppKit

/// Design tokens from docs/ui-spec.md (editorial minimalism). Light/dark follow the system appearance.
enum Theme {
    static func dynamicNS(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1, darkAlpha: CGFloat? = nil) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? (darkAlpha ?? alpha) : alpha)
        }
    }

    /// AppKit versions for the native reader text view
    enum NS {
        static let bg = Theme.dynamicNS(0xFAF9F6, 0x131312)
        static let fg = Theme.dynamicNS(0x1D1C1A, 0xE8E5DF)
        static let mute = Theme.dynamicNS(0x77726A, 0x8F8A82)
        static let accent = Theme.dynamicNS(0x2E56C9, 0x86A2FF)
        static let amberSoft = Theme.dynamicNS(0xE8AA28, 0xF0B43C, alpha: 0.28, darkAlpha: 0.26)
        static let selection = Theme.dynamicNS(0x2E56C9, 0x7E9CFF, alpha: 0.18, darkAlpha: 0.28)

        static func serif(_ size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
            var d = NSFont.systemFont(ofSize: size, weight: weight).fontDescriptor.withDesign(.serif) ?? NSFont.systemFont(ofSize: size).fontDescriptor
            if italic { d = d.withSymbolicTraits(.italic) }
            return NSFont(descriptor: d, size: size) ?? .systemFont(ofSize: size)
        }
    }

    static func dynamic(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1, darkAlpha: CGFloat? = nil) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? (darkAlpha ?? alpha) : alpha)
        })
    }

    // Direction A tokens (docs/ui-spec-a.md)
    /// paper
    static let bg = dynamic(0xFAF9F6, 0x131312)
    /// same paper for bars (no sidebar any more)
    static let side = dynamic(0xF4F2EE, 0x181817)
    static let line = dynamic(0xE6E2DA, 0x2A2927)
    /// ink
    static let fg = dynamic(0x1D1C1A, 0xE8E5DF)
    static let mute = dynamic(0x77726A, 0x8F8A82)
    static let faint = dynamic(0xA9A49B, 0x5C5953)
    static let accent = dynamic(0x2E56C9, 0x86A2FF)
    static let accentSoft = dynamic(0x2E56C9, 0x86A2FF, alpha: 0.08, darkAlpha: 0.12)
    /// Only for highlights, expiry and the star
    static let amber = dynamic(0xC98A0E, 0xEBB24A)
    static let amberSoft = dynamic(0xE8AA28, 0xEBB24A, alpha: 0.26, darkAlpha: 0.24)
    static let good = dynamic(0x2D8A57, 0x5CC08A)
    static let goodSoft = dynamic(0x2D8A57, 0x5CC08A, alpha: 0.10, darkAlpha: 0.12)
    /// Cards
    static let raise = dynamic(0xFFFFFF, 0x1A1A19)

    // MARK: type

    /// Reading text (New York, the system serif)
    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .serif) }
    static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
    /// Timestamps and shortcuts
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .monospaced) }

    static let readingWidth: CGFloat = 640   // ≈ 65ch at 17 px
    static let navWidth: CGFloat = 220
    static let inspectorWidth: CGFloat = 320
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension View {
    /// 1 px hairline border
    func hairline(_ radius: CGFloat = 8) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.line, lineWidth: 1))
    }

    /// Raised card: white/dark surface with a hairline instead of a shadow
    func raisedCard(_ radius: CGFloat = 10, selected: Bool = true) -> some View {
        background(selected ? Theme.raise : .clear, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(selected ? Theme.line : .clear, lineWidth: 1))
    }
}

/// Small shortcut chip ("⌘K")
struct KeyChip: View {
    let text: String
    var body: some View {
        Text(text).font(Theme.mono(10.5)).foregroundStyle(Theme.mute)
            .padding(.horizontal, 5).padding(.vertical, 1.5)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.line))
    }
}

/// Subtle animation that respects "Bewegung reduzieren"
struct Motion {
    static var reduce: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    static var spring: Animation? { reduce ? nil : .spring(response: 0.32, dampingFraction: 0.86) }
    static var fade: Animation? { reduce ? nil : .easeOut(duration: 0.18) }
}

extension Locale {
    /// Dates and relative times in German everywhere ("vor 16 Stunden")
    static let de = Locale(identifier: "de_DE")
}

/// Quiet text button for the editorial look: no bezel, muted text, accent on hover, subtle press
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { QuietButton(configuration: configuration) }

    struct QuietButton: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var enabled
        @State private var hover = false
        var body: some View {
            configuration.label
                .font(Theme.sans(12.5, weight: .medium))
                .labelStyle(.titleAndIcon)
                .foregroundStyle(!enabled ? Theme.faint : (hover ? Theme.accent : Theme.mute))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(hover && enabled ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 6))
                .opacity(configuration.isPressed ? 0.6 : 1)
                .contentShape(Rectangle())
                .onHover { hover = $0 }
        }
    }
}

/// Filled accent pill for the one primary action of a row or card
struct PrimaryPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.sans(12.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Theme.accent, in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// Darstellung: System · Hell · Dunkel
enum Appearance: String, CaseIterable {
    case system, light, dark
    var label: String { switch self { case .system: "System"; case .light: "Hell"; case .dark: "Dunkel" } }

    @MainActor static func apply(_ raw: String) {
        switch Appearance(rawValue: raw) ?? .system {
        case .system: NSApplication.shared.appearance = nil
        case .light: NSApplication.shared.appearance = NSAppearance(named: .aqua)
        case .dark: NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        }
    }

    var next: Appearance { switch self { case .system: .light; case .light: .dark; case .dark: .system } }
}

/// Small uppercase section label ("ZUERST", "HEUTE LESEN" …)
struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(Theme.sans(11, weight: .semibold)).kerning(0.9).foregroundStyle(Theme.mute)
    }
}
