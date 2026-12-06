import SwiftUI

/// Wählt die passende Ansicht: Lesemodus, PDF, Video oder Podcast.
struct ReaderPage: View {
    let target: ReaderTarget

    var body: some View {
        content.onAppear { if target.kind != .feed { History.shared.opened(target.url, kind: target.kind, source: target.source) } }
    }

    @ViewBuilder private var content: some View {
        switch target.kind {
        case .article: ArticleReaderView(target: target).id(target.id)
        case .pdf: PDFReaderView(target: target).id(target.id)
        case .video: VideoReaderView(target: target).id(target.id)
        case .audio: AudioReaderView(target: target).id(target.id)
        case .feed: PodcastFeedView(target: target).id(target.id)
        }
    }

    init(target: ReaderTarget) {
        self.target = target
    }
}
