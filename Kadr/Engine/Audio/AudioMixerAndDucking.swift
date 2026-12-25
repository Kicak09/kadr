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

    func insert(_ source: AVAssetTrack, range: CMTimeRange, at start: CMTime) throws -> AVMutableCompositionTrack? {
        let index: Int
        if let free = lanes.firstIndex(where: { $0.end <= start }) {
            index = free
        } else {
            guard let track = composition.addMutableTrack(withMediaType: mediaType, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
            lanes.append((track, .zero))
            index = lanes.count - 1
        }
        try lanes[index].track.insertTimeRange(range, of: source, at: start)
        lanes[index].end = start + range.duration
        return lanes[index].track
    }
}

/// Places voice, music, ambient and SFX, and turns fades, volumes and ducking into volume ramps.
/// AVPlayer and AVAssetReader read the same AVAudioMix, so the preview equals the export.
final class AudioMixerAndDucking {
    private let allocator: TrackAllocator
    private var parameters: [CMPersistentTrackID: AVMutableAudioMixInputParameters] = [:]

    init(composition: AVMutableComposition) {
        allocator = TrackAllocator(composition: composition, mediaType: .audio)
    }

    var audioMix: AVAudioMix {
        let mix = AVMutableAudioMix()
        mix.inputParameters = Array(parameters.values)
        return mix
    }

    /// - Parameter sourceEnd: length of the source; nothing beyond it can be read
    func add(_ source: AVAssetTrack, sourceEnd: Double, sourceStart: Double, start: Double, duration: Double, gain: GainCurve) throws {
        let length = min(duration, sourceEnd - sourceStart)
        guard length > 0.005 else { return }
        let from = CMTime.timeline(start)
        let range = CMTimeRange(start: .timeline(sourceStart), duration: .timeline(start + length) - from)
        guard let track = try allocator.insert(source, range: range, at: from) else { return }
        let input = parameters[track.trackID] ?? {
            let input = AVMutableAudioMixInputParameters(track: track)
            parameters[track.trackID] = input
            return input
        }()
        let curve = gain.multiplied(by: GainCurve(constant: 1), from: start, to: start + length)
        input.setVolume(Float(min(curve.points[0].gain, 1)), at: from)
        for (a, b) in zip(curve.points, curve.points.dropFirst()) {
            let begin = CMTime.timeline(a.time)
            let end = CMTime.timeline(b.time)
            guard end > begin else { continue }
            input.setVolumeRamp(fromStartVolume: Float(min(a.gain, 1)), toEndVolume: Float(min(b.gain, 1)), timeRange: CMTimeRange(start: begin, end: end))
        }
    }

    /// Adds a music, ambient or SFX clip, looped and ducked.
    func add(_ clip: AudioClip, source: AVAssetTrack, sourceDuration: Double, filmDuration: Double, ducking: GainCurve) throws {
        let end = min(clip.duration.map { clip.start + $0 } ?? (clip.lane == .sfx ? clip.start + sourceDuration : filmDuration), filmDuration)
        let isLooped = clip.loops && clip.lane != .sfx
        let passes = LoopPlanner.passes(start: clip.start, end: end, sourceStart: clip.sourceStart, sourceDuration: sourceDuration, loops: isLooped)
        guard let last = passes.last else { return }
        let envelope = GainCurve.fades(start: clip.start, end: last.start + last.duration, fadeIn: clip.fadeIn, fadeOut: clip.fadeOut, volume: clip.volume)
        for pass in passes {
            let passEnd = pass.start + pass.duration
            let loop = GainCurve.fades(start: pass.start, end: passEnd, fadeIn: pass.fadeIn, fadeOut: pass.fadeOut, volume: 1)
            let gain = loop.multiplied(by: envelope, from: pass.start, to: passEnd).multiplied(by: ducking, from: pass.start, to: passEnd)
            try add(source, sourceEnd: sourceDuration, sourceStart: pass.sourceStart, start: pass.start, duration: pass.duration, gain: gain)
        }
    }
}

extension CMTime {
    /// 90 kHz: exact for 24, 25, 30, 50 and 60 fps.
    static func timeline(_ seconds: Double) -> CMTime {
        CMTime(value: CMTimeValue((seconds * 90_000).rounded()), timescale: 90_000)
    }
}
