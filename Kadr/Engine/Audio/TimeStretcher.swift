import Foundation

/// Makes sound faster or slower without changing its pitch, piece by piece, so any length fits into memory.
/// Overlaps windows of 30 ms and moves each one a little to where its wave continues the one before (WSOLA).
struct TimeStretcher {
    private static let hop = 720
    private static let reach = 480

    private let map: TimeMap
    private let rate: Double
    private let channels: Int
    private let total: Int
    private let fade: [Float]

    /// Interleaved samples that are still needed, from frame `base` on
    private var buffer: [Float] = []
    private var base = 0
    private var isFinished = false
    /// Where the last window goes on by itself
    private var next = 0
    private var tail: [Float] = []
    private var written = 0

    /// - Parameter map: from moments of the output to moments of the samples that are appended
    init(map: TimeMap, sampleRate: Double, channels: Int) {
        (self.map, rate, self.channels) = (map, sampleRate, channels)
        total = max(0, Int((map.duration * sampleRate).rounded()))
        fade = (0..<Self.hop).map { index in
            let value = sin(Double.pi / 2 * (Double(index) + 0.5) / Double(Self.hop))
            return Float(value * value)
        }
    }

    mutating func append(_ samples: [Float]) -> [Float] {
        buffer += samples
        return render()
    }

    mutating func finish() -> [Float] {
        isFinished = true
        return render()
    }

    private var end: Int { base + buffer.count / channels }

    private mutating func render() -> [Float] {
        let hop = Self.hop
        var output: [Float] = []
        while written < total {
            let wanted = max(0, Int((map.source(at: Double(written) / rate) * rate).rounded()))
            let needed = max(wanted + Self.reach + 2 * hop, next + hop) + 8
            if needed > end {
                guard isFinished else { break }
                buffer += [Float](repeating: 0, count: (needed - end) * channels)
            }
            let position = tail.isEmpty || abs(wanted - next) <= 2 ? (tail.isEmpty ? wanted : next) : best(around: wanted)
            let first = (position - base) * channels
            let frames = min(hop, total - written)
            for frame in 0..<frames {
                for channel in 0..<channels {
                    let index = frame * channels + channel
                    let fresh = buffer[first + index]
                    output.append(tail.isEmpty ? fresh : tail[index] * (1 - fade[frame]) + fresh * fade[frame])
                }
            }
            tail = Array(buffer[(first + hop * channels)..<(first + 2 * hop * channels)])
            next = position + hop
            written += frames
            // Nothing before the next window or its neighbourhood is read again.
            let following = max(0, Int((map.source(at: Double(written) / rate) * rate).rounded()))
            let keep = min(next, following - Self.reach) - 8
            if keep - base > 24_000 {
                buffer.removeFirst((keep - base) * channels)
                base = keep
            }
        }
        return output
    }

    /// The start near the wanted one whose wave looks most like the continuation of the last window.
    private func best(around wanted: Int) -> Int {
        let hop = Self.hop
        let low = max(base, wanted - Self.reach)
        let high = wanted + Self.reach
        let offset = (next - base) * channels
        return buffer.withUnsafeBufferPointer { samples in
            func score(_ start: Int, _ step: Int) -> Float {
                let other = (start - base) * channels
                var (product, energy): (Float, Float) = (0, 1e-9)
                var index = 0
                while index < hop * channels {
                    let value = samples[other + index]
                    product += samples[offset + index] * value
                    energy += value * value
                    index += step * channels
                }
                return product / energy.squareRoot()
            }
            var (place, top) = (min(max(wanted, low), high), -Float.infinity)
            for start in stride(from: low, through: high, by: 4) {
                let value = score(start, 4)
                if value > top { (place, top) = (start, value) }
            }
            let coarse = place
            top = -.infinity
            for start in max(low, coarse - 4)...min(high, coarse + 4) {
                let value = score(start, 2)
                if value > top { (place, top) = (start, value) }
            }
            return place
        }
    }
}
