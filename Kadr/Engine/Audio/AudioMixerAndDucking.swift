import AVFoundation

/// Reuses composition tracks: a clip goes to the first track that is free at its start.
final class TrackAllocator {
    private let composition: AVMutableComposition
    private let mediaType: AVMediaType
    private var lanes: [(track: AVMutableCompositionTrack, end: CMTime)] = []

    init(composition: AVMutableComposition, mediaType: AVMediaType) {
        self.composition = composition
        self.mediaType = mediaType
    }

    var tracks: [AVMutableCompositionTrack] { lanes.map(\.track) }

    /// Inserts the pieces of the map one after another, each stretched to its length on the timeline.
    /// - Parameter sourceEnd: length of the source; nothing beyond it can be read
    func insert(_ source: AVAssetTrack, sourceEnd: Double, map: TimeMap, at seconds: Double) throws -> AVMutableCompositionTrack? {
        let start = CMTime.timeline(seconds)
        let available = map.sourceEnd <= sourceEnd ? map.duration : map.time(ofSource: sourceEnd)
        guard CMTime.timeline(seconds + available) > start, let index = lane(at: start) else { return nil }
        let track = lanes[index].track
        for piece in map.pieces where piece.time.start < available {
            let from = CMTime.timeline(seconds + piece.time.start)
            let length = CMTime.timeline(seconds + min(piece.time.end, available)) - from
            guard length > .zero else { continue }
            let isRealTime = abs(piece.rate - 1) < 1e-6
            let taken = isRealTime ? length : .timeline(min(piece.source.end, sourceEnd)) - .timeline(piece.source.start)
            guard taken > .zero else { continue }
            try track.insertTimeRange(CMTimeRange(start: .timeline(piece.source.start), duration: taken), of: source, at: from)
            if taken != length { track.scaleTimeRange(CMTimeRange(start: from, duration: taken), toDuration: length) }
            lanes[index].end = from + length
        }
        return track
    }

    private func lane(at start: CMTime) -> Int? {
        if let free = lanes.firstIndex(where: { $0.end <= start }) { return free }
        guard let track = composition.addMutableTrack(withMediaType: mediaType, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        lanes.append((track, .zero))
        return lanes.count - 1
    }
}

/// Places voice, music, ambient and SFX, and turns fades, volumes and ducking into volume ramps.
/// AVPlayer and AVAssetReader read the same AVAudioMix, so the preview equals the export.
final class AudioMixerAndDucking {
    private let allocator: TrackAllocator
    private var parameters: [CMPersistentTrackID: AVMutableAudioMixInputParameters] = [:]

    /// Beginning and end of the whole film
    private let ends: GainCurve?

    init(composition: AVMutableComposition, ends: GainCurve? = nil) {
        self.ends = ends
        allocator = TrackAllocator(composition: composition, mediaType: .audio)
    }

    var audioMix: AVAudioMix {
        let mix = AVMutableAudioMix()
        mix.inputParameters = Array(parameters.values)
        return mix
    }

    func add(_ source: AVAssetTrack, sourceEnd: Double, map: TimeMap, start: Double, gain: GainCurve) throws {
        let length = map.sourceEnd <= sourceEnd ? map.duration : map.time(ofSource: sourceEnd)
        guard length > 0.005 else { return }
        let curve = gain.multiplied(by: ends ?? GainCurve(constant: 1), from: start, to: start + length)
        try add(source, sourceEnd: sourceEnd, map: map, start: start, length: length, curve: curve) { min($0, 1) }
        // A mix cannot go above 100 %, so the rest comes from more copies of the same sound.
        for copy in 1...3 where curve.points.contains(where: { $0.gain > Double(copy) + 0.001 }) {
            try add(source, sourceEnd: sourceEnd, map: map, start: start, length: length, curve: curve) { min(max($0 - Double(copy), 0), 1) }
        }
    }

    private func add(_ source: AVAssetTrack, sourceEnd: Double, map: TimeMap, start: Double, length: Double, curve: GainCurve, volume: (Double) -> Double) throws {
        let from = CMTime.timeline(start)
        guard let track = try allocator.insert(source, sourceEnd: sourceEnd, map: map, at: start) else { return }
        let input = parameters[track.trackID] ?? {
            let input = AVMutableAudioMixInputParameters(track: track)
            // Faster or slower speech keeps its pitch, in the preview and in the export.
            input.audioTimePitchAlgorithm = .spectral
            parameters[track.trackID] = input
            return input
        }()
        input.setVolume(Float(volume(curve.points[0].gain)), at: from)
        for (a, b) in zip(curve.points, curve.points.dropFirst()) {
            let begin = CMTime.timeline(a.time)
            let end = CMTime.timeline(b.time)
            guard end > begin else { continue }
            input.setVolumeRamp(fromStartVolume: Float(volume(a.gain)), toEndVolume: Float(volume(b.gain)), timeRange: CMTimeRange(start: begin, end: end))
        }
    }

    /// Adds a music, ambient or SFX clip, looped and ducked.
    func add(_ clip: AudioClip, source: AVAssetTrack, sourceDuration: Double, filmDuration: Double, seam: LoopSeam?, ducking: GainCurve) throws {
        let end = min(clip.duration.map { clip.start + $0 } ?? (clip.lane.isBed ? filmDuration : clip.start + sourceDuration), filmDuration)
        let isLooped = clip.loops && clip.lane.isBed
        let passes = LoopPlanner.passes(start: clip.start, end: end, sourceStart: clip.sourceStart, sourceDuration: sourceDuration, loops: isLooped, loopStart: clip.loopStart, seam: seam)
        guard let last = passes.last else { return }
        var envelope = GainCurve.fades(start: clip.start, end: last.start + last.duration, fadeIn: clip.fadeIn, fadeOut: clip.fadeOut, volume: clip.volume)
        if let changes = VolumeChange.curve(clip.changes ?? [], from: clip.start) { envelope = envelope.multiplied(by: changes, from: clip.start, to: last.start + last.duration) }
        for pass in passes {
            let passEnd = pass.start + pass.duration
            let loop = GainCurve.fades(start: pass.start, end: passEnd, fadeIn: pass.fadeIn, fadeOut: pass.fadeOut, volume: 1)
            let gain = loop.multiplied(by: envelope, from: pass.start, to: passEnd).multiplied(by: ducking, from: pass.start, to: passEnd)
            try add(source, sourceEnd: sourceDuration, map: TimeMap(sourceStart: pass.sourceStart, duration: pass.duration, rate: 1), start: pass.start, gain: gain)
        }
    }
}

extension CMTime {
    /// 90 kHz: exact for 24, 25, 30, 50 and 60 fps.
    static func timeline(_ seconds: Double) -> CMTime {
        CMTime(value: CMTimeValue((seconds * 90_000).rounded()), timescale: 90_000)
    }
}
