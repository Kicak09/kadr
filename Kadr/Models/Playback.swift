import Foundation

/// How fast the preview runs. Exports and spoken commentaries always run as filmed.
enum PlaybackTempo: Double, CaseIterable, Sendable {
    case normal = 1, faster = 1.5, fastest = 2

    /// What the next tap on the button gives; after the fastest one the normal one follows.
    var next: PlaybackTempo { self == .fastest ? .normal : raised }

    var raised: PlaybackTempo { self == .normal ? .faster : .fastest }

    var name: String {
        switch self {
        case .normal: "1×"
        case .faster: "1,5×"
        case .fastest: "2×"
        }
    }

    private static let key = "preview.tempo"
    static var remembered: PlaybackTempo {
        get { PlaybackTempo(rawValue: UserDefaults.standard.double(forKey: key)) ?? .normal }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
}

/// While the player is looking for one picture only the newest wish is kept, so scrubbing stays fluid.
struct SeekQueue: Equatable, Sendable {
    struct Target: Equatable, Sendable {
        var time: Double
        /// Seconds by which the picture may miss the moment; 0 = exactly this one
        var tolerance = 0.0
    }

    private(set) var running: Target?
    private var waiting: Target?
    /// Answers of an earlier film are not meant for this one.
    private(set) var round = 0

    /// - Returns: what the player has to look for now
    mutating func ask(_ target: Target) -> Target? {
        guard running == nil else { waiting = target; return nil }
        running = target
        return target
    }

    /// - Returns: what the player has to look for next
    mutating func finish(round: Int) -> Target? {
        guard round == self.round else { return nil }
        (running, waiting) = (waiting, nil)
        return running
    }

    var hasNext: Bool { waiting != nil }

    /// The search that runs is given up for the newest wish.
    var newest: Target? {
        mutating get {
            if let waiting { (running, self.waiting) = (waiting, nil) }
            return running
        }
    }

    mutating func startAgain() {
        (running, waiting) = (nil, nil)
        round += 1
    }
}
