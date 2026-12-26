import AVFoundation
import ImageIO
import CoreGraphics
import Observation

/// Grades one small frame with many looks. Uses the same shaders as the film, so the card shows what the tap will do.
actor LookThumbnailer {
    static let shared = LookThumbnailer()
    private var pipeline: RenderPipeline?
    private var tables: [String: CubeLUT] = [:]

    func render(_ image: Unchecked<CGImage>, look: LookParameters, width: Int = 288, height: Int = 192,
                cutout: Cutout = Cutout(), backdrop: Backdrop = Backdrop(), color: ClipColor? = nil, isLog: Bool = false) -> Unchecked<CGImage>? {
        guard let context = MetalContext.shared,
              let source = Self.buffer(width: image.value.width, height: image.value.height),
              let output = Self.buffer(width: width, height: height) else { return nil }
        Self.withCanvas(source) { $0.draw(image.value, in: CGRect(x: 0, y: 0, width: image.value.width, height: image.value.height)) }
        do {
            let pipeline = try self.pipeline ?? RenderPipeline(context: context)
            self.pipeline = pipeline
            var snapshot = RenderSnapshot()
            snapshot.look = look
            snapshot.lut = look.lutFileName.flatMap(lut)
            snapshot.segments = [RenderSnapshot.Segment(
                timeline: TimelineSegment(index: 0, clipID: UUID(), mediaID: UUID(), map: TimeMap(sourceStart: 0, sourceEnd: 1), start: 0,
                                          transition: ClipTransition(), isClipStart: true),
                trackID: 1, geometry: SourceGeometry(naturalWidth: Double(image.value.width), naturalHeight: Double(image.value.height)),
                fitsWholeFrame: false, reframePath: [], cutout: cutout, backdrop: backdrop, color: color, isLog: isLog)]
            try pipeline.render(snapshot: snapshot, time: 0, frameIndex: 1, output: output) { _ in source }
        } catch { return nil }
        var result: CGImage?
        Self.withCanvas(output) { result = $0.makeImage() }
        return result.map(Unchecked.init)
    }

    /// Several cards share few tables, and reading one takes a while.
    private func lut(_ name: String) -> CubeLUT? {
        if let known = tables[name] { return known }
        let table = PackLibrary.lut(named: name)
        if tables.count > 12 { tables.removeAll() }
        tables[name] = table
        return table
    }

    private static func buffer(width: Int, height: Int) -> CVPixelBuffer? {
        let attributes: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [String: Any](), kCVPixelBufferMetalCompatibilityKey: true]
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer)
        return buffer
    }

    private static func withCanvas(_ buffer: CVPixelBuffer, _ body: (CGContext) -> Void) {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let canvas = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer),
                                     bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
        body(canvas)
    }
}

/// Graded pictures of the frame under the playhead, for the cards in the browser.
@MainActor @Observable
final class LookGallery {
    struct Frame: Hashable {
        var file: String
        var second: Int
        var isImage: Bool
        var isLog = false
    }

    private(set) var pictures: [String: CGImage] = [:]
    @ObservationIgnored private var shown: Frame?
    @ObservationIgnored private var rendered: [String: LookParameters] = [:]

    /// Renders only what changed. Cancelled by the view when the playhead moves on.
    func update(_ frame: Frame, looks: [(id: String, look: LookParameters)]) async {
        let missing = looks.filter { shown != frame || rendered[$0.id] != $0.look }
        guard !missing.isEmpty, let source = await Self.picture(frame) else { return }
        for (id, look) in missing {
            guard !Task.isCancelled else { return }
            guard let picture = await LookThumbnailer.shared.render(source, look: look) else { continue }
            if shown != frame {
                shown = frame
                rendered = [:]
            }
            pictures[id] = picture.value
            rendered[id] = look
        }
    }

    private nonisolated static func picture(_ frame: Frame) async -> Unchecked<CGImage>? {
        guard !frame.isImage else { return nil }
        let picture = try? await FrameGrabber.picture(at: AppFolders.media.appendingPathComponent(frame.file), isImage: false, time: Double(frame.second), maximumSize: 480)
        return frame.isLog ? picture.flatMap { AppleLog.converted($0.value) }.map(Unchecked.init) ?? picture : picture
    }
}

/// One small upright picture of a video or photo.
enum FrameGrabber {
    static func picture(of item: MediaItem, at time: Double, maximumSize: Int) async throws -> Unchecked<CGImage> {
        let picture = try await Self.picture(at: AppFolders.media.appendingPathComponent(item.fileName), isImage: item.kind == .image, time: time, maximumSize: maximumSize)
        guard item.isLog == true, let converted = AppleLog.converted(picture.value) else { return picture }
        return Unchecked(converted)
    }

    static func picture(at url: URL, isImage: Bool, time: Double, maximumSize: Int) async throws -> Unchecked<CGImage> {
        if isImage {
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                            kCGImageSourceThumbnailMaxPixelSize: maximumSize]
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw KadrError.metalUnavailable }
            return Unchecked(image)
        }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maximumSize, height: maximumSize)
        let half = CMTime(value: 1, timescale: 2)
        generator.requestedTimeToleranceBefore = half
        generator.requestedTimeToleranceAfter = half
        return Unchecked(try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image)
    }
}
