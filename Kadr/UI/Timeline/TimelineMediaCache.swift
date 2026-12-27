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
            (tint, colors, live) = (clip.tint, clip.tint == nil ? clip.colors : nil, clip.live)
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
    @ObservationIgnored private var images: [Key: CGImage] = [:]
    @ObservationIgnored private var order: [Key] = []
    /// What is shown of a file until the right picture is there
    @ObservationIgnored private var newest: [String: Key] = [:]
    @ObservationIgnored private var requested: Set<Key> = []
    @ObservationIgnored private var generators: [String: AVAssetImageGenerator] = [:]
    @ObservationIgnored private var waves: [URL: [Float]] = [:]
    @ObservationIgnored private var requestedWaves: Set<URL> = []
    @ObservationIgnored private var queue: [(Key, MediaItem)] = []
    @ObservationIgnored private var isWorking = false

    /// Thumbnail for a second of a film, or for a photo.
    func thumbnail(_ item: MediaItem, at time: Double, paint: Paint? = nil) -> CGImage? {
        let key = Key(file: item.fileName, second: item.kind == .image ? 0 : Int(time), paint: paint)
        if let image = images[key] { return image }
        if requested.insert(key).inserted {
            if paint != nil {
                // While a colour is being chosen only its last shade counts.
                let isOld: (Key) -> Bool = { $0.file == key.file && $0.paint != nil && $0 != key }
                for (old, _) in queue where isOld(old) { requested.remove(old) }
                queue.removeAll { isOld($0.0) }
            }
            queue.append((key, item))
            work()
        }
        return images[Key(file: item.fileName, second: 0)] ?? newest[item.fileName].flatMap { images[$0] }
    }

    private func work() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            // Newest requests first: they are the ones on screen.
            var (shown, hasNews) = (Date.distantPast, false)
            while let (key, item) = queue.popLast() {
                guard var image = await load(key, item) else { continue }
                if let paint = key.paint { image = await Self.painted(Unchecked(image), paint).value }
                images[key] = image
                newest[key.file] = key
                order.append(key)
                if order.count > 500 {
                    let old = order.removeFirst()
                    images[old] = nil
                    requested.remove(old)
                }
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
