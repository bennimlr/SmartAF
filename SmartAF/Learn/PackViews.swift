import SwiftUI
import AppKit

/// Lernpakete in der Lernen-Ansicht: eingefügte Pakete und Knopf zum Einfügen.
struct LearnPacksSection: View {
    @Environment(AppModel.self) private var model
    @Environment(PackStore.self) private var packs
    @State private var pasting = UserDefaults.standard.bool(forKey: "pastePack")

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionHeader(title: "Lernpakete")
                Button { pasting = true } label: { Label("Paket einfügen", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
            }
            if packs.packs.isEmpty {
                Text("Noch keine Pakete. Unter „Paket einfügen“ gibst du ein Thema ein, kopierst den Prompt für Claude und fügst die Antwort ein.")
                    .font(Theme.sans(13)).foregroundStyle(Theme.mute)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                ForEach(packs.packs) { p in
                    Button { model.learnPackID = p.id } label: { PackCard(pack: p) }.buttonStyle(.plain)
                }
            }
        }
        .sheet(isPresented: $pasting) { PasteSheet() }
    }
}

struct PackCard: View {
    let pack: Pack
    @Environment(PackStore.self) private var packs

    var body: some View {
        let color = hexColor(pack.color ?? "2E56C9")
        let prog = packs.progress(pack)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: pack.symbol ?? "shippingbox").font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(color, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(pack.title).font(Theme.sans(15, weight: .semibold))
                    Text("\(pack.steps.count) Schritte · \(pack.steps.reduce(0) { $0 + $1.resources.count }) Quellen").font(Theme.sans(12)).foregroundStyle(Theme.mute)
                }
            }
            ProgressView(value: Double(prog.done), total: Double(max(prog.total, 1))).tint(color)
            Text("\(prog.done) von \(prog.total) erledigt").font(Theme.sans(11.5)).foregroundStyle(Theme.mute)
        }
        .padding(16)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
    }
}

/// Fenster zum Einfügen: prüft das Paket und zeigt eine Vorschau, bevor es hinzugefügt wird.
struct PasteSheet: View {
    @Environment(PackStore.self) private var packs
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var topic = ""
    @State private var copied = false

