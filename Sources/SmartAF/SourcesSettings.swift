import SwiftUI
import AppKit
import WebKit
import UniformTypeIdentifiers
import SmartAFCore

/// All sources in one table: topic, free/paid, on/off, last fetch, language; add, remove, restore, OPML
struct SourcesSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage("sourcesTopicFilter") private var topicFilter = ""
    @State private var search = ""
    @State private var kind: ContentSource.Kind? = nil
    @State private var state = StateFilter.all
    @State private var confirmRestore = false
    @State private var message: String?

    enum StateFilter: String, CaseIterable { case all = "Alle", on = "An", off = "Aus", broken = "Defekt" }

    var body: some View {
        let rows = filtered
        VStack(alignment: .leading, spacing: 10) {
            AddSourceField()
            Divider()
            HStack {
                TextField("Suchen", text: $search).textFieldStyle(.roundedBorder).frame(width: 180)
                Picker("Art", selection: $kind) {
                    Text("Alle Arten").tag(ContentSource.Kind?.none)
                    Text("Feed").tag(Optional(ContentSource.Kind.feed))
                    Text("YouTube").tag(Optional(ContentSource.Kind.youtube))
                    Text("Podcast").tag(Optional(ContentSource.Kind.podcast))
                }.fixedSize()
                Picker("Thema", selection: $topicFilter) {
                    Text("Alle Themen").tag("")
                    ForEach(Topics.all) { Text("\($0.emoji) \($0.name)").tag($0.id) }
                }.fixedSize()
                Picker("Status", selection: $state) { ForEach(StateFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.fixedSize()
                Spacer()
                Text("\(rows.count) Quellen").font(.caption).foregroundStyle(.secondary)
            }
            .labelsHidden()

            Table(rows) {
                TableColumn("Name") { e in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.source.name).lineLimit(1)
                        Text(e.source.kind == .youtube ? "@\(e.source.value)" : e.source.value).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .width(min: 200, ideal: 260)
                TableColumn("Art") { e in Text(Self.kindName(e.source.kind)) }.width(64)
                TableColumn("Thema") { e in
                    Picker("", selection: Binding(get: { e.topicId }, set: { model.setTopic($0, for: e) })) {
                        ForEach(Topics.all) { Text("\($0.emoji) \($0.name)").tag($0.id) }
                    }
                    .labelsHidden()
                }
                .width(min: 150, ideal: 190)
                TableColumn("Gratis/Abo") { e in
                    if e.source.paid { AboBadge() } else { Text("Gratis").foregroundStyle(.secondary) }
                }
                .width(72)
                TableColumn("Status") { e in
                    HStack(spacing: 6) {
                        Toggle("", isOn: Binding(get: { e.enabled }, set: { model.setEnabled(e.source, $0) })).toggleStyle(.switch).controlSize(.mini).labelsHidden()
                        statusText(e)
                    }
                }
                .width(min: 150, ideal: 190)
                TableColumn("Sprache") { e in Text(e.source.language.uppercased()).foregroundStyle(.secondary) }.width(52)
                TableColumn("") { e in
                    if !e.builtIn {
                        Button(role: .destructive) { model.removeSource(e.source) } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).help("Entfernen")
                    }
                }
                .width(28)
            }

            HStack {
                Button("OPML importieren …", action: importOPML)
                Button("OPML exportieren …", action: exportOPML)
                Button("Alle jetzt laden") { Task { await model.loadAllFeeds(force: true) } }
                if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button("Standard wiederherstellen", role: .destructive) { confirmRestore = true }
            }
        }
        .padding()
        .frame(minWidth: 600, minHeight: 480)
        .confirmationDialog("Eingebaute Quellen zurücksetzen?", isPresented: $confirmRestore) {
            Button("Zurücksetzen", role: .destructive) { model.restoreDefaultSources() }
        } message: {
            Text("Ausgeschaltete eingebaute Quellen werden wieder eingeschaltet, Abo-Quellen wieder aus und Themen-Zuordnungen zurückgesetzt. Deine eigenen Quellen bleiben.")
        }
    }

    var filtered: [SourceEntry] {
        model.sourceEntries.filter { e in
            (search.isEmpty || e.source.name.localizedCaseInsensitiveContains(search) || e.source.value.localizedCaseInsensitiveContains(search))
                && (kind == nil || e.source.kind == kind)
                && (topicFilter.isEmpty || e.topicId == topicFilter)
                && {
                    switch state {
                    case .all: true
                    case .on: e.enabled
                    case .off: !e.enabled
                    case .broken: model.fetchStatus[e.id]?.error != nil
                    }
                }()
        }
    }

    @ViewBuilder func statusText(_ e: SourceEntry) -> some View {
        if let st = model.fetchStatus[e.id] {
            if let err = st.error {
                Label(err, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.caption).lineLimit(1)
            } else if let d = st.lastLoaded {
                Text("\(st.count) · \(d.formatted(.relative(presentation: .numeric).locale(.de)))").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        } else if e.enabled {
            Text("noch nicht geladen").font(.caption).foregroundStyle(.tertiary)
        }
    }

    static func kindName(_ k: ContentSource.Kind) -> String {
        switch k { case .feed: "Feed"; case .youtube: "YouTube"; case .podcast: "Podcast" }
    }

    func importOPML() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "opml") ?? .xml, .xml]
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        let list = SourceCatalog.parseOPML(data)
        let n = model.importSources(list)
        message = "\(n) neue Quelle\(n == 1 ? "" : "n") importiert (\(list.count) in der Datei)."
    }

    func exportOPML() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "SmartAF-Quellen.opml"
        panel.allowedContentTypes = [UTType(filenameExtension: "opml") ?? .xml]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try model.exportOPML().write(to: url, atomically: true, encoding: .utf8); message = "Exportiert." } catch { message = error.localizedDescription }
    }
}

