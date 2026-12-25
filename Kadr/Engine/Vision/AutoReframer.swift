import AVFoundation
import Vision

/// Follows the speaker, so that horizontal footage can be cropped to 9:16.
struct AutoReframer: Sendable {
    var interval = 0.5
    /// Movement below this fraction of the frame is ignored: the virtual camera stands still.
    var deadZone = 0.05

    func analyze(url: URL, duration: Double, progress: @Sendable (Double) -> Void) async throws -> [ReframeKey] {
        try await analyze(url: url, range: TimeSpan(start: 0, end: max(0, duration - 0.05)), progress: progress)
    }

    func analyze(url: URL, range: TimeSpan, progress: @Sendable (Double) -> Void) async throws -> [ReframeKey] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 512, height: 512)
        let tolerance = CMTime(seconds: interval / 2, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        var keys: [ReframeKey] = []
        let count = max(1, Int(range.duration / interval))
        for index in 0...count {
            try Task.checkCancellation()
            let time = min(range.start + Double(index) * interval, range.end)
            if let image = try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image,
               let subject = Self.subject(in: image) {
                keys.append(ReframeKey(time: time, x: subject.x, y: subject.y))
            }
            progress(Double(index) / Double(count))
        }
        return Self.smoothed(keys, deadZone: deadZone)
    }

    private static func subject(in image: CGImage) -> CGPoint? {
        let faces = VNDetectFaceRectanglesRequest()
        let people = VNDetectHumanRectanglesRequest()
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([faces, people])
        let boxes = (faces.results ?? []).isEmpty ? (people.results ?? []).map(\.boundingBox) : (faces.results ?? []).map(\.boundingBox)
        guard let box = boxes.max(by: { $0.width * $0.height < $1.width * $1.height }) else { return nil }
        return CGPoint(x: box.midX, y: 1 - box.midY)  // Vision counts from the bottom
    }

    static func smoothed(_ keys: [ReframeKey], deadZone: Double) -> [ReframeKey] {
        guard var held = keys.first else { return [] }
        var result = [held]
        for key in keys.dropFirst() {
            let isMoving = abs(key.x - held.x) > deadZone || abs(key.y - held.y) > deadZone * 1.6
            held.time = key.time
            if isMoving {
                held.x += (key.x - held.x) * 0.55
                held.y += (key.y - held.y) * 0.45
            }
            result.append(held)
        }
        return result
    }
}
