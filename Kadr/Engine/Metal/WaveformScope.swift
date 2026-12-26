import CoreGraphics
import CoreVideo
import Foundation
import Observation

/// Brightness of the finished picture from left to right, like the waveform monitor of a grading suite.
@MainActor @Observable
final class WaveformScope {
    private(set) var image: CGImage?
    /// Nothing is measured while no scope is on screen.
    /// Counted, because the next one may appear before the last one is gone.
    @ObservationIgnored var viewers = 0 {
        didSet { if viewers > oldValue { measure() } }
    }
    private var isVisible: Bool { viewers > 0 }
    /// Red, green and blue side by side instead of brightness
    var isParade = false {
        didSet { if isVisible, isParade != oldValue { measure() } }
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
        let isParade = isParade
        Task {
            image = await Task.detached(priority: .utility) { Self.picture(of: frame.value, isParade: isParade).map(Unchecked.init) }.value?.value
            // About eight pictures a second are enough for the eye.
            try? await Task.sleep(for: .milliseconds(110))
            isMeasuring = false
            if isVisible, let latest, latest !== frame.value || isParade != self.isParade { measure() }
        }
    }

    nonisolated static func picture(of buffer: CVPixelBuffer, isParade: Bool = false, columns: Int = 256, levels: Int = 96) -> CGImage? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer), CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA else { return nil }
        let (width, height) = (CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer))
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let bytes = UnsafeRawBufferPointer(start: base, count: rowBytes * height)
        func counts(_ channel: Int?, _ columns: Int) -> [Int] { Self.counts(bytes, width: width, height: height, rowBytes: rowBytes, columns: columns, levels: levels, channel: channel) }
        guard isParade else { return picture(panels: [(counts(nil, columns), SIMD3(1, 1, 1))], columns: columns, levels: levels) }
        let part = columns / 3
        return picture(panels: [(counts(2, part), SIMD3(1, 0.35, 0.3)), (counts(1, part), SIMD3(0.35, 1, 0.45)), (counts(0, part), SIMD3(0.4, 0.6, 1))], columns: part, levels: levels)
    }

    /// How often every brightness occurs in every column. Level 0 is white, so the rows run from top to bottom.
    nonisolated static func counts(_ bytes: UnsafeRawBufferPointer, width: Int, height: Int, rowBytes: Int, columns: Int, levels: Int, channel: Int? = nil) -> [Int] {
        var counts = [Int](repeating: 0, count: columns * levels)
        for y in stride(from: 0, to: height, by: max(1, height / 240)) {
            for column in 0..<columns {
                let index = y * rowBytes + column * width / columns * 4
                let luma = channel.map { Int(bytes[index + $0]) } ?? (Int(bytes[index]) * 18 + Int(bytes[index + 1]) * 183 + Int(bytes[index + 2]) * 55) >> 8
                // White of a recording lands at 250, so everything from 248 on counts as blown out.
                counts[(levels - 1 - min(luma, 248) * (levels - 1) / 248) * columns + column] += 1
            }
        }
        return counts
    }

    /// Panels from left to right. The rows of pure white and pure black are marked: detail there is lost.
    private nonisolated static func picture(panels: [(counts: [Int], color: SIMD3<Double>)], columns: Int, levels: Int) -> CGImage? {
        let width = columns * panels.count
        var pixels = [UInt8](repeating: 0, count: width * levels * 4)
        for (panel, part) in panels.enumerated() {
            for level in 0..<levels {
                for column in 0..<columns {
                    let count = part.counts[level * columns + column]
                    guard count > 0 else { continue }
                    let light = Double(min(235, 70 + count * 22))
                    let isClipped = (level == 0 || level == levels - 1) && count > 2
                    let color = isClipped ? SIMD3(1, 0.31, 0.2) : part.color
                    let index = (level * width + panel * columns + column) * 4
                    for channel in 0..<3 { pixels[index + channel] = UInt8(light * color[channel]) }
                    pixels[index + 3] = 255
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: levels, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
