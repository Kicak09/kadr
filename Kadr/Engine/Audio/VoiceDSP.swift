import Foundation

/// RBJ biquad, transposed direct form II.
struct Biquad: Sendable {
    private var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    private var z1 = 0.0, z2 = 0.0

    init(b0: Double, b1: Double, b2: Double, a0: Double = 1, a1: Double, a2: Double) {
        self.b0 = b0 / a0
        self.b1 = b1 / a0
        self.b2 = b2 / a0
        self.a1 = a1 / a0
        self.a2 = a2 / a0
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }

    static func highPass(_ hz: Double, q: Double = 0.7071, rate: Double) -> Biquad {
        let w = 2 * Double.pi * min(hz, rate * 0.45) / rate
        let alpha = sin(w) / (2 * q)
        let c = cos(w)
        return Biquad(b0: (1 + c) / 2, b1: -(1 + c), b2: (1 + c) / 2, a0: 1 + alpha, a1: -2 * c, a2: 1 - alpha)
    }

    static func bandPass(_ hz: Double, q: Double, rate: Double) -> Biquad {
        let w = 2 * Double.pi * min(hz, rate * 0.45) / rate
        let alpha = sin(w) / (2 * q)
        return Biquad(b0: alpha, b1: 0, b2: -alpha, a0: 1 + alpha, a1: -2 * cos(w), a2: 1 - alpha)
    }

    static func peak(_ hz: Double, q: Double, gainDB: Double, rate: Double) -> Biquad {
        let w = 2 * Double.pi * min(hz, rate * 0.45) / rate
        let a = pow(10, gainDB / 40)
        let alpha = sin(w) / (2 * q)
        let c = cos(w)
        return Biquad(b0: 1 + alpha * a, b1: -2 * c, b2: 1 - alpha * a, a0: 1 + alpha / a, a1: -2 * c, a2: 1 - alpha / a)
    }
}

/// Integrated loudness after ITU-R BS.1770 (K-weighting, 400 ms blocks, absolute and relative gate).
struct LoudnessMeter {
    private var shelf: Biquad
    private var highPass: Biquad
    private let blockHop: Int
    private var sum = 0.0
    private var count = 0
    private var quarters: [Double] = []

    init(rate: Double) {
        blockHop = max(1, Int(rate * 0.1))
        // The analogue prototype of the standard, warped for any sample rate.
        let k1 = tan(Double.pi * 1681.974450955533 / rate)
        let q1 = 0.7071752369554196
        let vh = pow(10, 3.999843853973347 / 20)
        let vb = pow(vh, 0.4996667741545416)
        shelf = Biquad(b0: vh + vb * k1 / q1 + k1 * k1, b1: 2 * (k1 * k1 - vh), b2: vh - vb * k1 / q1 + k1 * k1,
                       a0: 1 + k1 / q1 + k1 * k1, a1: 2 * (k1 * k1 - 1), a2: 1 - k1 / q1 + k1 * k1)
        let k2 = tan(Double.pi * 38.13547087602444 / rate)
        let q2 = 0.5003270373238773
        let a0 = 1 + k2 / q2 + k2 * k2
        highPass = Biquad(b0: 1, b1: -2, b2: 1, a1: 2 * (k2 * k2 - 1) / a0, a2: (1 - k2 / q2 + k2 * k2) / a0)
    }

    mutating func add(_ sample: Double) {
        let y = highPass.process(shelf.process(sample))
        sum += y * y
        count += 1
        if count == blockHop {
            quarters.append(sum / Double(count))
            sum = 0
            count = 0
        }
    }

    /// LUFS, or `nil` when the signal is too short or silent.
    var integrated: Double? { Self.integrated([self]) }

    /// LUFS of the loudest tenth of a second, for sounds that are too short for blocks
    static func loudest(_ channels: [LoudnessMeter]) -> Double? {
        let count = channels.map(\.quarters.count).min() ?? 0
        let power = (0..<count).map { index in channels.reduce(0) { $0 + $1.quarters[index] } }.max() ?? 0
        return power > 1e-7 ? -0.691 + 10 * log10(power) : nil
    }

    /// The channels add up block by block, as the standard asks.
    static func integrated(_ channels: [LoudnessMeter]) -> Double? {
        guard let count = channels.map(\.quarters.count).min(), count >= 4 else { return nil }
        let quarters = (0..<count).map { index in channels.reduce(0) { $0 + $1.quarters[index] } }
        let blocks = (0...(count - 4)).map { quarters[$0..<($0 + 4)].reduce(0, +) / 4 }
        func loudness(_ power: Double) -> Double { -0.691 + 10 * log10(max(power, 1e-12)) }
        let audible = blocks.filter { loudness($0) > -70 }
        guard !audible.isEmpty else { return nil }
        let gate = loudness(audible.reduce(0, +) / Double(audible.count)) - 10
        let kept = audible.filter { loudness($0) > gate }
        return kept.isEmpty ? nil : loudness(kept.reduce(0, +) / Double(kept.count))
    }
}

/// Voice chain, sample by sample: high-pass, noise expander, de-esser, presence, compressor.
/// Gain and limiter follow in a second pass, once the loudness is known.
struct VoiceProcessor {
    private var highPassA: Biquad
    private var highPassB: Biquad
    private var presence: Biquad
    private var sibilance: Biquad
    private var sibilanceKey: Biquad
    private let settings: MasteringSettings
    private let rate: Double

    // Three-band expander. The bands are complementary: their sum is exactly the input.
    private var low = 0.0
    private var middle = 0.0
    private var bandLevel = [0.0, 0.0, 0.0]
    private var bandFloor: [Double]
    private var bandGain = [1.0, 1.0, 1.0]

