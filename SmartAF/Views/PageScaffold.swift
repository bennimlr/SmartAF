import SwiftUI

/// Gemeinsamer Seitenrahmen: Kicker, große Überschrift, Inhalt in Lesebreite.
struct PageScaffold<Content: View>: View {
    let kicker: String
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 6) {
                        Kicker(text: kicker, color: Theme.accent)
                        Text(title).font(Theme.serif(38, weight: .bold))
                    }
                    content
                }
                .frame(maxWidth: Theme.contentWidth, alignment: .leading)
                .padding(.horizontal, 40).padding(.vertical, 32)
                .frame(maxWidth: .infinity)
            }
            // Für Screenshots: -scrollTo <id> springt zu einem Abschnitt
            .task {
                guard let target = UserDefaults.standard.string(forKey: "scrollTo") else { return }
                try? await Task.sleep(for: .seconds(4))
                withAnimation { proxy.scrollTo(target, anchor: .top) }
            }
        }
    }
}

/// Ein Abschnitt mit Überschrift und Hinweis, solange der Inhalt noch fehlt.
struct SectionPlaceholder: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(Theme.serif(24, weight: .semibold))
            Text(text).font(Theme.sans(14)).foregroundStyle(Theme.mute)
                .frame(maxWidth: .infinity, minHeight: 110, alignment: .center)
                .multilineTextAlignment(.center)
                .padding(20)
                .background(Theme.raise.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
        }
    }
}
