import CoreVideo
import ImageIO
import Vision

/// Silhouette of the speaker in the orientation of the source frame. Temporal smoothing happens on the GPU.
final class PersonSegmenter {
    /// The request keeps the previous frames of its film, so every track has its own.
    private var requests: [String: VNGeneratePersonSegmentationRequest] = [:]
    private var pictures: [(url: URL, mask: CVPixelBuffer?)] = []

    /// - Parameters:
    ///   - quarterTurn: how the frame has to be turned to stand upright; lying people are recognised less well
    ///   - isAccurate: finer edges, for the export
    func mask(for frame: CVPixelBuffer, track: Int32 = 0, quarterTurn: Int = 0, isAccurate: Bool = false) -> CVPixelBuffer? {
        let key = "\(track)-\(isAccurate)"
        let request = requests[key] ?? {
            let request = VNGeneratePersonSegmentationRequest()
            request.qualityLevel = isAccurate ? .accurate : .balanced
            request.outputPixelFormat = kCVPixelFormatType_OneComponent8
            requests[key] = request
            return request
        }()
        let orientation: CGImagePropertyOrientation = quarterTurn == 0 ? .up : quarterTurn > 0 ? .right : .left
        try? VNImageRequestHandler(cvPixelBuffer: frame, orientation: orientation, options: [:]).perform([request])
        return request.results?.first?.pixelBuffer
    }

    /// The main object of a photo or screenshot: a person, a cup, a guitar.
    func mask(forPicture url: URL) -> CVPixelBuffer? {
        if let known = pictures.first(where: { $0.url == url }) { return known.mask }
        let mask = Self.object(in: url)
        pictures.append((url, mask))
        if pictures.count > 8 { pictures.removeFirst() }
        return mask
    }

    func reset() {
        requests.removeAll()
        pictures.removeAll()
    }

    private static func object(in url: URL) -> CVPixelBuffer? {
        // The same upright, reduced picture as the renderer uses.
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 1600]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        guard let result = request.results?.first, let mask = try? result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler) else { return nil }
        return bytes(from: mask)
    }

    /// 32-bit float masks cannot be sampled smoothly on every GPU, 8-bit ones can.
    private static func bytes(from mask: CVPixelBuffer) -> CVPixelBuffer? {
        guard CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent32Float else { return mask }
        let (width, height) = (CVPixelBufferGetWidth(mask), CVPixelBufferGetHeight(mask))
        var created: CVPixelBuffer?
        let attributes: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [String: Any](), kCVPixelBufferMetalCompatibilityKey: true]
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_OneComponent8, attributes as CFDictionary, &created)
        guard let result = created else { return nil }
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        CVPixelBufferLockBaseAddress(result, [])
        defer {
            CVPixelBufferUnlockBaseAddress(result, [])
            CVPixelBufferUnlockBaseAddress(mask, .readOnly)
        }
        guard let from = CVPixelBufferGetBaseAddress(mask), let to = CVPixelBufferGetBaseAddress(result) else { return nil }
        for y in 0..<height {
            let row = (from + y * CVPixelBufferGetBytesPerRow(mask)).assumingMemoryBound(to: Float.self)
            let target = (to + y * CVPixelBufferGetBytesPerRow(result)).assumingMemoryBound(to: UInt8.self)
            for x in 0..<width { target[x] = UInt8(min(max(row[x], 0), 1) * 255) }
        }
        return result
    }
}