    private var sibilanceLevel = 0.0
    private var sibilanceGain = 1.0
    private var compressorLevel = 0.0
    private var compressorGainDB = 0.0

    /// - Parameter noiseFloor: level of the quiet parts (linear RMS), from a first analysis pass
    init(settings: MasteringSettings, rate: Double, noiseFloor: Double) {
        self.settings = settings
        self.rate = rate
        highPassA = .highPass(settings.highPassHz, q: 0.5412, rate: rate)
        highPassB = .highPass(settings.highPassHz, q: 1.3066, rate: rate)
        presence = .peak(3600, q: 0.8, gainDB: settings.presenceDB, rate: rate)
        sibilance = .bandPass(6800, q: 1.1, rate: rate)
        sibilanceKey = .bandPass(6800, q: 1.1, rate: rate)
        let floor = min(max(noiseFloor, 1e-5), 0.02)
        bandFloor = [floor * 0.75, floor * 0.75, floor * 0.95]
    }

    private func coefficient(_ milliseconds: Double) -> Double { 1 - exp(-1 / (rate * milliseconds / 1000)) }

    mutating func process(_ buffer: inout [Float]) {
        let lowA = 1 - exp(-2 * Double.pi * 300 / rate)
        let midA = 1 - exp(-2 * Double.pi * 3000 / rate)
        let levelUp = coefficient(4)
        let levelDown = coefficient(70)
        let gateOpen = coefficient(6)
        let gateClose = coefficient(140)
        let essUp = coefficient(1.5)
        let essDown = coefficient(45)
        let compUp = coefficient(8)
        let compDown = coefficient(160)
        let depth = pow(10, -18 * settings.noiseReduction / 20)
        let slope = 1 - 1 / max(settings.compressorRatio, 1)

        for index in buffer.indices {
            var x = highPassB.process(highPassA.process(Double(buffer[index])))

            if settings.noiseReduction > 0 {
                low += lowA * (x - low)
                let rest = x - low
                middle += midA * (rest - middle)
                let high = rest - middle
                x = 0
                for (band, value) in [low, middle, high].enumerated() {
                    let magnitude = abs(value)
                    bandLevel[band] += (magnitude > bandLevel[band] ? levelUp : levelDown) * (magnitude - bandLevel[band])
                    let ratio = bandLevel[band] / (bandFloor[band] * 2.8)
                    let target = ratio >= 1 ? 1 : max(depth, ratio * ratio)
                    bandGain[band] += (target > bandGain[band] ? gateOpen : gateClose) * (target - bandGain[band])
                    x += value * bandGain[band]
                }
            }

            // De-esser: subtracts part of the sibilance band while it dominates.
            let key = abs(sibilanceKey.process(x))
            sibilanceLevel += (key > sibilanceLevel ? essUp : essDown) * (key - sibilanceLevel)
            let threshold = 0.030
            let essTarget = sibilanceLevel > threshold ? pow(threshold / sibilanceLevel, 0.8 * settings.deEss) : 1
            sibilanceGain += (essTarget < sibilanceGain ? essUp : essDown) * (essTarget - sibilanceGain)
            x += sibilance.process(x) * (sibilanceGain - 1)

            x = presence.process(x)

            // Feed-forward compressor with a 6 dB soft knee.
            let power = x * x
            compressorLevel += (power > compressorLevel ? compUp : compDown) * (power - compressorLevel)
            let over = 10 * log10(compressorLevel + 1e-12) + 3 - settings.compressorThresholdDB
            let reduction = over <= -3 ? 0 : over >= 3 ? over * slope : (over + 3) * (over + 3) / 12 * slope
            compressorGainDB += (reduction > compressorGainDB ? compUp : compDown) * (reduction - compressorGainDB)
            buffer[index] = Float(x * pow(10, -compressorGainDB / 20))
        }
    }
}

/// Look-ahead peak limiter. The output is delayed by `latency` samples.
struct PeakLimiter {
    let latency: Int
    private let ceiling: Double
    private let release: Double
    private var delay: [Double]
    /// Window minimum of the wanted gain, kept as a monotonic queue.
    private var queue: [(index: Int, gain: Double)] = []
    private var queueHead = 0
    private var history: [Double]
    private var historySum: Double
    private var held = 1.0
    private var position = 0

    init(ceilingDB: Double, rate: Double) {
        latency = max(1, Int(rate * 0.004))
        ceiling = pow(10, ceilingDB / 20)
        release = 1 - exp(-1 / (rate * 0.08))
        delay = [Double](repeating: 0, count: latency)
        history = [Double](repeating: 1, count: latency)
        historySum = Double(latency)
    }

    /// - Parameter peak: loudest value of all channels at this moment
    mutating func process(_ x: Double, peak: Double? = nil) -> Double {
        let wanted = min(1, ceiling / max(peak ?? abs(x), 1e-9))
        while queue.count > queueHead, queue[queue.count - 1].gain >= wanted { queue.removeLast() }
        queue.append((position, wanted))
        while queue[queueHead].index <= position - latency - 1 { queueHead += 1 }
        if queueHead > 4096 { queue.removeFirst(queueHead); queueHead = 0 }
        let minimum = queue[queueHead].gain
        held = min(minimum, held + release * (minimum - held))
        // A moving average over the look-ahead makes the gain reach its minimum exactly at the peak.
        let slot = position % latency
        historySum += held - history[slot]
        history[slot] = held
        let output = delay[slot] * min(1, historySum / Double(latency))
        delay[slot] = x
        position += 1
        return min(max(output, -ceiling), ceiling)
    }
}
