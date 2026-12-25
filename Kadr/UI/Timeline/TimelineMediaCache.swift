import AVFoundation
import ImageIO
import Observation
import UIKit

/// Small pictures and waveforms for the timeline. Views read what is ready and ask for the rest.
@MainActor @Observable
final class TimelineMediaCache {
    /// One for the app: switching between the panels must not load the pictures again.
    static let shared = TimelineMediaCache()

    private struct Key: Hashable {
        var file: String
        var second: Int
    }

    private(set) var revision = 0
    @ObservationIgnored private var images: [Key: CGImage] = [:]
    @ObservationIgnored private var order: [Key] = []
    @ObservationIgnored private var requested: Set<Key> = []
    @ObservationIgnored private var generators: [String: AVAssetImageGenerator] = [:]
    @ObservationIgnored private var waves: [URL: [Float]] = [:]
    @ObservationIgnored private var requestedWaves: Set<URL> = []
    @ObservationIgnored private var queue: [(Key, MediaItem)] = []
    @ObservationIgnored private var isWorking = false

    /// Thumbnail for a second of a film, or for a photo.
    func thumbnail(_ item: MediaItem, at time: Double) -> CGImage? {
        let key = Key(file: item.fileName, second: item.kind == .image ? 0 : Int(time))
        if let image = images[key] { return image }
        if requested.insert(key).inserted {
            queue.append((key, item))
            work()
        }
        return images[Key(file: item.fileName, second: 0)]
    }

    private func work() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            // Newest requests first: they are the ones on screen.
            while let (key, item) = queue.popLast() {
                guard let image = await load(key, item) else { continue }
                images[key] = image
                order.append(key)
                if order.count > 500 {
                    let old = order.removeFirst()
                    images[old] = nil
                    requested.remove(old)
                }
                revision += 1
            }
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
