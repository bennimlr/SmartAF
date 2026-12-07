import SwiftUI
import AppKit

func hexColor(_ hex: String) -> Color {
    let v = UInt32(hex, radix: 16) ?? 0x777777
    return Color(nsColor: NSColor(hex: v))
}

struct LearnView: View {
    @Environment(AppModel.self) private var model
    @Environment(PackStore.self) private var packs
    private let catalog = LearningCatalog.shared
    @State private var query = ""

    var body: some View {
        if let id = model.learnPackID, let pack = packs.pack(id) {
            PackPage(pack: pack)
        } else if model.learnCategoryID == "persoenlichkeiten" {
            PeoplePage()
        } else if let id = model.learnCategoryID, let cat = catalog.categories.first(where: { $0.id == id }) {
            CategoryPage(category: cat)
        } else {
            PageScaffold(kicker: "Jeden Tag etwas Sinnvolles", title: "Lernen") {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.mute)
                    TextField("In \(catalog.allResources.count) Lernquellen suchen, z. B. „Rom“, „Statistik“, „Klima“", text: $query).textFieldStyle(.plain)
                    if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(Theme.faint) }
                }
                .padding(9).hairline(8)
                if !query.isEmpty {
                    let hits = catalog.search(query)
                    SectionHeader(title: hits.isEmpty ? "Nichts gefunden" : "\(hits.count) Treffer")
                    VStack(spacing: 0) {
                        ForEach(hits) { r in
                            ResourceRow(resource: r, showCategory: true)
                            Divider().overlay(Theme.line)
                        }
                    }
                } else {
                    sections
                }
            }
        }
    }

    @ViewBuilder private var sections: some View {
        LearnPacksSection()
        SectionHeader(title: "Kategorien")
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
            Button { model.learnCategoryID = "persoenlichkeiten" } label: { PeopleCard() }.buttonStyle(.plain)
            ForEach(catalog.categories) { c in
                Button { model.learnCategoryID = c.id } label: { CategoryCard(category: c) }.buttonStyle(.plain)
            }
        }
        KnowledgeMapSection().id("wissenskarte")
        SectionHeader(title: "Heute entdecken")
        VStack(spacing: 0) {
            ForEach(catalog.daily(5)) { r in
                ResourceRow(resource: r, showCategory: true)
                Divider().overlay(Theme.line)
            }
        }
    }
}

struct CategoryCard: View {
    let category: LearnCategory
    var body: some View {
        let color = hexColor(category.color)
        HStack(spacing: 14) {
            Image(systemName: category.symbol).font(.system(size: 22, weight: .medium)).foregroundStyle(.white)
                .frame(width: 52, height: 52).background(color, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(category.title).font(Theme.sans(15, weight: .semibold))
                Text(summary).font(Theme.sans(12)).foregroundStyle(Theme.mute)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(color)
        }
        .padding(16)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
    }

    private var summary: String {
        let kinds = Dictionary(grouping: category.resources, by: \.kind)
        return ResourceKind.allCases.compactMap { k in kinds[k].map { "\($0.count) \(k.title)" } }.prefix(3).joined(separator: " · ")
    }
}

struct CategoryPage: View {
    let category: LearnCategory
    @Environment(AppModel.self) private var model
    @State private var kind: ResourceKind?
    @State private var topic: String?

    /// Unterthemen in der Reihenfolge, in der sie zuerst vorkommen; Quellen ohne Unterthema zuletzt
    private var topics: [String] {
        var seen: [String] = []
        for r in category.resources { if let t = r.topic, !seen.contains(t) { seen.append(t) } }
        return seen
    }

    var body: some View {
        let list = category.resources.filter { (kind == nil || $0.kind == kind) && (topic == nil || $0.topic == topic) }
        PageScaffold(kicker: "Lernen", title: category.title) {
            HStack(spacing: 16) {
                BackButton(title: "Alle Kategorien")
                ChipGroup(label: "Art", options: ResourceKind.allCases.filter { k in category.resources.contains { $0.kind == k } }.map { ($0.title, $0) }, selection: $kind)
            }
            if topics.count > 1 {
                ChipGroup(label: "Thema", options: topics.map { ($0, $0) }, selection: $topic)
            }
            let groups = (topics + [""]).compactMap { t -> (String, [Resource])? in
                let items = list.filter { ($0.topic ?? "") == t }
                return items.isEmpty ? nil : (t, items)
            }
            ForEach(groups, id: \.0) { group in
                if topics.count > 1 { SectionHeader(title: group.0.isEmpty ? "Kanäle & Sammlungen" : group.0) }
                VStack(spacing: 0) {
                    ForEach(group.1) { r in
                        ResourceRow(resource: r)
                        Divider().overlay(Theme.line)
                    }
                }
            }
            Text("Alle Quellen sind frei zugänglich und stammen von Universitäten, öffentlich-rechtlichen Sendern, Fachmedien und Nachschlagewerken.")
                .font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
        }
    }
}

struct ResourceRow: View {
    let resource: Resource
    var showCategory = false
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.read(resource.target) } label: {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: resource.kind.symbol).font(.system(size: 17)).foregroundStyle(Theme.accent).frame(width: 34, height: 34)
                    .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(resource.kind.title).font(Theme.sans(10.5, weight: .semibold)).foregroundStyle(Theme.mute).textCase(.uppercase)
                        if showCategory, let c = LearningCatalog.shared.category(of: resource) {
                            Text("· " + c.title).font(Theme.sans(10.5)).foregroundStyle(Theme.faint)
                        }
                        Text(resource.lang.uppercased()).font(Theme.mono(9.5)).foregroundStyle(Theme.faint)
                            .padding(.horizontal, 4).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.line))
                    }
                    Text(resource.title).font(Theme.serif(17, weight: .semibold))
                    HStack(spacing: 8) {
                        Text(resource.source).font(Theme.sans(12)).foregroundStyle(Theme.mute)
                        if resource.feed == nil { ProgressBadge(url: resource.url) }
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.faint)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
