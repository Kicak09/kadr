import CoreVideo
import Vision

/// Silhouette of the speaker in the orientation of the source frame. Temporal smoothing happens on the GPU.
final class PersonSegmenter {
    private let request: VNGeneratePersonSegmentationRequest = {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return request
    }()

    func mask(for frame: CVPixelBuffer) -> CVPixelBuffer? {
        try? VNImageRequestHandler(cvPixelBuffer: frame, options: [:]).perform([request])
        return request.results?.first?.pixelBuffer
    }
}