    private func copyPrompt() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(PackPrompt.text(topic: topic), forType: .string)
        copied = true
        Task { try? await Task.sleep(for: .seconds(2)); copied = false }
    }

    var body: some View {
        let result = Result { try Pack.parse(text) }
        VStack(alignment: .leading, spacing: 14) {
            Text("Lernpaket einfügen").font(Theme.serif(24, weight: .bold))
            Text("1. Thema eingeben und den Prompt kopieren. Ihn in einen Chat mit Claude einfügen.").font(Theme.sans(13)).foregroundStyle(Theme.mute)
            HStack(spacing: 8) {
                TextField("Thema, z. B. „Halbleiter“ oder „Habsburger“", text: $topic).textFieldStyle(.roundedBorder)
                Button { copyPrompt() } label: { Label(copied ? "Kopiert" : "Prompt kopieren", systemImage: copied ? "checkmark" : "doc.on.doc") }
                    .disabled(topic.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text("2. Die Antwort von Claude hier einfügen (⌘V).").font(Theme.sans(13)).foregroundStyle(Theme.mute)
            TextEditor(text: $text).font(Theme.mono(12)).frame(minHeight: 220).padding(6).hairline(8)
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                switch result {
                case .success(let p):
                    VStack(alignment: .leading, spacing: 4) {
                        Label("\(p.title): \(p.steps.count) Schritte, \(p.allResources.count) Quellen, \(p.feeds?.count ?? 0) News-Feeds", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Theme.good).font(Theme.sans(13, weight: .medium))
                        ForEach(p.warnings, id: \.self) { w in Label(w, systemImage: "exclamationmark.triangle").font(Theme.sans(12)).foregroundStyle(Theme.amber) }
                        if packs.pack(p.id) != nil { Text("Ein Paket mit dieser ID gibt es schon, es wird ersetzt.").font(Theme.sans(12)).foregroundStyle(Theme.mute) }
                    }
                case .failure(let e):
                    Label(e.localizedDescription, systemImage: "xmark.octagon").font(Theme.sans(12.5)).foregroundStyle(.red)
                }
            }
            HStack {
                Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Hinzufügen") {
                    if let p = try? packs.add(text) {
                        model.learnPackID = p.id
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled((try? result.get()) == nil)
            }
        }
        .padding(24)
        .frame(width: 620)
        .onAppear {
            // Für Screenshots in der CI: Beispielpaket vorbefüllen
            if UserDefaults.standard.bool(forKey: "pastePack") { topic = "Halbleiter" }
            if UserDefaults.standard.bool(forKey: "pastePack"), let u = Bundle.main.url(forResource: "boerse", withExtension: "json", subdirectory: "data/pakete") {
                text = (try? String(contentsOf: u, encoding: .utf8)) ?? ""
            }
        }
    }
}

struct PackPage: View {
    let pack: Pack
    @Environment(AppModel.self) private var model
    @Environment(PackStore.self) private var packs
    @Environment(NewsStore.self) private var news
    @State private var confirmRemove = false

    var body: some View {
        let prog = packs.progress(pack)
        PageScaffold(kicker: "Lernpaket", title: pack.title) {
            HStack(spacing: 16) {
                BackButton(title: "Lernen")
                Text("\(prog.done) von \(prog.total) erledigt").font(Theme.sans(12.5)).foregroundStyle(Theme.mute)
                Spacer()
                if !(pack.feeds ?? []).isEmpty {
                    Button { showNews() } label: { Label("News zum Thema", systemImage: "newspaper") }
                }
                Button("Entfernen", role: .destructive) { confirmRemove = true }
            }
            ForEach(Array(pack.steps.enumerated()), id: \.offset) { i, step in
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(i + 1). \(step.title)").font(Theme.serif(21, weight: .semibold))
                    ForEach(Array(step.resources.enumerated()), id: \.offset) { j, r in
                        PackResourceRow(pack: pack, resource: r, index: i * 100 + j)
                    }
                }
                .padding(.bottom, 8)
            }
            ChartsSection(charts: ExplainerCharts.charts(title: pack.title, text: pack.steps.map(\.title).joined(separator: " · ")))
            let primary = PrimarySources.matches(pack: pack)
            if !primary.isEmpty {
                SectionHeader(title: "Primärquellen", detail: "Reden, Fotos, Dokumente")
                ForEach(primary) { PrimarySourceCard(source: $0) }
            }
            if let more = pack.more, !more.isEmpty {
                SectionHeader(title: "Weitere Quellen")
                ForEach(Array(more.enumerated()), id: \.offset) { j, r in
                    PackResourceRow(pack: pack, resource: r, index: 10_000 + j, checkable: false)
                }
            }
            ListenSection(keywords: Listening.keywords(pack: pack)).id("anhoeren")
            DocsSection(term: pack.title)
        }
        .confirmationDialog("„\(pack.title)“ entfernen?", isPresented: $confirmRemove) {
            Button("Entfernen", role: .destructive) { model.learnPackID = nil; packs.remove(pack) }
        }
    }

    private func showNews() {
        let urls = Set((pack.feeds ?? []).map(\.url))
        var ids = Set(pack.newsFeeds.map(\.id))
        ids.formUnion(news.catalog.feeds.filter { urls.contains($0.url) }.map(\.id))
        model.newsFilter = NewsFilter(feedIDs: ids, packTitle: "Paket: " + pack.title)
        model.readerStack = []
        model.openStoryID = nil
        model.tab = .news
        Task { await news.refresh() }
    }
}

struct PackResourceRow: View {
    let pack: Pack
    let resource: Pack.PackResource
    let index: Int
    var checkable = true
    @Environment(AppModel.self) private var model
    @Environment(PackStore.self) private var packs

    var body: some View {
        let key = PackStore.key(pack, resource)
        let done = packs.isDone(key)
        HStack(spacing: 10) {
            if checkable {
                Button { packs.toggleDone(key) } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 18)).foregroundStyle(done ? Theme.good : Theme.faint)
                }
                .buttonStyle(.plain).help(done ? "Als offen markieren" : "Als erledigt markieren")
            }
            ResourceRow(resource: pack.resource(resource, index: index))
                .opacity(done ? 0.6 : 1)
        }
    }
}