/// One field: feed URL, @handle, YouTube channel URL or a podcast name (searched via iTunes)
struct AddSourceField: View {
    @Environment(AppModel.self) private var model
    @AppStorage("sourcesTopicFilter") private var topicFilter = ""
    @State private var input = ""
    @State private var topic = "science"
    @State private var busy = false
    @State private var note: String?
    @State private var results: [PodcastDirectory.Result] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Quelle hinzufügen").font(.headline)
            HStack {
                TextField("Feed-Link, @YouTube-Kanal, Kanal-Link oder Podcast-Name", text: $input).onSubmit(add)
                Picker("Thema", selection: $topic) { ForEach(Topics.all) { Text("\($0.emoji) \($0.name)").tag($0.id) } }.fixedSize()
                Button(SourceCatalog.detect(input).map(Self.actionLabel) ?? "Hinzufügen", action: add)
                    .disabled(SourceCatalog.detect(input) == nil || busy)
                if busy { ProgressView().controlSize(.small) }
            }
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            ForEach(results) { r in
                HStack(spacing: 10) {
                    AsyncImage(url: r.artwork) { $0.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.1) }
                        .frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 5))
                    Text(r.name).lineLimit(1)
                    Text(r.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    let exists = model.sourceEntries.contains { $0.source.value == r.feedURL }
                    Button(exists ? "Schon da" : "Hinzufügen") {
                        add(.pod(r.feedURL, r.name, model.settings.preferGerman ? "de" : "en"))
                    }
                    .disabled(exists)
                }
            }
        }
        .onAppear { if !topicFilter.isEmpty { topic = topicFilter } }
    }

    static func actionLabel(_ i: SourceCatalog.Input) -> String {
        switch i {
        case .feed: "Feed hinzufügen"
        case .youtubeHandle, .youtubeChannel: "Kanal hinzufügen"
        case .search: "Podcast suchen"
        }
    }

    func add(_ s: ContentSource) {
        guard let t = Topics.byID(topic) else { return }
        model.addSource(s, to: t)
        note = "„\(s.name)“ hinzugefügt (\(t.emoji) \(t.name))."
        results = []
        input = ""
    }

    func add() {
        guard let detected = SourceCatalog.detect(input) else { return }
        note = nil
        switch detected {
        case .youtubeHandle(let h): add(.yt(h, h))
        case .youtubeChannel(let id): add(ContentSource(kind: .youtube, value: id, name: id))
        case .feed(let url):
            busy = true
            Task {
                defer { busy = false }
                guard let (data, resp) = try? await URLSession.shared.data(from: url), (resp as? HTTPURLResponse)?.statusCode == 200 else {
                    note = "Unter dieser Adresse wurde kein Feed gefunden."
                    return
                }
                let items = FeedParser.parse(data, sourceName: "", isVideo: false)
                guard !items.isEmpty else { note = "Das ist kein lesbarer RSS-/Atom-Feed (keine Einträge)."; return }
                let name = SourceCatalog.feedTitle(data) ?? url.host ?? url.absoluteString
                let isPodcast = items.contains(where: \.isPodcast)
                add(ContentSource(kind: isPodcast ? .podcast : .feed, value: url.absoluteString, name: name,
                                  language: model.settings.preferGerman ? "de" : "en"))
            }
        case .search(let term):
            busy = true
            Task {
                results = (try? await PodcastDirectory.search(term)) ?? []
                if results.isEmpty { note = "Kein Podcast mit diesem Namen gefunden." }
                busy = false
            }
        }
    }
}

