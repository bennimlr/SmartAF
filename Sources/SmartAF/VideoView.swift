import SwiftUI
import WebKit
import Observation
import SmartAFCore

struct VideoTarget: Codable, Hashable {
    var link: String
    var title: String
    var chapters: [Chapter]
    /// Start here (seconds), e.g. when jumping back to a highlight
    var start: Double? = nil
}

/// Embedded YouTube player (youtube-nocookie) and the video's own captions as a transcript.
/// The transcript is the caption track the player itself loads; if a video has none, there is none.
@MainActor
@Observable
final class VideoController: NSObject, WKScriptMessageHandler {
    let webView: WKWebView
    var transcript: [TranscriptLine] = []
    var time: Double = 0
    var duration: Double = 0
    var paused = true
    var onCaptions: (([TranscriptLine], String) -> Void)?
    /// Caption tracks the video has (nil = not known yet, [] = none)
    var tracks: [(code: String, name: String, auto: Bool)]?
    var trackLang = ""

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = true
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        config.userContentController.add(WeakMessageHandler(self), name: "smartafVideo")
    }

    /// Choose another caption track (language picker)
    func selectTrack(_ code: String) {
        trackLang = code
        transcript = []
        webView.evaluateJavaScript("document.getElementById('p').contentWindow.postMessage({smartafTrack:'\(code)'},'*')")
    }

    func load(videoID: String, lang: String, start: Double? = nil) {
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        ucc.addUserScript(WKUserScript(source: Scripts.videoHook(lang: lang), injectionTime: .atDocumentStart, forMainFrameOnly: false))
        let startParam = start.map { "&start=\(Int($0))" } ?? ""
        let src = "https://www.youtube-nocookie.com/embed/\(videoID)?cc_lang_pref=\(lang)&hl=\(lang)&rel=0&playsinline=1\(startParam)"
        let html = """
        <!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style></head>
        <body><iframe id="p" src="\(src)" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe>
        <script>function smartafSeek(t){document.getElementById('p').contentWindow.postMessage({smartafSeek:t},'*');}</script></body></html>
        """
        webView.loadHTMLString(html, baseURL: URL(string: "https://smartaf.local/"))
    }

    func seek(_ seconds: Double) {
        webView.evaluateJavaScript("smartafSeek(\(seconds))")
        time = seconds
    }

    nonisolated func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        let t = (body["t"] as? NSNumber)?.doubleValue
        let paused = body["paused"] as? Bool
        let d = (body["d"] as? NSNumber)?.doubleValue
        let captions = body["body"] as? String
        let capLang = body["lang"] as? String ?? ""
        let list = (body["list"] as? [[String: Any]])?.map { (code: $0["code"] as? String ?? "", name: $0["name"] as? String ?? "", auto: $0["auto"] as? Bool ?? false) }
        MainActor.assumeIsolated {
            switch type {
            case "time":
                if let t { self.time = t }
                if let paused { self.paused = paused }
                if let d, d.isFinite, d > 0 { self.duration = d }
            case "captions":
                guard let captions, self.transcript.isEmpty || (!capLang.isEmpty && capLang != self.trackLang) else { return }
                let lines = Transcript.parse(Data(captions.utf8))
                if !lines.isEmpty {
                    self.transcript = lines
                    if !capLang.isEmpty { self.trackLang = capLang }
                    self.onCaptions?(lines, self.trackLang)
                }
            case "tracks":
                self.tracks = list ?? []
            default: break
            }
        }
    }

}

