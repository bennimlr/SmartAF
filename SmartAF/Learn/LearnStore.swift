import Foundation
import Observation

/// Lädt „An diesem Tag“ aus Kalenderblatt-Sendungen (Deutschlandfunk, BR, WDR).
/// Diese Redaktionen wählen jeden Tag ein bedeutendes historisches Ereignis aus.
@MainActor @Observable
final class LearnStore {
    struct DayItem: Identifiable, Hashable { let source: OnThisDaySource; let episode: Episode; var id: String { source.id } }

    private(set) var onThisDay: [DayItem] = []
    private(set) var loadedDay: Date?
    let catalog: LearningCatalog

    init(catalog: LearningCatalog = .shared) { self.catalog = catalog }

    func loadIfNeeded(now: Date = .now) async {
        if let d = loadedDay, Calendar.current.isDate(d, inSameDayAs: now), !onThisDay.isEmpty { return }
        loadedDay = now
        let sources = catalog.onThisDay
        let items = await withTaskGroup(of: DayItem?.self) { group in
            for s in sources {
                group.addTask {
                    let eps = await PodcastLoader.episodes(s.feed)
                    return PodcastLoader.today(eps, now: now).map { DayItem(source: s, episode: $0) }
                }
            }
            var out: [DayItem] = []
            for await i in group { if let i { out.append(i) } }
            return out
        }
        // Reihenfolge wie in der Liste, heutige Folgen zuerst
        onThisDay = items.sorted { a, b in
            let ta = Calendar.current.isDate(a.episode.published, inSameDayAs: now), tb = Calendar.current.isDate(b.episode.published, inSameDayAs: now)
            if ta != tb { return ta }
            return (sources.firstIndex(of: a.source) ?? 0) < (sources.firstIndex(of: b.source) ?? 0)
        }
    }
}