/// Paid sources grouped by publisher: one switch each, login in the in-app browser, session check by cookie names only
struct SubscriptionSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var sessions: [String: Publisher.Session] = [:]
    @State private var confirmLogout: Publisher?

    var body: some View {
        let paid = model.sourceEntries.filter(\.source.paid)
        Form {
            Section {
                Text("Nur Schlagzeilen und Teaser aus den RSS-Feeds der Verlage. Lesen kannst du im SmartAF-Browser mit deinem eigenen Abo: einmal ganz normal einloggen, danach bleibst du angemeldet. SmartAF sieht und speichert keine Passwörter – hier wird nur geprüft, ob Cookies der Seite vorhanden sind.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ForEach(Publisher.all) { pub in
                let mine = paid.filter { Publisher.of($0.source) == pub }
                if !mine.isEmpty {
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pub.name).font(.headline)
                                Text("\(mine.filter(\.enabled).count) von \(mine.count) Rubriken an · \(sessionText(pub))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Einloggen") {
                                openWindow(id: "browser", value: BrowserTarget(url: pub.loginURL, title: "\(pub.name) – Login", doneID: nil))
                            }
                            Button("Abmelden") { confirmLogout = pub }.disabled((sessions[pub.domain] ?? .none) == .none)
                            Toggle("", isOn: Binding(get: { mine.contains(where: \.enabled) },
                                                     set: { on in for e in mine { model.setEnabled(e.source, on) } }))
                                .toggleStyle(.switch).labelsHidden()
                        }
                        DisclosureGroup("Rubriken") {
                            ForEach(mine) { e in
                                Toggle(e.source.name, isOn: Binding(get: { e.enabled }, set: { model.setEnabled(e.source, $0) }))
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(maxWidth: 720)
        .task {
            // re-check regularly while this page is open (a login in the browser window sets cookies any time)
            while !Task.isCancelled {
                await refreshSessions()
                try? await Task.sleep(for: .seconds(4))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in
            Task { try? await Task.sleep(for: .seconds(1)); await refreshSessions() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in Task { await refreshSessions() } }
        .confirmationDialog("Bei \(confirmLogout?.name ?? "") abmelden?", isPresented: Binding(get: { confirmLogout != nil }, set: { if !$0 { confirmLogout = nil } })) {
            Button("Abmelden und Website-Daten löschen", role: .destructive) {
                if let p = confirmLogout { Task { await logout(p) } }
            }
        } message: {
            Text("Löscht die Cookies und Website-Daten von \(confirmLogout?.domain ?? "") im SmartAF-Browser.")
        }
    }

    func sessionText(_ p: Publisher) -> String {
        switch sessions[p.domain] ?? .none {
        case .none: "nicht angemeldet"
        case .loggedIn: "angemeldet ✓"
        case .cookies(let n): "\(n) Cookies vorhanden (Anmeldung nicht sicher erkennbar)"
        }
    }

    /// Keeps WebKit's network process (and with it the persistent cookie store) running; without a web view the
    /// cookie store can answer "no cookies" although the login cookies are on disk.
    @MainActor static let keepAlive: WKWebView = {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .default()
        let w = WKWebView(frame: .zero, configuration: c)
        w.loadHTMLString("<html></html>", baseURL: nil)
        return w
    }()

    @MainActor
    func refreshSessions() async {
        _ = Self.keepAlive
        var cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        if cookies.isEmpty {
            try? await Task.sleep(for: .seconds(1.5))
            cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        }
        let pairs = cookies.map { (name: $0.name, domain: $0.domain) }
        var m: [String: Publisher.Session] = [:]
        for p in Publisher.all { m[p.domain] = p.session(cookies: pairs) }
        sessions = m
    }

    @MainActor
    func logout(_ p: Publisher) async {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        let mine = records.filter { p.owns(cookieDomain: $0.displayName) }
        await store.removeData(ofTypes: types, for: mine)
        confirmLogout = nil
        await refreshSessions()
    }
}
