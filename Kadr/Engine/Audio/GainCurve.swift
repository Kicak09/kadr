import Foundation

/// Piecewise linear gain over time. Becomes volume ramps of AVAudioMix, so the preview and the export
/// play exactly the same automation.
struct GainCurve: Sendable, Equatable {
    struct Point: Sendable, Equatable {
        var time: Double
        var gain: Double
    }

    private(set) var points: [Point]

    init(points: [Point]) { self.points = points.sorted { $0.time < $1.time } }
    init(constant: Double) { points = [Point(time: 0, gain: constant)] }

    static func fades(start: Double, end: Double, fadeIn: Double, fadeOut: Double, volume: Double) -> GainCurve {
        let length = max(0, end - start)
        let total = fadeIn + fadeOut
        let shrink = total > length && total > 0 ? length / total : 1
        let a = fadeIn * shrink
        let b = fadeOut * shrink
        var points = [Point(time: start, gain: a > 0 ? 0 : volume)]
        // A quarter of a sine: two sounds that cross keep the same loudness together.
        let steps = [0.125, 0.25, 0.5, 0.75]
        if a > 0 {
            points += steps.map { Point(time: start + a * $0, gain: volume * sin($0 * .pi / 2)) }
            points.append(Point(time: start + a, gain: volume))
        }
        if end - b > points[points.count - 1].time { points.append(Point(time: end - b, gain: volume)) }
        if b > 0 {
            points += steps.reversed().map { Point(time: end - b * $0, gain: volume * sin($0 * .pi / 2)) }
            points.append(Point(time: end, gain: 0))
        }
        return GainCurve(points: points)
    }

    func gain(at time: Double) -> Double {
        guard let first = points.first, let last = points.last else { return 1 }
        if time <= first.time { return first.gain }
        if time >= last.time { return last.gain }
        var low = 0
        var high = points.count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if points[middle].time <= time { low = middle } else { high = middle }
        }
        let a = points[low]
        let b = points[high]
        guard b.time > a.time else { return b.gain }
        return a.gain + (b.gain - a.gain) * (time - a.time) / (b.time - a.time)
    }

    /// Product of two curves within a range, sampled at the corners of both.
    func multiplied(by other: GainCurve, from start: Double, to end: Double) -> GainCurve {
        let corners = (points.map(\.time) + other.points.map(\.time)).filter { $0 > start && $0 < end }
        var times: [Double] = []
        for time in ([start] + corners.sorted() + [end]) where time > (times.last ?? -.infinity) + 1e-4 { times.append(time) }
        return GainCurve(points: times.map { Point(time: $0, gain: gain(at: $0) * other.gain(at: $0)) })
    }

    /// Ramer-Douglas-Peucker: removes points that the straight line already describes.
    func simplified(tolerance: Double) -> GainCurve {
        guard points.count > 2 else { return self }
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true
        var stack = [(0, points.count - 1)]
        while let (first, last) = stack.popLast() {
            guard last - first > 1 else { continue }
            let a = points[first]
            let b = points[last]
            var worst = 0.0
            var index = first
            for candidate in (first + 1)..<last {
                let p = points[candidate]
                let line = a.gain + (b.gain - a.gain) * (p.time - a.time) / max(b.time - a.time, 1e-9)
                if abs(p.gain - line) > worst { worst = abs(p.gain - line); index = candidate }
            }
            if worst > tolerance {
                keep[index] = true
                stack.append((first, index))
                stack.append((index, last))
            }
        }
        return GainCurve(points: zip(points, keep).filter(\.1).map(\.0))
    }
}

/// Lowers music and ambient while somebody speaks.
enum DuckingEnvelope {
    /// - Parameter speech: spoken ranges in timeline time
    static func curve(speech: [TimeSpan], duration: Double, reductionDB: Double,
                      attackMs: Double, releaseMs: Double, step: Double = 0.02) -> GainCurve {
        guard reductionDB < 0, duration > 0, !speech.isEmpty else { return GainCurve(constant: 1) }
        let attack = max(attackMs, 1) / 1000
        let release = max(releaseMs, 1) / 1000
        // Gaps the release could not even recover from stay ducked: this is what prevents pumping.
        // Starting `attack` early leaves room for the first syllable.
        let blocks = TimeSpan.union(speech.map { TimeSpan(start: $0.start - attack, end: $0.end + 0.08) },
                                    joiningGap: release * 0.8)
        let up = 1 - exp(-step / (release / 2.3))
        let down = 1 - exp(-step / (attack / 2.3))
        var level = blocks[0].start <= 0 ? reductionDB : 0
        var points: [GainCurve.Point] = []
        var block = 0
        let count = Int((duration / step).rounded(.up))
        points.reserveCapacity(count + 1)
        for index in 0...count {
            let time = Double(index) * step
            while block < blocks.count, blocks[block].end <= time { block += 1 }
            let speaking = block < blocks.count && blocks[block].start <= time
            // One-pole smoothing in dB sounds even, because hearing is logarithmic.
            level += (speaking ? down : up) * ((speaking ? reductionDB : 0) - level)
            points.append(.init(time: min(time, duration), gain: pow(10, level / 20)))
        }
        return GainCurve(points: points).simplified(tolerance: 0.012)
    }

