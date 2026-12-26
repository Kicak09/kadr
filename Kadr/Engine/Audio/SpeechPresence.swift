import Foundation
import SoundAnalysis

/// Tells a recording with somebody speaking from the sound of a place. Uses the sound classifier of iPadOS, offline.
actor SpeechPresence {
    static let shared = SpeechPresence()
    /// An edit does not start the same analysis again.
    private var known: [URL: Task<Bool?, Never>] = [:]

    /// - Returns: `nil` when the classifier cannot be used; then nobody knows
    /// - Parameter duration: length of the recording; a passer-by does not make a voice, a quarter of a minute of comments in a long one does
    func isSpoken(_ url: URL, duration: Double) async -> Bool? {
        if let task = known[url] { return await task.value }
        let task = Task.detached(priority: .utility) { Self.analyse(url, duration) }
        known[url] = task
        return await task.value
    }

    private static func analyse(_ url: URL, _ duration: Double) -> Bool? {
        guard let analyzer = try? SNAudioFileAnalyzer(url: url), let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) else { return nil }
        // The windows last three seconds and overlap by half.
        let listener = Listener(analyzer, enough: min(max(2, Int((duration / 1.5 * 0.15).rounded(.up))), 10))
        guard (try? analyzer.add(request, withObserver: listener)) != nil else { return nil }
        analyzer.analyze()
        // In a short recording one window with a voice is all there can be.
        return listener.windows == 0 ? nil : listener.spoken >= (listener.windows <= 4 ? 1 : listener.enough)
    }

    /// Used by one analysis only, which calls it in order.
    private final class Listener: NSObject, SNResultsObserving {
        /// Windows with a voice after which nothing else can come out
        let enough: Int
        private(set) var windows = 0
        private(set) var spoken = 0
        private weak var analyzer: SNAudioFileAnalyzer?

        init(_ analyzer: SNAudioFileAnalyzer, enough: Int) { (self.analyzer, self.enough) = (analyzer, enough) }

        func request(_ request: any SNRequest, didProduce result: any SNResult) {
            guard let result = result as? SNClassificationResult else { return }
            windows += 1
            // Singing goes through the voice chain as well.
            let voices = ["speech", "narration", "singing"].compactMap { result.classification(forIdentifier: $0)?.confidence }
            if voices.max() ?? 0 > 0.5 { spoken += 1 }
            if spoken >= enough { analyzer?.cancelAnalysis() }
        }
    }
}
