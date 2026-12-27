import AVFoundation
import UIKit

/// One time range of the video composition with its immutable render description.
final class KadrInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    let snapshot: RenderSnapshot

    init(timeRange: CMTimeRange, trackIDs: [Int32], snapshot: RenderSnapshot) {
        self.timeRange = timeRange
        requiredSourceTrackIDs = trackIDs.map { NSNumber(value: $0) }
        self.snapshot = snapshot
    }
}

/// Custom compositor: AVPlayer and AVAssetReader both render through the same Metal pipeline.
class FrameProcessor: NSObject, AVVideoCompositing, @unchecked Sendable {
    let sourcePixelBufferAttributes: [String: any Sendable]? = [
        kCVPixelBufferPixelFormatTypeKey as String: [
            kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelFormatType_32BGRA,
        ],
        kCVPixelBufferMetalCompatibilityKey as String: true,
    ]
    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [kCVPixelBufferPixelFormatTypeKey as String: outputFormat, kCVPixelBufferMetalCompatibilityKey as String: true]
    }
    var outputFormat: OSType { kCVPixelFormatType_32BGRA }
    // HLG frames arrive untouched; the tone mapping to Rec.709 is ours.
    let supportsWideColorSourceFrames = true
    let supportsHDRSourceFrames = true

    private let queue = DispatchQueue(label: "kadr.render", qos: .userInteractive)
    private let lock = NSLock()
    private var generation = 0
    /// When the last picture was finished
    private var lastEnd: UInt64 = 0
    // Only touched on `queue`.
    private var pipeline: RenderPipeline?
    private var memoryObserver: (any NSObjectProtocol)?

    required override init() {
        super.init()
        memoryObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            queue.async { self.pipeline?.releaseCaches() }
        }
    }

    deinit { memoryObserver.map(NotificationCenter.default.removeObserver) }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(_ asyncVideoCompositionRequest: AVAsynchronousVideoCompositionRequest) {
        let request = Unchecked(asyncVideoCompositionRequest)
        let started = lock.withLock { generation }
        queue.async { [self] in
            autoreleasepool {
                if lock.withLock({ generation }) != started {
                    request.value.finishCancelledRequest()
                    return
                }
                do { try compose(request) } catch { fail(request, error) }
            }
        }
    }

    func cancelAllPendingVideoCompositionRequests() {
        lock.withLock { generation += 1 }
    }

    private func fail(_ request: Unchecked<AVAsynchronousVideoCompositionRequest>, _ error: any Error) {
        RenderMeter.shared.fail(String(describing: error))
        request.value.finish(with: error)
    }

    private func finish(_ request: Unchecked<AVAsynchronousVideoCompositionRequest>, _ picture: CVPixelBuffer, began: UInt64) {
        let now = DispatchTime.now().uptimeNanoseconds
        // Two frames overlap: the time that both take together counts once.
        let start = lock.withLock {
            defer { lastEnd = now }
            return max(began, lastEnd)
        }
        let budget = request.value.renderContext.videoComposition.frameDuration.seconds
        RenderMeter.shared.add(seconds: now > start ? Double(now - start) / 1e9 : 0, budget: budget)
        request.value.finish(withComposedVideoFrame: picture)
    }

    /// The next frame is prepared while the graphics processor still draws this one.
    private func compose(_ handed: Unchecked<AVAsynchronousVideoCompositionRequest>) throws {
        let (request, began) = (handed.value, DispatchTime.now().uptimeNanoseconds)
        guard let instruction = request.videoCompositionInstruction as? KadrInstruction,
              let output = request.renderContext.newPixelBuffer() else { throw KadrError.metalUnavailable }
        if pipeline == nil {
            guard let context = MetalContext.shared else { throw KadrError.metalUnavailable }
            pipeline = try RenderPipeline(context: context)
        }
        let time = request.compositionTime
        let frameDuration = request.renderContext.videoComposition.frameDuration.seconds
        let frameIndex = UInt32(max(0, (time.seconds / max(frameDuration, 1e-3)).rounded()))
        for (key, value) in [(kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2),
                             (kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2),
                             (kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2)] {
            CVBufferSetAttachment(output, key, value, .shouldPropagate)
        }
        let picture = Unchecked(output)
        try pipeline?.render(snapshot: instruction.snapshot, time: time.seconds, frameIndex: frameIndex, output: output, sourceFrame: { request.sourceFrame(byTrackID: $0) }, completion: { [self] error in
            if let error { fail(handed, error) } else { finish(handed, picture.value, began: began) }
        })
    }
}

/// The same picture in half floats, for the ProRes master.
final class MasterFrameProcessor: FrameProcessor, @unchecked Sendable {
    override var outputFormat: OSType { kCVPixelFormatType_64RGBAHalf }
}
