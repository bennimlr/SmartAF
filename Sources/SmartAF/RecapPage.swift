import SwiftUI
import SmartAFCore

/// Year heatmap of your learning and the "Wochenrückblick" – only your own finished items, highlights, notes and terms
struct RecapPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let daily = Activity.daily(model.progress, cards: model.cards)
        let week = Activity.week(model.progress, cards: model.cards, today: model.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Rückblick").font(Theme.serif(26, weight: .semibold))
                    Text("🔥 \(model.progress.streak(today: model.today)) Tage in Folge · \(daily.values.reduce(0, +)) Lernschritte insgesamt")
                        .font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                }
                Heatmap(daily: daily, today: model.today)

                Text("Deine Woche").font(Theme.serif(20, weight: .semibold))
                HStack(spacing: 10) {
                    stat("\(week.learned)", "gelernt")
                    stat("\(week.highlights.count)", "Highlights")
                    stat("\(week.terms.count)", "neue Begriffe")
                    stat("\(week.activeDays) / 7", "aktive Tage")
                }
                if !week.done.isEmpty {
                    section("Abgeschlossen")
                    ForEach(week.done) { it in
                        HStack {
                            Image(systemName: MyListView.icon(it.format)).foregroundStyle(Theme.mute).frame(width: 18)
                            Text(it.title).font(Theme.sans(13)).lineLimit(1)
                            Spacer()
                            Text(it.source).font(Theme.sans(11)).foregroundStyle(Theme.faint).lineLimit(1)
                            if let s = model.progress.ratings[it.id]?.stars { Text(String(repeating: "★", count: s)).font(Theme.sans(11)).foregroundStyle(Theme.amber) }
                        }
                    }
                }
                if !week.highlights.isEmpty {
                    section("Deine Highlights und Gedanken")
                    ForEach(week.highlights) { h in
                        VStack(alignment: .leading, spacing: 4) {
                            if !h.quote.isEmpty { Text("„\(h.quote)“").font(Theme.serif(14)).padding(.horizontal, 3).background(Theme.amberSoft) }
                            Text(h.note).font(Theme.serif(13.5)).foregroundStyle(Theme.mute)
                            Text("\(h.itemTitle) · \(h.created)").font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading).raisedCard(8)
                    }
                }
                if !week.terms.isEmpty {
                    section("Neu im Glossar")
                    ForEach(week.terms) { t in
                        (Text(t.term).font(Theme.serif(14, weight: .semibold)) + Text(" – \(t.definition)").font(Theme.serif(14)))
                    }
                }
                if week.done.isEmpty && week.highlights.isEmpty && week.terms.isEmpty {
                    Text("Diese Woche ist noch leer – ein Highlight oder ein abgeschlossener Artikel, und hier steht dein Rückblick.")
                        .font(Theme.serif(15)).foregroundStyle(Theme.mute)
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 18)
            .frame(maxWidth: 820, alignment: .leading).frame(maxWidth: .infinity)
        }
    }

    func stat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(Theme.serif(22, weight: .semibold))
            Text(l).font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).raisedCard(8)
    }

    func section(_ t: String) -> some View { Text(t).font(Theme.sans(12.5, weight: .semibold)).padding(.top, 4) }
}

struct Heatmap: View {
    let daily: [String: Int]
    let today: String

    var body: some View {
        let weeks = Activity.days(endingAt: today)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 3) {
                ForEach(weeks, id: \.first) { week in
                    VStack(spacing: 3) {
                        ForEach(week, id: \.self) { day in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(day > today ? Color.clear : color(Activity.level(daily[day] ?? 0)))
                                .frame(width: 11, height: 11)
                                .help("\(day): \(daily[day] ?? 0)")
                        }
                    }
                }
            }
            HStack(spacing: 4) {
                Text("weniger").font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
                ForEach(0..<5) { RoundedRectangle(cornerRadius: 2).fill(color($0)).frame(width: 10, height: 10) }
                Text("mehr").font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
            }
        }
        .padding(14).raisedCard(10)
    }

    func color(_ level: Int) -> Color {
        level == 0 ? Theme.line : Theme.good.opacity([0, 0.3, 0.5, 0.75, 1][level])
    }
}
