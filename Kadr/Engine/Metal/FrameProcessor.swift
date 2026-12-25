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
                do {
                    let began = DispatchTime.now().uptimeNanoseconds
                    let picture = try compose(request.value)
                    let budget = request.value.renderContext.videoComposition.frameDuration.seconds
                    RenderMeter.shared.add(seconds: Double(DispatchTime.now().uptimeNanoseconds - began) / 1e9, budget: budget)
                    request.value.finish(withComposedVideoFrame: picture)
                } catch {
                    RenderMeter.shared.fail(String(describing: error))
                    request.value.finish(with: error)
                }
            }
        }
    }

    func cancelAllPendingVideoCompositionRequests() {
        lock.withLock { generation += 1 }
    }

    private func compose(_ request: AVAsynchronousVideoCompositionRequest) throws -> CVPixelBuffer {
        guard let instruction = request.videoCompositionInstruction as? KadrInstruction,
              let output = request.renderContext.newPixelBuffer() else { throw KadrError.metalUnavailable }
        if pipeline == nil {
            guard let context = MetalContext.shared else { throw KadrError.metalUnavailable }
            pipeline = try RenderPipeline(context: context)
        }
        let time = request.compositionTime
        let frameDuration = request.renderContext.videoComposition.frameDuration.seconds
        let frameIndex = UInt32(max(0, (time.seconds / max(frameDuration, 1e-3)).rounded()))
        try pipeline?.render(snapshot: instruction.snapshot, time: time.seconds, frameIndex: frameIndex, output: output) {
            request.sourceFrame(byTrackID: $0)
        }
        for (key, value) in [(kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2),
                             (kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2),
                             (kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2)] {
            CVBufferSetAttachment(output, key, value, .shouldPropagate)
        }
        return output
    }
}

/// The same picture in half floats, for the ProRes master.
final class MasterFrameProcessor: FrameProcessor, @unchecked Sendable {
    override var outputFormat: OSType { kCVPixelFormatType_64RGBAHalf }
}
