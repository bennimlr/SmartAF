import SwiftUI
import AVFoundation
import Observation
import Speech
import SwiftData

/// Podcast-Folge in der App: Wiedergabe plus Transkript.
/// Reihenfolge: Transkript, das der Podcast mitliefert. Sonst auf Wunsch eine automatische Abschrift
/// mit Apples Spracherkennung auf diesem Mac (klar gekennzeichnet, schreibt nur ab, erfindet nichts).
@MainActor @Observable
final class AudioController {
    let player: AVPlayer
    var time: Double = 0
    var duration: Double = 0
    var playing = false
    var transcript: [TranscriptLine] = []
    var transcriptLabel: String?
    var transcribing = false
    var transcribeError: String?
    private var observer: Any?
    let url: URL

    init(url: URL) {
        self.url = url
        player = AVPlayer(url: url)
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.time = t.seconds
                if let d = self.player.currentItem?.duration.seconds, d.isFinite { self.duration = d }
                self.playing = self.player.timeControlStatus == .playing
            }
        }
    }

    func toggle() { playing ? player.pause() : player.play(); playing.toggle() }
    func seek(_ s: Double) { player.seek(to: CMTime(seconds: max(0, s), preferredTimescale: 600)); time = s; if !playing { toggle() } }
    func skip(_ d: Double) { seek(time + d) }
    func stop() { player.pause(); if let observer { player.removeTimeObserver(observer) }; observer = nil }

    func loadTranscript(from url: URL?) async {
        guard let url, let (data, _) = try? await URLSession.shared.data(from: url) else { return }
        let lines = Transcript.parse(data)
        if !lines.isEmpty { transcript = lines; transcriptLabel = "Transkript des Podcasts" }
    }

    var canTranscribe: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }

    func transcribe(locale: Locale = Locale(identifier: "de-DE")) async {
        guard #available(macOS 26.0, *) else { return }
        transcribing = true
        transcribeError = nil
        defer { transcribing = false }
        do {
            let (tmp, _) = try await URLSession.shared.download(from: url)
            let file = tmp.deletingPathExtension().appendingPathExtension(url.pathExtension.isEmpty ? "mp3" : url.pathExtension)
            try? FileManager.default.removeItem(at: file)
            try FileManager.default.moveItem(at: tmp, to: file)
            let lines = try await SpeechTranscription.transcribe(file: file, locale: locale)
            transcript = Transcript.merged(lines)
            transcriptLabel = "Automatische Abschrift (Apple-Spracherkennung auf diesem Mac)"
        } catch {
            transcribeError = "Abschrift nicht möglich: \(error.localizedDescription)"
        }
    }
}

@available(macOS 26.0, *)
enum SpeechTranscription {
    struct Unsupported: LocalizedError { var errorDescription: String? { "Diese Sprache wird nicht unterstützt." } }

