import SwiftUI
import SmartAFCore

/// Video workspace in the centre column: pinned player, scrub bar with highlight ticks, transcript search that dims
/// non-matching lines, 90-second clip chips around hits, line actions (Highlight | Notiz | Begriff | Gegenargument).
struct VideoPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let target: OpenTarget
    @State private var video = VideoController()
    @State private var query = ""
    @State private var hitIndex = 0
    @State private var request: HighlightRequest?
    @State private var termDraft: GlossaryDraft?
    @State private var hover: String?

    var item: LearnItem { target.item }

    var body: some View {
        let lines = video.transcript
        let hits = query.isEmpty ? [] : Transcript.search(lines, query)
        let hitIDs = Set(hits.map(\.id))
        let current = Transcript.current(lines, at: video.time)
        VStack(alignment: .leading, spacing: 0) {
            WebViewRepresentable(webView: video.webView)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(maxWidth: 760, maxHeight: 400)
                .frame(maxWidth: .infinity)
                .background(.black)
            ScrubBar(time: video.time, duration: video.duration, ticks: model.highlights(for: item.id).compactMap(\.timestamp)) { video.seek($0) }
                .frame(height: 14)
                .padding(.horizontal, 32).padding(.top, 8)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Button { model.closeOpen() } label: { Text("← Zurück").font(Theme.sans(12)) }.buttonStyle(.plain).foregroundStyle(Theme.mute)
                    Text(item.source).font(Theme.sans(12)).foregroundStyle(Theme.mute)
                    TrustBadge(item: item)
                    Spacer()
                    Button { if let u = URL(string: item.url) { openURL(u) } } label: { Text("Auf YouTube öffnen").font(Theme.sans(12)) }
                        .buttonStyle(.plain).foregroundStyle(Theme.mute)
                }
                Text(item.title).font(Theme.serif(22, weight: .semibold))

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.accent)
                    TextField("Im Transkript suchen", text: $query).textFieldStyle(.plain)
                        .onSubmit { jump(hits, by: 1) }
                    if !query.isEmpty { Text("\(hits.count) Treffer · ↑↓").font(Theme.mono(11)).foregroundStyle(Theme.mute) }
                    if let tracks = video.tracks, tracks.count > 1 {
                        Menu {
                            ForEach(tracks, id: \.code) { t in
                                Button(t.name + (t.auto ? " (automatisch)" : "")) {
                                    if let cached = TextCache.loadTranscript(item.id + "#" + t.code) { video.trackLang = t.code; video.transcript = cached }
                                    else { video.selectTrack(t.code) }
                                }
                            }
                        } label: { Text(video.trackLang.isEmpty ? "Sprache" : video.trackLang.uppercased()).font(Theme.mono(11)) }
                        .menuStyle(.borderlessButton).fixedSize().help("Sprache des Transkripts")
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(query.isEmpty ? Theme.line : Theme.accent))
                .onKeyPress(.downArrow) { jump(hits, by: 1); return .handled }
                .onKeyPress(.upArrow) { jump(hits, by: -1); return .handled }

                if !hits.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Self.clips(hits, duration: video.duration).prefix(6), id: \.0) { start, end in
                                Button { video.seek(start) } label: {
                                    Text("▶ 90-Sek-Clip \(Transcript.clock(start))–\(Transcript.clock(end))").font(Theme.sans(11.5))
                                        .padding(.horizontal, 8).padding(.vertical, 3).background(Theme.accentSoft, in: Capsule())
                                        .foregroundStyle(Theme.accent)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 32).padding(.top, 12).padding(.bottom, 8)
            .frame(maxWidth: 760 + 64, alignment: .leading).frame(maxWidth: .infinity)

            if lines.isEmpty {
                Text(video.tracks?.isEmpty == true ? "Keine Untertitel für dieses Video." : "Transkript wird geladen …")
                    .font(Theme.serif(14)).foregroundStyle(Theme.mute).padding(.horizontal, 32)
                    .frame(maxWidth: 760 + 64, alignment: .leading).frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(lines) { line in
                                row(line, isCurrent: current.map { lines[$0].id == line.id } ?? false,
                                    dim: !query.isEmpty && !hitIDs.contains(line.id), hit: hitIDs.contains(line.id))
                                    .id(line.id)
                            }
                            EndOfItem(item: item, paragraphs: target.feed.map { [$0.summary] } ?? [], chapters: target.chapters).padding(.top, 20)
                        }
                        .padding(.horizontal, 32).padding(.bottom, 24)
                        .frame(maxWidth: 760 + 64, alignment: .leading).frame(maxWidth: .infinity)
                    }
                    .onChange(of: current) {
                        guard query.isEmpty, let c = current, !video.paused else { return }
                        withAnimation(Motion.fade) { proxy.scrollTo(lines[c].id, anchor: .center) }
                    }
                    .onChange(of: hitIndex) { if hits.indices.contains(hitIndex) { proxy.scrollTo(hits[hitIndex].id, anchor: .center) } }
                }
            }
        }
        .highlightSheet($request)
        .sheet(item: $termDraft) { GlossarySheet(draft: $0) }
        .onAppear {
            model.selected = item
            if let f = target.feed { model.selectedFeed = f }
            let id = item.id
            if let cached = TextCache.loadTranscript(id) { video.transcript = cached }
            video.onCaptions = { lines, lang in
                TextCache.saveTranscript(lines, id: id)
                if !lang.isEmpty { TextCache.saveTranscript(lines, id: id + "#" + lang) }
                model.saveText(lines.map(\.text).joined(separator: " "), for: id)
            }
            if let vid = Transcript.youtubeID(item.url) {
                video.load(videoID: vid, lang: model.settings.preferGerman ? "de" : "en", start: target.start ?? (item.progress > 5 ? item.progress : nil))
            }
        }
        .onChange(of: Int(video.time) / 5) { if video.time > 5 { model.setProgress(item.id, video.time) } }
        .onChange(of: model.seekRequest) { if let t = model.seekRequest { video.seek(t); model.seekRequest = nil } }
    }

    @ViewBuilder func row(_ line: TranscriptLine, isCurrent: Bool, dim: Bool, hit: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(Transcript.clock(line.start)).font(Theme.mono(11)).foregroundStyle(Theme.faint).frame(width: 44, alignment: .trailing)
            Text(line.text).font(Theme.serif(15.5))
                .underline(hit, color: Theme.accent)
                .background(model.highlights(for: item.id).contains { $0.timestamp == line.start } ? Theme.amberSoft : .clear)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(isCurrent ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 6))
        .opacity(dim ? 0.3 : 1)
        .contentShape(Rectangle())
        .onTapGesture { video.seek(line.start) }
        .onHover { hover = $0 ? line.id : (hover == line.id ? nil : hover) }
        .overlay(alignment: .topTrailing) {
            if hover == line.id {
                SelectionBar { handle($0, line) }.scaleEffect(0.9).offset(y: -18)
            }
        }
    }

    func handle(_ a: SelectionAction, _ line: TranscriptLine) {
        switch a {
        case .highlight, .note:
            request = HighlightRequest(itemId: item.id, itemTitle: item.title, source: item.source, url: item.url,
                                       format: .video, quote: line.text, timestamp: line.start)
        case .glossary:
            termDraft = GlossaryDraft(term: "", context: line.text, sourceTitle: item.title,
                                      sourceURL: Highlights.link(url: item.url, quote: "", timestamp: line.start, format: .video))
        case .counter:
            model.contrastQuery = line.text
            model.openContrast()
        }
    }

    func jump(_ hits: [TranscriptLine], by step: Int) {
        guard !hits.isEmpty else { return }
        hitIndex = (hitIndex + step + hits.count) % hits.count
        video.seek(hits[hitIndex].start)
    }

    /// 90-second windows around hits (overlapping ones merged)
    static func clips(_ hits: [TranscriptLine], duration: Double) -> [(Double, Double)] {
        var out: [(Double, Double)] = []
        for h in hits.sorted(by: { $0.start < $1.start }) {
            let s = max(0, h.start - 30), e = duration > 0 ? min(duration, s + 90) : s + 90
            if let last = out.last, s < last.1 { continue }
            out.append((s, e))
        }
        return out
    }
}

/// Thin progress bar with amber ticks for your highlights; click to seek
struct ScrubBar: View {
    let time: Double
    let duration: Double
    let ticks: [Double]
    let onSeek: (Double) -> Void

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line).frame(height: 4)
                Capsule().fill(Theme.fg).frame(width: duration > 0 ? g.size.width * min(1, time / duration) : 0, height: 4)
                ForEach(ticks.filter { duration > 0 && $0 <= duration }, id: \.self) { t in
                    Rectangle().fill(Theme.amber).frame(width: 2, height: 12).offset(x: g.size.width * t / duration - 1)
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { p in if duration > 0 { onSeek(duration * Double(p.x / g.size.width)) } }
        }
    }
}
