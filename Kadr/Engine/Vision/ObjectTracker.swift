import AVFoundation
import Vision

/// Reads frames of a film in the orientation they are stored in, reduced in size.
enum FrameReader {
    /// - Parameter interval: shortest time between two frames, 0 = every frame
    static func read(_ url: URL, range: TimeSpan, maximumSide: Int, interval: Double = 0, handler: (CVPixelBuffer, Double) throws -> Void) async throws {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw KadrError.noVideoTrack }
        let size = try await track.load(.naturalSize)
        let factor = min(1, Double(maximumSide) / Double(max(size.width, size.height)))
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            kCVPixelBufferWidthKey as String: Int((Double(size.width) * factor / 2).rounded()) * 2,
            kCVPixelBufferHeightKey as String: Int((Double(size.height) * factor / 2).rounded()) * 2,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: max(0, range.start), preferredTimescale: 600), end: CMTime(seconds: range.end, preferredTimescale: 600))
        guard reader.startReading() else { throw reader.error ?? KadrError.noVideoTrack }
        defer { reader.cancelReading() }
        var next = -Double.infinity
        while true {
            try Task.checkCancellation()
            let isFinished = try autoreleasepool { () -> Bool in
                guard let sample = output.copyNextSampleBuffer() else { return true }
                let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                guard time >= next - 0.001, let buffer = CMSampleBufferGetImageBuffer(sample) else { return false }
                next = max(next + interval, time + interval * 0.5)
                try handler(buffer, time)
                return false
            }
            if isFinished { break }
        }
        if reader.status == .failed { throw reader.error ?? KadrError.noVideoTrack }
    }

    static func gray(_ buffer: CVPixelBuffer) -> GrayFrame? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return nil }
        let (width, height, stride) = (CVPixelBufferGetWidthOfPlane(buffer, 0), CVPixelBufferGetHeightOfPlane(buffer, 0), CVPixelBufferGetBytesPerRowOfPlane(buffer, 0))
        var pixels = [UInt8](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes { target in
            guard let start = target.baseAddress else { return }
            for row in 0..<height { memcpy(start + row * width, base + row * stride, width) }
        }
        return GrayFrame(width: width, height: height, pixels: pixels)
    }

    /// The reader reuses its buffers, so frames that are kept need their own memory.
    static func copy(_ buffer: CVPixelBuffer) -> CVPixelBuffer? {
        var created: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer), CVPixelBufferGetPixelFormatType(buffer),
                            [kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()] as CFDictionary, &created)
        guard let result = created else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        CVPixelBufferLockBaseAddress(result, [])
        defer {
            CVPixelBufferUnlockBaseAddress(result, [])
            CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
        }
        for plane in 0..<CVPixelBufferGetPlaneCount(buffer) {
            guard let from = CVPixelBufferGetBaseAddressOfPlane(buffer, plane), let to = CVPixelBufferGetBaseAddressOfPlane(result, plane) else { return nil }
            let (source, target) = (CVPixelBufferGetBytesPerRowOfPlane(buffer, plane), CVPixelBufferGetBytesPerRowOfPlane(result, plane))
            for row in 0..<CVPixelBufferGetHeightOfPlane(buffer, plane) { memcpy(to + row * target, from + row * source, min(source, target)) }
        }
        return result
    }
}

enum CameraMotionAnalyzer {
    /// - Parameter range: source seconds
    static func analyze(_ url: URL, range: TimeSpan, progress: @Sendable (Double) -> Void) async throws -> CameraMotion {
        var estimator = MotionEstimator()
        var motion: CameraMotion?
        try await FrameReader.read(url, range: range, maximumSide: 400) { buffer, time in
            guard let frame = FrameReader.gray(buffer) else { return }
            var current = motion ?? CameraMotion(aspect: Double(frame.width) / Double(frame.height))
            current.append(time, estimator.add(frame))
            motion = current
            if current.times.count % 15 == 0 { progress((time - range.start) / max(range.duration, 0.1)) }
        }
        guard let motion, motion.times.count > 2 else { throw KadrError.noVideoTrack }
        return motion
    }
}

/// Follows anything inside of a box drawn by the user, in both directions from the frame it was drawn on.
enum ObjectTracker {
    /// - Parameters:
    ///   - box: texture position 0...1, y down
    ///   - time: source time of the box
    /// - Returns: boxes by source time; shorter than the range when the object gets lost
    static func track(_ box: CGRect, at time: Double, in url: URL, range: TimeSpan, progress: @Sendable (Double) -> Void) async throws -> [(time: Double, box: CGRect)] {
        // Everything stays in memory, because films cannot be read backwards.
        let interval = max(1 / 15, range.duration / 600)
        var frames: [(time: Double, buffer: CVPixelBuffer)] = []
        try await FrameReader.read(url, range: range, maximumSide: 480, interval: interval) { buffer, time in
            if let copy = FrameReader.copy(buffer) { frames.append((time, copy)) }
            progress((time - range.start) / max(range.duration, 0.1) * 0.4)
        }
        guard !frames.isEmpty else { throw KadrError.noVideoTrack }
        let start = frames.lastIndex { $0.time <= time + 0.002 } ?? 0
        let count = Double(frames.count)
        var done = 0.0
        func follow(_ indices: some Sequence<Int>) throws -> [(time: Double, box: CGRect)] {
            var result: [(time: Double, box: CGRect)] = []
            let handler = VNSequenceRequestHandler()
            // Vision counts from the bottom.
            var observation = VNDetectedObjectObservation(boundingBox: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
            for index in indices {
                try Task.checkCancellation()
                let request = VNTrackObjectRequest(detectedObjectObservation: observation)
                request.trackingLevel = .accurate
                do { try handler.perform([request], on: frames[index].buffer) } catch { break }
                guard let found = request.results?.first as? VNDetectedObjectObservation, found.confidence > 0.3 else { break }
                observation = found
                let area = found.boundingBox
                result.append((frames[index].time, CGRect(x: area.minX, y: 1 - area.maxY, width: area.width, height: area.height)))
                done += 1
                progress(0.4 + done / count * 0.6)
            }
            return result
        }
        let after = try follow(start..<frames.count)
        let before = try follow(stride(from: start, through: 0, by: -1))
        return Array(before.dropFirst().reversed()) + after
    }
}
