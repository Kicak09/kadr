import Foundation
import SoundAnalysis

/// Tells a recording with somebody speaking from the sound of a place. Uses the sound classifier of iPadOS, offline.
actor SpeechPresence {
    static let shared = SpeechPresence()
    /// An edit does not start the same analysis again.
    private var known: [URL: Task<Bool?, Never>] = [:]

    /// - Returns: `nil` when the classifier cannot be used; then nobody knows
    func isSpoken(_ url: URL) async -> Bool? {
        if let task = known[url] { return await task.value }
        let task = Task.detached(priority: .utility) { Self.analyse(url) }
        known[url] = task
        return await task.value
    }

    private static func analyse(_ url: URL) -> Bool? {
        guard let analyzer = try? SNAudioFileAnalyzer(url: url), let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) else { return nil }
        let listener = Listener(analyzer)
        guard (try? analyzer.add(request, withObserver: listener)) != nil else { return nil }
        analyzer.analyze()
        // In a short recording one window with a voice is all there can be.
        return listener.windows == 0 ? nil : listener.spoken >= (listener.windows <= 4 ? 1 : Listener.enough)
    }

    /// Used by one analysis only, which calls it in order.
    private final class Listener: NSObject, SNResultsObserving {
        /// Windows of about three seconds
        static let enough = 2
        private(set) var windows = 0
        private(set) var spoken = 0
        private weak var analyzer: SNAudioFileAnalyzer?

        init(_ analyzer: SNAudioFileAnalyzer) { self.analyzer = analyzer }

        func request(_ request: any SNRequest, didProduce result: any SNResult) {
            guard let result = result as? SNClassificationResult else { return }
            windows += 1
            // Singing goes through the voice chain as well.
            let voices = ["speech", "narration", "singing"].compactMap { result.classification(forIdentifier: $0)?.confidence }
            if voices.max() ?? 0 > 0.5 { spoken += 1 }
            if spoken >= Self.enough { analyzer?.cancelAnalysis() }
        }
    }
}
