import Foundation

struct SyncResult: Sendable, Equatable {
    /// external time = camera time + offset
    var offset: Double
    /// Peak of the normalised correlation, 0...1
    var confidence: Double
}

/// Finds the offset between the camera sound and a separate recorder (e.g. PreSonus Studio 24c)
/// by normalised cross-correlation of their energy envelopes.
enum AudioWaveformSync {
    static func align(camera: EnergyEnvelope, external: EnergyEnvelope, minimumOverlap: Double = 2) -> SyncResult? {
        guard camera.hop == external.hop, camera.rms.count > 20, external.rms.count > 20 else { return nil }
        let a = features(camera)
        let b = features(external)

        // Coarse search over every lag at 1/8 resolution, then full resolution around the best ones.
        let factor = 8
        let coarseA = decimate(a, factor)
        let coarseB = decimate(b, factor)
        let overlap = max(4, min(Int(minimumOverlap / camera.hop), min(a.count, b.count) / 2))
        let coarseOverlap = max(2, overlap / factor)
        let lags = (coarseOverlap - coarseA.count)...(coarseB.count - coarseOverlap)
        guard !lags.isEmpty else { return nil }
        let ranked = lags.map { ($0, correlation(coarseA, coarseB, lag: $0)) }.sorted { $0.1 > $1.1 }

        var best = (lag: 0, value: -1.0)
        for (coarse, _) in ranked.prefix(6) {
            for lag in (coarse * factor - factor)...(coarse * factor + factor) {
                guard min(a.count, b.count - lag) - max(0, -lag) >= overlap else { continue }
                let value = correlation(a, b, lag: lag)
                if value > best.value { best = (lag, value) }
            }
        }
        guard best.value > 0 else { return nil }

        // Parabola through the peak: finer than one 10 ms hop.
        let left = correlation(a, b, lag: best.lag - 1)
        let right = correlation(a, b, lag: best.lag + 1)
        let curvature = left - 2 * best.value + right
        let shift = abs(curvature) > 1e-9 ? min(max(0.5 * (left - right) / curvature, -0.5), 0.5) : 0
        return SyncResult(offset: (Double(best.lag) + shift) * camera.hop, confidence: min(1, best.value))
    }

    /// Two clocks never run equally fast. Over an hour that is a tenth of a second, seen on the lips.
    /// - Returns: offset at the start of the camera file and the drift per second, `nil` when it cannot be told
    static func drift(camera: EnergyEnvelope, external: EnergyEnvelope, offset: Double) -> (offset: Double, drift: Double)? {
        guard camera.duration > 300 else { return nil }
        let window = min(180, camera.duration / 3)
        func measure(from start: Double) -> Double? {
            let near = max(0, start + offset - 1)
            guard let part = camera.window(start, window), let other = external.window(near, window + 2),
                  let result = align(camera: part, external: other, minimumOverlap: window * 0.8), result.confidence > 0.5 else { return nil }
            return result.offset + near - start
        }
        let last = min(camera.duration, external.duration - offset) - window
        guard last > window, let first = measure(from: max(0, -offset)), let second = measure(from: last) else { return nil }
        let start = max(0, -offset) + window / 2
        let drift = (second - first) / (last + window / 2 - start)
        // Quartz clocks differ by less than this; anything more is a wrong match.
        guard abs(drift) < 3e-4 else { return nil }
        return (first - drift * start, drift)
    }

    /// Log energy: two microphones at different gains still look alike.
    private static func features(_ envelope: EnergyEnvelope) -> [Double] {
        let floor = pow(10, envelope.percentile(0.1) / 20)
        return envelope.rms.map { log(1 + Double($0) / max(floor * 2, 1e-5)) }
    }

    private static func decimate(_ x: [Double], _ factor: Int) -> [Double] {
        stride(from: 0, to: x.count, by: factor).map { start in
            let slice = x[start..<min(start + factor, x.count)]
            return slice.reduce(0, +) / Double(slice.count)
        }
    }

    /// Pearson correlation of a[i] with b[i + lag] over the overlap.
    private static func correlation(_ a: [Double], _ b: [Double], lag: Int) -> Double {
        let start = max(0, -lag)
        let end = min(a.count, b.count - lag)
        let n = Double(end - start)
        guard end - start > 1 else { return -1 }
        var sa = 0.0, sb = 0.0, saa = 0.0, sbb = 0.0, sab = 0.0
        a.withUnsafeBufferPointer { a in
            b.withUnsafeBufferPointer { b in
                for i in start..<end {
                    let x = a[i]
                    let y = b[i + lag]
                    sa += x; sb += y; saa += x * x; sbb += y * y; sab += x * y
                }
            }
        }
        let variance = (saa - sa * sa / n) * (sbb - sb * sb / n)
        guard variance > 1e-12 else { return -1 }
        let r = (sab - sa * sb / n) / variance.squareRoot()
        // Short overlaps correlate by chance: trust them less.
        return r * (n / (n + 100)).squareRoot()
    }
}

