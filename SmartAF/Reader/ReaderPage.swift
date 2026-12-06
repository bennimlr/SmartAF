import SwiftUI

/// Wählt die passende Ansicht: Lesemodus, PDF, Video oder Podcast.
struct ReaderPage: View {
    let target: ReaderTarget

    var body: some View {
        switch target.kind {
        case .article: ArticleReaderView(target: target).id(target.id)
        case .pdf: PDFReaderView(target: target).id(target.id)
        case .video: VideoReaderView(target: target).id(target.id)
        case .audio: AudioReaderView(target: target).id(target.id)
        case .feed: PodcastFeedView(target: target).id(target.id)
        }
    }
}
