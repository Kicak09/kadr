import AVFoundation
import ImageIO
import Observation
import UIKit

/// Small pictures and waveforms for the timeline. Views read what is ready and ask for the rest.
@MainActor @Observable
final class TimelineMediaCache {
    /// One for the app: switching between the panels must not load the pictures again.
    static let shared = TimelineMediaCache()

    /// Colours given to a drawing, and what the app draws in place of its file. One colour for the whole shape goes before those of its parts.
    struct Paint: Hashable, Sendable {
        var tint: RGBAColor?
        var colors: ElementColors?
        var live: LiveDrawing?

        init?(_ clip: OverlayClip) {
            guard clip.tint != nil || clip.colors?.isPlain == false || clip.live != nil else { return nil }
            (tint, colors) = (clip.tint, clip.tint == nil ? clip.colors : nil)
            // At rest it does not matter how it came.
            live = switch clip.live {
            case .chart(let spec, let isInk, _): .chart(spec, isInk: isInk, delay: 0)
            case .writing(let ink, _, _): .writing(ink, lead: 0, exit: 0)
            case nil: nil
            }
        }

        /// Handwriting has thousands of points, and the canvas asks for its picture many times: a few of them tell one drawing from the next.
        /// `==` still compares all of them, which costs nothing while the drawing is the same one.
        func hash(into hasher: inout Hasher) {
            hasher.combine(tint)
            hasher.combine(colors)
            guard case .writing(let ink, _, _) = live else { hasher.combine(live); return }
            hasher.combine(ink.strokes.count)
            hasher.combine(ink.strokes.last?.start)
            hasher.combine(ink.strokes.last?.points.count)
            hasher.combine(ink.board)
        }

        func on(_ file: CGImage) -> CGImage {
            let image = live.flatMap { $0.image($0.rest, width: file.width, height: file.height) } ?? file
            if let tint { return Tinting.apply(tint, to: image)?.image ?? image }
            return colors.flatMap { Tinting.apply($0, to: image) } ?? image
        }
    }

    private struct Key: Hashable {
        var file: String
        var second: Int
        var paint: Paint?
    }

    private(set) var revision = 0
    @ObservationIgnored private var images = LimitedCache<Key, CGImage>(limit: 60_000_000)
    /// What is shown of a file until the right picture is there
    @ObservationIgnored private var newest: [String: Key] = [:]
    /// Files without a picture are not asked again and again.
    @ObservationIgnored private var failed: Set<Key> = []
    @ObservationIgnored private var generators: [String: AVAssetImageGenerator] = [:]
    @ObservationIgnored private var waves: [URL: [Float]] = [:]
    @ObservationIgnored private var requestedWaves: Set<URL> = []

    private struct Request {
        var item: MediaItem
        /// The newest go first: they are the ones on screen.
        var number: Int
        /// Drawing of the timeline that asked last; `nil` = a card, which stays
        var round: Int?
    }

    @ObservationIgnored private var queue: [Key: Request] = [:]
    @ObservationIgnored private var isWorking = false
    @ObservationIgnored private var working: Key?
    @ObservationIgnored private var number = 0
    @ObservationIgnored private var round = 0

    /// The timeline is drawn again and asks for all it shows. What it does not ask for any more has been scrolled past.
    func startRound() { round += 1 }

    func purge() {
        images.removeAll()
        failed.removeAll()
        newest.removeAll()
        generators.removeAll()
    }

    /// Thumbnail for a second of a film, or for a photo.
    /// - Parameter isPassing: asked by the timeline, which moves on
    func thumbnail(_ item: MediaItem, at time: Double, paint: Paint? = nil, isPassing: Bool = false) -> CGImage? {
        let key = Key(file: item.fileName, second: item.kind == .image ? 0 : Int(time), paint: paint)
        if let image = images.value(for: key) { return image }
        if !failed.contains(key), working != key {
            // While a colour is being chosen only its last shade counts.
            if paint != nil, queue[key] == nil { queue = queue.filter { $0.key.file != key.file || $0.key.paint == nil } }
            number += 1
            let isForCard = queue[key].map { $0.round == nil } ?? false
            queue[key] = Request(item: item, number: number, round: isPassing && !isForCard ? round : nil)
            work()
        }
        return images.value(for: Key(file: item.fileName, second: 0)) ?? newest[item.fileName].flatMap { images.value(for: $0) }
    }

    private func next() -> (Key, MediaItem)? {
        queue = queue.filter { ($0.value.round ?? round) == round }
        guard let found = queue.max(by: { $0.value.number < $1.value.number }) else { return nil }
        queue[found.key] = nil
        return (found.key, found.value.item)
    }

    private func work() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            var (shown, hasNews) = (Date.distantPast, false)
            while let (key, item) = next() {
                working = key
                defer { working = nil }
                guard var image = await load(key, item) else { failed.insert(key); continue }
                if let paint = key.paint { image = await Self.painted(Unchecked(image), paint).value }
                images.insert(image, for: key, size: image.bytesPerRow * image.height)
                newest[key.file] = key
                // Several pictures that arrive together are drawn together.
                hasNews = Date().timeIntervalSince(shown) < 0.1
                if !hasNews { (revision, shown) = (revision + 1, Date()) }
            }
            if hasNews { revision += 1 }
            isWorking = false
        }
    }

    private func load(_ key: Key, _ item: MediaItem) async -> CGImage? {
        let url = AppFolders.media.appendingPathComponent(item.fileName)
        if item.kind == .image {
            return await Task.detached(priority: .utility) { () -> CGImage? in
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                kCGImageSourceThumbnailMaxPixelSize: 320]
                return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            }.value
        }
        let generator = generators[item.fileName] ?? {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 200, height: 200)
            generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 1)
            generator.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 1)
            generators[item.fileName] = generator
            return generator
        }()
        let time = CMTime(seconds: min(Double(key.second) + 0.5, max(0, item.duration - 0.05)), preferredTimescale: 600)
        return await Self.frame(Unchecked(generator), time)
    }

    private nonisolated static func painted(_ image: Unchecked<CGImage>, _ paint: Paint) async -> Unchecked<CGImage> { Unchecked(paint.on(image.value)) }

    private nonisolated static func frame(_ generator: Unchecked<AVAssetImageGenerator>, _ time: CMTime) async -> CGImage? {
        try? await generator.value.image(at: time).image
    }

    /// Loudness 0...1, one value per 10 ms.
    func waveform(_ url: URL?) -> [Float] {
        guard let url else { return [] }
        if let wave = waves[url] { return wave }
        if requestedWaves.insert(url).inserted {
            Task {
                guard let envelope = try? await AudioAnalyzer.shared.envelope(of: url) else { return }
                waves[url] = await Task.detached(priority: .utility) {
                    // -54 dB...-6 dB mapped to the height of the lane
                    (0..<envelope.rms.count).map { Float(min(max((envelope.decibels($0) + 54) / 48, 0), 1)) }
                }.value
                revision += 1
            }
        }
        return []
    }
}
