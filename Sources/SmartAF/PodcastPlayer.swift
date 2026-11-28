import Foundation
import AVFoundation
import Observation
import SwiftUI
import SmartAFCore

/// Plays podcast episodes (the feed's audio file) inside the app.
@MainActor
@Observable
final class PodcastPlayer {
    private(set) var episode: FeedItem?
    private(set) var isPlaying = false
    private(set) var position: Double = 0
    private(set) var length: Double = 0
    /// From the episode description or the feed's chapters file
    private(set) var chapters: [Chapter] = []
    private var player: AVPlayer?
    private var observer: Any?

    func play(_ item: FeedItem) {
        guard let s = item.audioURL, let url = URL(string: s) else { return }
        if episode?.id == item.id, let player { player.play(); isPlaying = true; return }
        stop()
        let p = AVPlayer(url: url)
        observer = p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 1), queue: .main) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.position = t.seconds
                if let d = self.player?.currentItem?.duration.seconds, d.isFinite { self.length = d }
            }
        }
        player = p
        episode = item
        length = Double(item.duration ?? 0)
        chapters = item.chapters ?? []
        if let s = item.chaptersURL, let url = URL(string: s) {
            Task {
                if let (data, _) = try? await URLSession.shared.data(from: url) {
                    let list = PodcastChapters.parse(data)
                    if !list.isEmpty, self.episode?.id == item.id { self.chapters = list }
                }
            }
        }
        p.play()
        p.rate = rate
        isPlaying = true
    }

    func toggle() {
        guard let player else { return }
        if isPlaying { player.pause() } else { player.play(); player.rate = rate }
        isPlaying.toggle()
    }

    /// Playback speed (0.8 … 2×)
    var rate: Float = 1 {
        didSet { if isPlaying { player?.rate = rate } }
    }

    func skip(_ seconds: Double) {
        guard let player else { return }
        let target = max(0, player.currentTime().seconds + seconds)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 1))
        position = target
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 1))
        position = seconds
        if !isPlaying { player.play(); isPlaying = true }
    }

    func stop() {
        if let observer { player?.removeTimeObserver(observer) }
        observer = nil
        player?.pause()
        player = nil
        episode = nil
        isPlaying = false
        position = 0
    }

    static func clock(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "–:–" }
        let t = Int(s)
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }
}

/// Bar at the bottom while an episode plays: play/pause, ±15 s, stop
struct MiniPlayer: View {
    @Environment(AppModel.self) private var model
    @State private var request: HighlightRequest?

    var body: some View {
        let player = model.player
        if let ep = player.episode {
            HStack(spacing: 12) {
                if let img = ep.imageURL, let url = URL(string: img) {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.1) }
                        .frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 6))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(ep.title).font(.callout.bold()).lineLimit(1)
                    Text("\(ep.sourceName) · \(PodcastPlayer.clock(player.position)) / \(PodcastPlayer.clock(player.length))")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                if !player.chapters.isEmpty {
                    Menu {
                        ForEach(player.chapters, id: \.self) { ch in
                            Button("\(PodcastPlayer.clock(Double(ch.seconds)))  \(ch.title)") { player.seek(to: Double(ch.seconds)) }
                        }
                    } label: { Image(systemName: "list.bullet") }
                    .menuStyle(.borderlessButton).fixedSize().help("Kapitel")
                }
                Button {
                    request = HighlightRequest(itemId: ep.id, itemTitle: ep.title, source: ep.sourceName, url: ep.link,
                                               format: .podcast, quote: "", timestamp: player.position)
                } label: { Image(systemName: "highlighter") }.help("Diese Stelle mit eigener Notiz merken")
                Button { player.skip(-15) } label: { Image(systemName: "gobackward.15") }.help("15 Sekunden zurück")
                Button { player.toggle() } label: { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill") }
                    .keyboardShortcut(.space, modifiers: [.option])
                Button { player.skip(15) } label: { Image(systemName: "goforward.15") }.help("15 Sekunden vor")
                Button { player.stop() } label: { Image(systemName: "xmark") }.help("Beenden")
            }
            .buttonStyle(.borderless)
            .font(.title3)
            .highlightSheet($request)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(.bar)
        }
    }
}
