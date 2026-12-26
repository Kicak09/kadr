import Foundation
import SoundAnalysis

/// Tells a recording with somebody speaking from the sound of a place. Uses the sound classifier of iPadOS, offline.
enum SpeechPresence {
    /// - Returns: `nil` when the classifier cannot be used; then nobody knows
    static func isSpoken(_ url: URL) async -> Bool? {
        await Task.detached(priority: .utility) { () -> Bool? in
            guard let analyzer = try? SNAudioFileAnalyzer(url: url), let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) else { return nil }
            let listener = Listener(analyzer)
            guard (try? analyzer.add(request, withObserver: listener)) != nil else { return nil }
            analyzer.analyze()
            return listener.windows == 0 ? nil : listener.spoken >= Listener.enough
        }.value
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
