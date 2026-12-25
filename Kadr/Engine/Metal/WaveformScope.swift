import CoreGraphics
import CoreVideo
import Foundation
import Observation

/// Brightness of the finished picture from left to right, like the waveform monitor of a grading suite.
@MainActor @Observable
final class WaveformScope {
    private(set) var image: CGImage?
    /// Nothing is measured while no scope is on screen.
    @ObservationIgnored var isVisible = false {
        didSet { if isVisible, !oldValue { measure() } }
    }
    @ObservationIgnored private var latest: CVPixelBuffer?
    @ObservationIgnored private var isMeasuring = false

    func offer(_ buffer: CVPixelBuffer) {
        latest = buffer
        if isVisible { measure() }
    }

    private func measure() {
        guard !isMeasuring, let buffer = latest else { return }
        isMeasuring = true
        let frame = Unchecked(buffer)
        Task {
            image = await Task.detached(priority: .utility) { Self.picture(of: frame.value).map(Unchecked.init) }.value?.value
            // About eight pictures a second are enough for the eye.
            try? await Task.sleep(for: .milliseconds(110))
            isMeasuring = false
            if isVisible, let latest, latest !== frame.value { measure() }
        }
    }

    nonisolated static func picture(of buffer: CVPixelBuffer, columns: Int = 256, levels: Int = 96) -> CGImage? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer), CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA else { return nil }
        let (width, height) = (CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer))
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let bytes = UnsafeRawBufferPointer(start: base, count: rowBytes * height)
        return picture(counts: counts(bytes, width: width, height: height, rowBytes: rowBytes, columns: columns, levels: levels), columns: columns, levels: levels)
    }

    /// How often every brightness occurs in every column. Level 0 is white, so the rows run from top to bottom.
    nonisolated static func counts(_ bytes: UnsafeRawBufferPointer, width: Int, height: Int, rowBytes: Int, columns: Int, levels: Int) -> [Int] {
        var counts = [Int](repeating: 0, count: columns * levels)
        for y in stride(from: 0, to: height, by: max(1, height / 240)) {
            for column in 0..<columns {
                let index = y * rowBytes + column * width / columns * 4
                let luma = (Int(bytes[index]) * 18 + Int(bytes[index + 1]) * 183 + Int(bytes[index + 2]) * 55) >> 8
                counts[(levels - 1 - luma * (levels - 1) / 255) * columns + column] += 1
            }
        }
        return counts
    }

    private nonisolated static func picture(counts: [Int], columns: Int, levels: Int) -> CGImage? {
        let pixels = counts.map { UInt8($0 == 0 ? 0 : min(235, 70 + $0 * 22)) }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: columns, height: levels, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: columns, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