    static func transcribe(file: URL, locale: Locale) async throws -> [TranscriptLine] {
        guard let loc = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else { throw Unsupported() }
        let transcriber = SpeechTranscriber(locale: loc, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let audio = try AVAudioFile(forReading: file)
        let collect = Task { () throws -> [TranscriptLine] in
            var out: [TranscriptLine] = []
            for try await r in transcriber.results {
                let text = String(r.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { out.append(TranscriptLine(start: r.range.start.seconds, text: text)) }
            }
            return out
        }
        if let last = try await analyzer.analyzeSequence(from: audio) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collect.value
    }
}

/// Legt den Player genau einmal an (siehe ArticleReaderView)
struct AudioReaderView: View {
    let target: ReaderTarget
    @State private var audio: AudioController?

    var body: some View {
        Group {
            if let audio { AudioReaderContent(target: target, audio: audio) } else { Theme.bg }
        }
        .onAppear { if audio == nil { audio = AudioController(url: target.url) } }
    }
}

struct AudioReaderContent: View {
    let target: ReaderTarget
    let audio: AudioController
    @Environment(\.modelContext) private var context
    @Query private var highlights: [Highlight]

    init(target: ReaderTarget, audio: AudioController) {
        self.target = target
        self.audio = audio
        let s = target.url.absoluteString
        _highlights = Query(filter: #Predicate<Highlight> { $0.url == s })
    }

    var body: some View {
        VStack(spacing: 0) {
            ReaderToolbar(target: target) { EmptyView() }
            VStack(spacing: 12) {
                HStack(spacing: 18) {
                    Button { audio.skip(-15) } label: { Image(systemName: "gobackward.15") }
                    Button { audio.toggle() } label: { Image(systemName: audio.playing ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 40)) }
                        .keyboardShortcut(.space, modifiers: [])
                    Button { audio.skip(30) } label: { Image(systemName: "goforward.30") }
                }
                .buttonStyle(.plain).font(.system(size: 20)).foregroundStyle(Theme.accent)
                HStack(spacing: 10) {
                    Text(Transcript.clock(audio.time)).font(Theme.mono(11)).foregroundStyle(Theme.mute)
                    Slider(value: Binding(get: { audio.time }, set: { audio.seek($0) }), in: 0...max(audio.duration, 1))
                    Text(Transcript.clock(audio.duration)).font(Theme.mono(11)).foregroundStyle(Theme.mute)
                }
                .frame(maxWidth: 620)
            }
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
            .background(Theme.bar)
            Divider().overlay(Theme.line)

            if audio.transcript.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(target.title.isEmpty ? (target.url.lastPathComponent) : target.title).font(Theme.serif(24, weight: .bold))
                    if audio.transcribing {
                        HStack { ProgressView().controlSize(.small); Text("Abschrift läuft auf diesem Mac … das kann einige Minuten dauern.").font(Theme.sans(13)) }
                    } else if audio.canTranscribe {
                        Text("Dieser Podcast liefert kein Transkript mit.").font(Theme.sans(13)).foregroundStyle(Theme.mute)
                        Button("Automatische Abschrift erstellen") { UsageLog.shared.action("Podcast: Abschrift erstellen"); Task { await audio.transcribe() } }
                        Text("Apples Spracherkennung schreibt das Gesprochene auf diesem Mac ab. Es wird nichts hinzugefügt oder umformuliert.")
                            .font(Theme.sans(11.5)).foregroundStyle(Theme.faint)
                    } else {
                        Text("Dieser Podcast liefert kein Transkript mit. Automatische Abschrift braucht macOS 26.").font(Theme.sans(13)).foregroundStyle(Theme.mute)
                    }
                    if let e = audio.transcribeError { Text(e).font(Theme.sans(12)).foregroundStyle(.red) }
                    Spacer()
                }
                .frame(maxWidth: Theme.readingWidth + 120, alignment: .leading)
                .padding(28)
                .frame(maxWidth: .infinity)
            } else {
                TranscriptList(lines: audio.transcript, time: audio.time, title: target.title.isEmpty ? target.url.lastPathComponent : target.title,
                               emptyText: "", label: audio.transcriptLabel, marked: Set(highlights.compactMap(\.timestamp)),
                               onMark: { line in Library(context: context).highlight(target, quote: line.text, timestamp: line.start) }) { audio.seek($0) }
            }
        }
        .task { await audio.loadTranscript(from: target.transcriptURL) }
        .onAppear {
            // Dort weitermachen, wo du aufgehört hast
            if let e = History.shared.entry(target.url), !e.done, let pos = e.position, pos > 10 {
                audio.player.seek(to: CMTime(seconds: pos - 3, preferredTimescale: 600)); audio.time = pos - 3
            }
        }
        .onChange(of: Int(audio.time)) { _, t in
            if audio.duration > 0, t > 0 { History.shared.progress(target.url, kind: .audio, fraction: audio.time / audio.duration, position: audio.time) }
        }
        .onDisappear { audio.stop() }
    }
}