    /// Spoken ranges of the edited film: activity per source, mapped through the voice spans.
    static func timelineSpeech(spans: [VoiceSpan], activity: [UUID: [TimeSpan]]) -> [TimeSpan] {
        TimeSpan.union(spans.flatMap { span in
            (activity[span.mediaID] ?? []).compactMap { speech -> TimeSpan? in
                let start = max(speech.start, span.sourceStart)
                let end = min(speech.end, span.sourceEnd)
                guard end > start, span.volume > 0 else { return nil }
                return TimeSpan(start: span.start + span.map.time(ofSource: start), end: span.start + span.map.time(ofSource: end))
            }
        })
    }
}

/// One pass of a looped sound on the timeline.
struct LoopPass: Sendable, Equatable {
    var start: Double
    var sourceStart: Double
    var duration: Double
    var fadeIn: Double
    var fadeOut: Double
}

/// Where a song goes round without losing its beat, in seconds of its file: a whole number of bars from `start` to `end`.
struct LoopSeam: Sendable, Equatable {
    var start: Double
    var end: Double
    var bar: Double

    /// Just long enough to hear no click, and over before the beat, so no drum sounds twice.
    var fade: Double { min(0.08, start) }

    /// The same bars without the part in front of `time`; `nil` when too little is left to repeat.
    func from(_ time: Double) -> LoopSeam? {
        var seam = self
        if time > start { seam.start += ((time - start) / bar).rounded(.up) * bar }
        return end - seam.start > max(bar, 2) ? seam : nil
    }
}

enum LoopPlanner {
    /// Overlapping passes with a soft crossfade, or bar after bar at the seam. A sound that is not looped gives one pass.
    /// - Parameters:
    ///   - loopStart: where later passes begin. The second half of a divided loop starts in the middle of a pass.
    ///   - seam: of a song with a steady beat
    static func passes(start: Double, end: Double, sourceStart: Double, sourceDuration: Double,
                       loops: Bool, loopStart: Double? = nil, seam: LoopSeam? = nil, crossfade: Double = 1.5) -> [LoopPass] {
        if loops, let seam = seam?.from(loopStart ?? sourceStart), sourceDuration - sourceStart < end - start {
            var passes: [LoopPass] = []
            var cursor = start
            // Behind the seam the sound has gone round already.
            var position = sourceStart < seam.end ? sourceStart : seam.start + (sourceStart - seam.end).truncatingRemainder(dividingBy: seam.end - seam.start)
            while cursor < end - 0.01 {
                let isLast = cursor + seam.end - position >= end - 0.01
                let length = min(seam.end - position, end - cursor)
                passes.append(LoopPass(start: cursor, sourceStart: position, duration: length,
                                       fadeIn: passes.isEmpty ? 0 : min(seam.fade, length), fadeOut: isLast ? 0 : max(seam.fade, 0.01)))
                if isLast { break }
                (cursor, position) = (cursor + length - seam.fade, seam.start - seam.fade)
            }
            return passes
        }
        if loops, let loopStart, sourceStart > loopStart {
            let length = sourceDuration - loopStart
            guard length > 0.02, end > start else { return [] }
            let period = length - min(crossfade, length * 0.3)
            let inside = (sourceStart - loopStart).truncatingRemainder(dividingBy: period)
            let whole = passes(start: start - inside, end: end, sourceStart: loopStart, sourceDuration: sourceDuration, loops: true, crossfade: crossfade)
            return whole.compactMap { pass in
                let skipped = max(0, start - pass.start)
                guard pass.duration - skipped > 0.01 else { return nil }
                var pass = pass
                if skipped > 0 { (pass.start, pass.sourceStart, pass.duration, pass.fadeIn) = (start, pass.sourceStart + skipped, pass.duration - skipped, 0) }
                pass.fadeOut = min(pass.fadeOut, pass.duration)
                return pass
            }
        }
        let usable = sourceDuration - sourceStart
        guard end > start, usable > 0.02 else { return [] }
        guard loops, usable < end - start else {
            return [LoopPass(start: start, sourceStart: sourceStart, duration: min(usable, end - start), fadeIn: 0, fadeOut: 0)]
        }
        let fade = min(crossfade, usable * 0.3)
        var passes: [LoopPass] = []
        var cursor = start
        while cursor < end - 0.01 {
            let length = min(usable, end - cursor)
            let isLast = cursor + usable >= end - 0.01
            passes.append(LoopPass(start: cursor, sourceStart: sourceStart, duration: length,
                                   fadeIn: passes.isEmpty ? 0 : min(fade, length), fadeOut: isLast ? 0 : fade))
            if isLast { break }
            cursor += usable - fade
        }
        return passes
    }
}
