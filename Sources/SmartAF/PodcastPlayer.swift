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
        p.play()
        isPlaying = true
    }

    func toggle() {
        guard let player else { return }
        if isPlaying { player.pause() } else { player.play() }
        isPlaying.toggle()
    }

    func skip(_ seconds: Double) {
        guard let player else { return }
        let target = max(0, player.currentTime().seconds + seconds)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 1))
        position = target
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
                Button { player.skip(-15) } label: { Image(systemName: "gobackward.15") }.help("15 Sekunden zurück")
                Button { player.toggle() } label: { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill") }
                    .keyboardShortcut(.space, modifiers: [.option])
                Button { player.skip(15) } label: { Image(systemName: "goforward.15") }.help("15 Sekunden vor")
                Button { player.stop() } label: { Image(systemName: "xmark") }.help("Beenden")
            }
            .buttonStyle(.borderless)
            .font(.title3)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(.bar)
        }
    }
}