struct VideoView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    let target: VideoTarget
    @State private var video = VideoController()
    @State private var query = ""
    @State private var request: HighlightRequest?

    var body: some View {
        let id = target.link
        HSplitView {
            VStack(alignment: .leading, spacing: 0) {
                WebViewRepresentable(webView: video.webView)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(minWidth: 480)
                if !target.chapters.isEmpty {
                    List(target.chapters, id: \.self) { ch in
                        Button { video.seek(Double(ch.seconds)) } label: {
                            HStack {
                                Text(Transcript.clock(Double(ch.seconds))).monospacedDigit().foregroundStyle(.secondary)
                                Text(ch.title)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(minHeight: 120)
                } else {
                    Spacer(minLength: 0)
                }
            }
            .frame(minWidth: 480)

            TranscriptPanel(video: video, query: $query, marked: Set(model.highlights(for: id).compactMap(\.timestamp)),
                            onMark: { line in
                                request = HighlightRequest(itemId: id, itemTitle: target.title, source: "YouTube", url: target.link,
                                                           format: .video, quote: line?.text ?? "", timestamp: line?.start ?? video.time)
                            })
                .frame(minWidth: 300, idealWidth: 380)
        }
        .frame(minWidth: 860, minHeight: 520)
        .navigationTitle(target.title)
        .highlightSheet($request)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    request = HighlightRequest(itemId: id, itemTitle: target.title, source: "YouTube", url: target.link,
                                               format: .video, quote: "", timestamp: video.time)
                } label: { Label("Stelle markieren", systemImage: "highlighter") }
                .help("Diese Stelle (\(Transcript.clock(video.time))) mit eigener Notiz merken")
                Button { if let u = URL(string: target.link) { openURL(u) } } label: { Label("Auf YouTube öffnen", systemImage: "arrow.up.right.square") }
                let done = model.isDone(id)
                Button { model.markDone(id) } label: {
                    Label(done ? "Gelernt" : "Gelernt ✓", systemImage: done ? "checkmark.circle.fill" : "checkmark.circle")
                }
                .disabled(done)
            }
        }
        .onAppear {
            if let cached = TextCache.loadTranscript(id) { video.transcript = cached }
            video.onCaptions = { lines, _ in
                TextCache.saveTranscript(lines, id: id)
                model.saveText(lines.map(\.text).joined(separator: " "), for: id)
            }
            if let vid = Transcript.youtubeID(target.link) { video.load(videoID: vid, lang: model.settings.preferGerman ? "de" : "en", start: target.start) }
        }
        .onChange(of: Int(video.time) / 5) {
            // remember where you are (seconds), so "In Arbeit" can continue later
            if video.time > 5 { model.setProgress(id, video.time) }
        }
    }
}

struct TranscriptPanel: View {
    let video: VideoController
    @Binding var query: String
    var marked: Set<Double> = []
    var onMark: (TranscriptLine?) -> Void = { _ in }

    var body: some View {
        let lines = Transcript.search(video.transcript, query)
        let current = Transcript.current(video.transcript, at: video.time)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Transkript").font(.headline)
                Spacer()
                TextField("Suchen", text: $query).textFieldStyle(.roundedBorder).frame(maxWidth: 180)
            }
            if video.transcript.isEmpty {
                Text("Das Transkript erscheint, sobald das Video läuft – wenn der Kanal Untertitel anbietet.")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    List(lines) { line in
                        let isCurrent = current.map { video.transcript[$0].id == line.id } ?? false
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Button { video.seek(line.start) } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(Transcript.clock(line.start)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    Text(line.text).foregroundStyle(isCurrent ? Color.accentColor : .primary)
                                        .background(marked.contains(line.start) ? Color.yellow.opacity(0.3) : .clear)
                                }
                            }
                            .buttonStyle(.plain)
                            Spacer(minLength: 0)
                            Button { onMark(line) } label: { Image(systemName: "highlighter") }
                                .buttonStyle(.borderless).help("Diese Zeile markieren")
                        }
                        .id(line.id)
                    }
                    .onChange(of: current) {
                        guard query.isEmpty, let c = current, !video.paused else { return }
                        withAnimation { proxy.scrollTo(video.transcript[c].id, anchor: .center) }
                    }
                }
            }
        }
        .padding(12)
    }
}