/// Onsets of the music, used for markers and for cuts in rhythm.
struct Beat: Sendable, Equatable {
    var time: Double
    /// How clearly it stands out
    var strength = 1.0
}

enum BeatDetector {
    static func beats(in envelope: EnergyEnvelope, minimumInterval: Double = 0.28) -> [Beat] {
        let values = envelope.rms.map { log(1 + 100 * Double($0)) }
        guard values.count > 20 else { return [] }
        var flux = [Double](repeating: 0, count: values.count)
        for index in 2..<values.count { flux[index] = max(0, values[index] - values[index - 2]) }
        let window = max(4, Int(0.4 / envelope.hop))
        var beats: [Beat] = []
        var sum = flux.prefix(window).reduce(0, +)
        for index in flux.indices {
            if index + window < flux.count { sum += flux[index + window] }
            if index - window - 1 >= 0 { sum -= flux[index - window - 1] }
            let count = min(flux.count - 1, index + window) - max(0, index - window) + 1
            let threshold = sum / Double(count) * 1.8 + 0.05
            let isPeak = flux[index] > threshold && flux[index] >= (index > 0 ? flux[index - 1] : 0)
                && flux[index] > (index + 1 < flux.count ? flux[index + 1] : 0)
            guard isPeak else { continue }
            let time = Double(index) * envelope.hop
            if let last = beats.last, time - last.time < minimumInterval {
                if flux[index] > last.strength { beats[beats.count - 1] = Beat(time: time, strength: flux[index]) }
            } else {
                beats.append(Beat(time: time, strength: flux[index]))
            }
        }
        return beats
    }

    /// Moves the cuts to the beat that is heard most clearly nearby: a drum counts more than a breath of the guitar beside the cut. A shot is only extended when the recording goes on and nobody speaks there.
    static func snap(clips: [VideoClip], media: [UUID: MediaItem], beats: [Beat], usesHandles: Bool = true, speech: [UUID: [TimeSpan]] = [:], maximumTrim: Double = 0.35) -> [VideoClip] {
        var result = clips
        for index in result.indices.dropLast() {
            let edl = EditDecisionList(clips: result, media: media, usesHandles: usesHandles)
            guard let next = edl.segments.first(where: { $0.clipID == result[index + 1].id }),
                  let last = edl.segments.last(where: { $0.clipID == result[index].id }) else { continue }
            // The visual cut sits in the middle of a transition.
            let cut = next.start + next.transition.duration / 2
            func weight(_ beat: Beat) -> Double { beat.strength * (1 - 0.6 * abs(beat.time - cut) / maximumTrim) }
            let near = beats.filter { abs($0.time - cut) <= maximumTrim }.sorted { weight($0) > weight($1) }.map(\.time)
            let item = media[result[index].mediaID]
            // Nobody loses a syllable for a beat.
            let words = (item?.transcript ?? []).filter { !$0.isCut }.map { TimeSpan(start: $0.start, end: $0.end) }
            let spoken = words.isEmpty ? speech[result[index].mediaID] ?? [] : words
            for beat in near where abs(beat - cut) > 0.001 || beat == near.first {
                let change = beat - cut
                if change <= 0.001 {
                    guard last.duration + change > 0.4 else { continue }
                    let end = last.map.source(at: last.duration - last.tail + change)
                    guard change > -0.001 || !spoken.contains(where: { $0.end > end + 0.02 && $0.start < last.sourceEnd - 0.02 }) else { continue }
                    result[index].trim(end: end)
                } else {
                    let clip = result[index]
                    let end = clip.sourceEnd + change * last.map.tailRate
                    guard let item = media[clip.mediaID], end <= item.duration, abs(last.sourceEnd - clip.sourceEnd) < 0.001, clip.speed.curve.isEmpty,
                          !spoken.contains(where: { $0.end > clip.sourceEnd - 0.05 && $0.start < end + 0.05 }) else { continue }
                    result[index].trim(end: end)
                }
                break
            }
        }
        return result
    }
}

/// Finds the bars of a song, so that it can be repeated in its rhythm.
enum LoopSeamFinder {
    static func seam(in envelope: EnergyEnvelope) -> LoopSeam? {
        let duration = envelope.duration
        let onsets = BeatDetector.beats(in: envelope, minimumInterval: 0.1)
        guard duration > 6 else { return nil }
        guard onsets.count > 11, let beat = steadyBeat(onsets, duration: duration) else {
            // Nobody ends a song in the middle of a sound: a short one that stops at full level was cut to go round.
            let usual = envelope.level(from: 0, to: duration)
            // An even sound like rain or a pad has no notes to keep together: there the long crossfade is the softer one.
            let isEven = envelope.percentile(0.9) - envelope.percentile(0.1) < 5
            let isCut = duration < 61 && !isEven && envelope.level(from: duration - 0.3, to: duration - 0.06) > usual - 6 && envelope.level(from: 0, to: 0.5) > usual - 10
            return isCut ? LoopSeam(start: 0, end: duration, bar: duration) : nil
        }
        let bar = Double(beatsPerBar(onsets, beat)) * beat
        let isWhole = abs(duration - (duration / bar).rounded() * bar) < 0.05

        // The quiet ends of a song, its fade-in and its last chord, are left out of the repetition.
        let levels = stride(from: 0, to: duration - bar / 2, by: bar).map { envelope.level(from: $0, to: min($0 + bar, duration)) }
        let usual = levels.sorted()[levels.count / 2]
        let strong = onsets.map(\.strength).sorted()[onsets.count / 2]
        func isLoud(_ start: Double, _ end: Double, _ margin: Double = 7) -> Bool { envelope.level(from: start, to: end) > usual - margin }

        // A loop that was cut to whole bars goes round as it is, with its quiet upbeat.
        if isWhole, isLoud(0, bar, 12), isLoud(duration - bar / 2, duration - 0.05, 12) { return LoopSeam(start: 0, end: duration, bar: bar) }
        guard let first = onsets.first(where: { $0.time >= lead && $0.strength >= strong && isLoud($0.time, $0.time + bar) && isOnGrid($0, onsets, beat) }), first.time < duration * 0.35 else { return nil }
        var bars = ((duration - first.time) / bar + 0.01).rounded(.down)
        while bars > 0, !isLoud(first.time + bars * bar - bar / 2, first.time + bars * bar) || !isLoud(first.time + (bars - 1) * bar, first.time + bars * bar) { bars -= 1 }
        // Melodies are made of four bars, so the harmony comes round as well.
        if bars >= 8 { bars -= bars.truncatingRemainder(dividingBy: 4) }
        guard bars >= 2, bars * bar > duration * 0.5 else { return nil }
        let start = first.time - lead
        return LoopSeam(start: start, end: start + bars * bar, bar: bar)
    }

    /// The envelope sees a drum up to two steps after its beginning.
    private static let lead = 0.02

    /// How much of the rhythm falls into step with a beat of this length, 0...1. Its halves and quarters count too.
    private static func agreement(_ onsets: [Beat], _ beat: Double) -> Double {
        let total = onsets.reduce(0) { $0 + $1.strength }
        return [1.0, 2, 4].map { harmonic in
            let sum = onsets.reduce(into: (x: 0.0, y: 0.0)) { sum, onset in
                let angle = 2 * Double.pi * onset.time / beat * harmonic
                sum.x += onset.strength * cos(angle)
                sum.y += onset.strength * sin(angle)
            }
            return (sum.x * sum.x + sum.y * sum.y).squareRoot() / total
        }.reduce(0, +) / 3
    }

    /// Length of a beat that holds from the first second to the last; `nil` for free playing, where any seam is off.
    private static func steadyBeat(_ onsets: [Beat], duration: Double) -> Double? {
        // Fine enough that the last beat of the song is still hit.
        let step = 1 / (6 * duration)
        var best = (beat: 0.0, value: 0.0)
        for frequency in stride(from: 1.0, through: 2.4, by: step) {
            let value = agreement(onsets, 1 / frequency)
            if value > best.value { best = (1 / frequency, value) }
        }
        // Chance alone brings a few onsets into step, many hardly ever. Seconds that hold a whole number of bars speak for the beat too.
        let isWhole = abs(duration - (duration / best.beat / 4).rounded() * best.beat * 4) < 0.05
        guard best.value > (isWhole ? 0.17 : 0.2), best.value * best.value * Double(onsets.count) > (isWhole ? 3 : 10) else { return nil }
        for frequency in stride(from: 1 / best.beat - step, through: 1 / best.beat + step, by: step / 12) {
            let value = agreement(onsets, 1 / frequency)
            if value > best.value { best = (1 / frequency, value) }
        }
        return best.beat
    }

    /// Four, or three in a waltz: after that many beats the accents repeat.
    private static func beatsPerBar(_ onsets: [Beat], _ beat: Double) -> Int {
        func repetition(_ count: Double) -> Double {
            var sum = 0.0
            var next = 0
            for onset in onsets {
                let time = onset.time + count * beat
                while next < onsets.count, onsets[next].time < time - 0.04 { next += 1 }
                if next < onsets.count, abs(onsets[next].time - time) < 0.04 { sum += min(onset.strength, onsets[next].strength) }
            }
            return sum
        }
        return repetition(3) > repetition(4) * 1.25 ? 3 : 4
    }

    private static func isOnGrid(_ onset: Beat, _ onsets: [Beat], _ beat: Double) -> Bool {
        // Most of the other strong beats lie whole beats away.
        let distances = onsets.filter { $0.strength >= onset.strength * 0.7 }.map { abs((($0.time - onset.time) / beat).rounded() * beat - ($0.time - onset.time)) }
        return distances.filter { $0 < 0.05 }.count * 3 > distances.count
    }
}
